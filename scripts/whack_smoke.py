"""Run Whack with a temporary output directory and exercise the live MCP contract."""
import json
import os
import struct
import subprocess
import sys
import uuid
from contextlib import contextmanager
from pathlib import Path
from tempfile import TemporaryDirectory

from mcp_smoke import call_tool, free_port, require, rpc, wait_for_health


@contextmanager
def instance(root, *args):
    port = free_port()
    url = f"http://127.0.0.1:{port}/mcp"
    env = dict(os.environ, XDG_CONFIG_HOME=str(root / "config"), WHACK_MCP_OUTPUT_DIR=str(root), QT_QPA_PLATFORM="offscreen",
               QT_ASSUME_STDERR_HAS_CONSOLE="1")
    log = root / "whack.log"
    with log.open("w") as output:
        process = subprocess.Popen([sys.argv[1], "--mcp-port", str(port), *args],
                                   env=env, stdout=output, stderr=subprocess.STDOUT)
        try:
            wait_for_health(url, process, log)
            require(rpc(url, "initialize")["serverInfo"]["name"] == "whack", "server name")
            yield url
        except Exception:
            print(log.read_text(errors="replace")[-2000:], file=sys.stderr)
            raise
        finally:
            process.terminate()
            process.wait(timeout=8)


def run(root):
    with instance(root) as url:
        require(not call_tool(url, "get_project")["loaded"], "startup should show welcome")
        require(not call_tool(url, "list_clips")["clips"], "preloaded demo")
    with instance(root, "--example") as url:
        require(len(rpc(url, "tools/list")["tools"]) == 23, "Whack tool count")
        require(len(call_tool(url, "list_clips")["clips"]) == 2, "diorama clips")
        target = call_tool(url, "get_tracks")["tracks"][0]["target"]
        objects = call_tool(url, "get_scene")["objects"]
        require(any(o["uuid"] == target and o["editable"] for o in objects), "diorama target")
        call_tool(url, "create_clip", {"name": "Turn", "duration": 30})
        note = call_tool(url, "save_annotation", {"content": "Wind up", "start": 5, "end": 15,
                                                  "target": target})["annotation"]
        call_tool(url, "set_time", {"frame": 10})
        require(call_tool(url, "list_annotations")["visible"][0]["uuid"] == note["uuid"], "note")
        call_tool(url, "delete_annotation", {"uuid": note["uuid"]})
        args = {"target": target, "channel": "rotation.z",
                "keys": [{"frame": 0, "value": 0, "interpolation": "linear"},
                         {"frame": 30, "value": 720}]}
        call_tool(url, "set_keyframes", args)
        call_tool(url, "set_time", {"frame": 10})
        pose = call_tool(url, "get_pose", {"frame": 15})["objects"]
        require(next(o for o in pose if o["uuid"] == target)["rotation"][2] == 360, "multi-turn")
        require(call_tool(url, "get_project")["frame"] == 10, "get_pose moved playhead")
        for name, params in [("render_frame", {"frame": 5}),
                             ("render_contact_sheet", {"frames": [0, 15, 30]})]:
            data = rpc(url, "tools/call", {"name": name, "arguments": params})["content"][0]
            require(data["type"] == "image" and data["data"].startswith("iVBOR"), name)
            require(call_tool(url, "get_project")["frame"] == 10, "render moved playhead")
        for name, bad in [("set_keyframes", dict(args, target="bad")),
                          ("export_glb", {"fileName": "../outside.glb"}),
                          ("save_project", {"fileName": "../outside.whack"})]:
            require(rpc(url, "tools/call", {"name": name, "arguments": bad}).get("isError"), name)
        call_tool(url, "undo")
        require(not call_tool(url, "get_tracks")["tracks"], "undo batch")
        call_tool(url, "redo")
        call_tool(url, "export_glb", {"fileName": "diorama.glb"})
        raw = (root / "diorama.glb").read_bytes()
        magic, version, length, size, chunk = struct.unpack_from("<4sIII4s", raw)
        require((magic, version, length, chunk) == (b"glTF", 2, len(raw), b"JSON"), "GLB header")
        doc = json.loads(raw[20:20+size])
        require(len(doc["animations"]) == 3, "GLB clips")
        channel = doc["animations"][2]["channels"][0]["target"]
        require(channel["path"] == "rotation" and doc["nodes"][channel["node"]]["extras"]["uuid"] == target,
                "lost GLB binding")
        call_tool(url, "save_project", {"fileName": "diorama.whack"})

    saved = root / "diorama.whack"
    with instance(root, str(saved)) as url:
        require(call_tool(url, "get_tracks")["tracks"][0]["target"] == target, "lost binding")
        require(call_tool(url, "validate_bindings")["valid"], "invalid bindings")
        active = call_tool(url, "get_project")["activeClipId"]
        call_tool(url, "update_clip", {"loop": True})
        call_tool(url, "delete_keyframes", {"target": target, "channel": "rotation.z", "frames": [30]})
        require(len(call_tool(url, "get_tracks")["tracks"][0]["keys"]) == 1, "key removal")
        call_tool(url, "delete_clip", {"id": active})
        call_tool(url, "select_clip", {"id": "clip-1"})
        require(call_tool(url, "get_project")["activeClipId"] == "clip-1", "select clip")
    # A local image must survive a source-independent round trip.
    scene = json.loads(saved.read_text(encoding="utf8"))["scene"]
    scene["objects"] = scene["objects"][:1]
    scene["annotations"] = []
    scene["materials"] = scene["materials"][:1]
    scene["materials"][0]["texture"] = (Path(__file__).resolve().parents[1] / "assets/demo/wood.png").as_uri()
    source = root / "fixture.mimic"
    source.write_text(json.dumps(scene), encoding="utf8")
    with instance(root, str(source)) as url:
        call_tool(url, "save_project", {"fileName": "texture.whack"})
    data = json.loads((root / "texture.whack").read_text(encoding="utf8"))
    require(data["images"]["image-1"].startswith("iVBOR"), "missing PNG")
    with instance(root, str(root / "texture.whack")) as url:
        require(len(call_tool(url, "list_clips")["clips"]) == 1, "image project failed")


if __name__ == "__main__":
    with TemporaryDirectory(prefix="whack-mcp-") as folder:
        run(Path(folder))
