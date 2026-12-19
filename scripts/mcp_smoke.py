#!/usr/bin/env python3
"""End-to-end MCP smoke test for Mimic.

The test creates temporary scene objects and removes them again. It can use an
already-running editor, or launch a fresh headless instance for testing.

Usage:
    python3 scripts/mcp_smoke.py
    python3 scripts/mcp_smoke.py --url http://127.0.0.1:6712/mcp
    python3 scripts/mcp_smoke.py --launch build/mimic
    python3 scripts/mcp_smoke.py --launch build/mimic --port 0   # auto port
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import socket
import struct
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

_next_id = 0


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def post(url: str, payload: dict | None, *, origin: str | None = None) -> tuple[int, str]:
    data = json.dumps(payload).encode("utf-8") if payload is not None else b""
    request = urllib.request.Request(url, data=data, method="POST")
    request.add_header("Content-Type", "application/json")
    if origin:
        request.add_header("Origin", origin)
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            return response.status, response.read().decode("utf-8")
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode("utf-8")


def rpc(url: str, method: str, params: dict | None = None):
    global _next_id
    _next_id += 1
    status, body = post(url, {
        "jsonrpc": "2.0",
        "id": _next_id,
        "method": method,
        "params": params or {},
    })
    if status != 200:
        raise AssertionError(f"{method}: HTTP {status}: {body}")
    payload = json.loads(body)
    if "error" in payload:
        raise AssertionError(f"{method}: JSON-RPC error: {payload['error']}")
    return payload["result"]


def call_tool(url: str, name: str, arguments: dict | None = None):
    result = rpc(url, "tools/call", {"name": name, "arguments": arguments or {}})
    if result.get("isError"):
        text = result.get("content", [{}])[0].get("text", "(no message)")
        raise AssertionError(f"tool {name} failed: {text}")
    return result.get("structuredContent", {})


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def wait_for_health(url: str, process: subprocess.Popen, log_path: Path,
                    timeout: float = 15.0) -> None:
    health_url = url.rsplit("/mcp", 1)[0] + "/health"
    deadline = time.monotonic() + timeout
    last_error: Exception | None = None
    while time.monotonic() < deadline:
        if process.poll() is not None:
            log = log_path.read_text(errors="replace") if log_path.exists() else ""
            raise AssertionError(
                f"Mimic exited before the MCP server was ready:\n{log[-4000:]}")
        try:
            with urllib.request.urlopen(health_url, timeout=1) as response:
                health = json.loads(response.read().decode("utf-8"))
            require(health.get("ok") is True, "health endpoint is not ok")
            require(health.get("tools", 0) >= 15, "MCP server exposes too few tools")
            return
        except Exception as error:  # retry while the app boots
            last_error = error
            time.sleep(0.15)
    raise AssertionError(f"MCP server did not become ready: {last_error}")


def check_health(url: str) -> None:
    health_url = url.rsplit("/mcp", 1)[0] + "/health"
    with urllib.request.urlopen(health_url, timeout=5) as response:
        health = json.loads(response.read().decode("utf-8"))
    require(health.get("ok") is True, "health endpoint is not ok")
    require(health.get("tools", 0) >= 15, "MCP server exposes too few tools")


def run_smoke(url: str, expect_blank_start: bool = False) -> int:
    check_health(url)

    initialized = rpc(url, "initialize", {
        "protocolVersion": "2025-06-18",
        "capabilities": {},
        "clientInfo": {"name": "mimic-smoke", "version": "0.1"},
    })
    require(initialized["serverInfo"]["name"] == "mimic", "unexpected server name")
    require("tools" in initialized["capabilities"], "tools capability missing")

    tool_list = rpc(url, "tools/list")
    tool_names = {tool["name"] for tool in tool_list["tools"]}
    expected = {
        "get_scene", "get_mesh", "create_primitive", "delete_objects",
        "set_transform", "set_material", "select_objects", "move_vertices",
        "move_vertices_batch", "render_viewport", "create_bone", "set_bone_transform", "delete_bone", "bind_skin",
        "unbind_skin", "set_camera", "focus_view", "undo", "redo",
        "split_edges", "merge_vertices", "delete_vertices", "delete_faces",
        "loop_cut", "extrude_faces", "extrude_edges", "create_face",
    }
    require(expected.issubset(tool_names), f"missing tools: {expected - tool_names}")

    scene = call_tool(url, "get_scene")
    require(isinstance(scene.get("objects"), list), "scene has no object list")
    require(isinstance(scene.get("materials"), list), "scene has no material library")
    require(isinstance(scene.get("path"), str), "scene has no file path")
    require(isinstance(scene.get("bones"), list), "scene has no bone list")
    if expect_blank_start:
        require(scene["objects"] == [], "a fresh Mimic instance should start blank")
        require(scene["bones"] == [], "a fresh Mimic instance should have no joints")

    created = call_tool(url, "create_primitive", {
        "kind": "box",
        "name": "MCP smoke cube",
        "position": [3.0, 0.5, 1.0],
        "color": "#557799",
        "roughness": 0.4,
    })
    cube_id = created["id"]
    require(created["name"] == "MCP smoke cube", "created object name mismatch")
    scene_after_create = call_tool(url, "get_scene")
    cube_material = next((m for m in scene_after_create["materials"]
                          if m["id"] == created["materialId"]), None)
    require(cube_material is not None, "created object material missing from library")
    require(cube_material.get("usage") == 1, "material usage count is wrong")

    transformed = call_tool(url, "set_transform", {
        "objectId": cube_id,
        "position": [3.25, 0.65, 1.1],
        "rotation": [0, 15, 0],
        "scale": [1.0, 1.0, 1.0],
    })
    require(abs(transformed["transform"]["position"][0] - 3.25) < 1e-6,
            "set_transform did not apply")

    material = call_tool(url, "set_material", {
        "objectId": cube_id,
        "color": "#336699",
        "roughness": 0.33,
        "metalness": 0.25,
        "opacity": 0.9,
        "emissive": 0.1,
        "emissiveColor": "#112233",
    })
    require(material["material"]["color"] == "#336699", "set_material colour mismatch")

    mesh = call_tool(url, "get_mesh", {"objectId": cube_id, "includeEdges": True})
    require(mesh["vertexCount"] > 0, "mesh has no vertices")
    require(len(mesh["vertices"]) == mesh["returnedVertexCount"] * 3,
            "mesh vertex buffer length mismatch")
    require("edges" in mesh, "edges were not returned")
    require("faces" in mesh and len(mesh["faces"]) > 0, "faces were not returned")
    require(mesh["faceCount"] == len(mesh["faces"]), "face count mismatch")
    require(len(mesh.get("uvs", [])) == mesh["renderVertexCount"] * 2,
            "effective render UVs missing or wrong length")
    require(mesh.get("uvSource") == "auto-box",
            "fresh primitive should report automatic box-projected UVs")
    require(all(0.0 <= uv <= 1.0 for uv in mesh["uvs"][:12]),
            "UV values should be normalized")
    require("faceUVs" in mesh, "face-corner UV field missing")
    no_uvs = call_tool(url, "get_mesh", {"objectId": cube_id, "includeUVs": False})
    require("uvs" not in no_uvs and "uvSource" not in no_uvs,
            "includeUVs=false should omit UV data")

    # Viewport capture returns a PNG content block plus image metadata. The
    # clean capture hides the editor HUD; includeHud=true must visibly differ.
    shot = rpc(url, "tools/call", {"name": "render_viewport", "arguments": {}})
    require(shot.get("isError") is not True, "render_viewport failed")
    shot_images = [item for item in shot.get("content", []) if item.get("type") == "image"]
    require(len(shot_images) == 1, "render_viewport should return one image content block")
    shot_meta = shot.get("structuredContent", {})
    shot_png = base64.b64decode(shot_images[0]["data"])
    require(shot_png[:8] == b"\x89PNG\r\n\x1a\n", "viewport capture is not a PNG")
    png_width, png_height = struct.unpack(">II", shot_png[16:24])
    require((png_width, png_height) == (shot_meta.get("width"), shot_meta.get("height")),
            "viewport PNG dimensions do not match metadata")
    require(shot_images[0].get("mimeType") == "image/png", "wrong viewport image MIME type")
    hud_shot = rpc(url, "tools/call", {
        "name": "render_viewport", "arguments": {"includeHud": True}})
    hud_image = [item for item in hud_shot.get("content", []) if item.get("type") == "image"][0]
    require(base64.b64decode(hud_image["data"]) != shot_png,
            "includeHud=true should include overlays in the capture")

    before = mesh["vertices"][:3]
    moved = call_tool(url, "move_vertices", {
        "objectId": cube_id,
        "vertexIndices": [0],
        "delta": [0.1, 0.0, 0.0],
    })
    require(moved["movedVertices"] == 1, "move_vertices count mismatch")
    mesh_after = call_tool(url, "get_mesh", {"objectId": cube_id})
    displacement = sum((mesh_after["vertices"][i] - before[i]) ** 2 for i in range(3)) ** 0.5
    require(displacement > 0.01, "move_vertices did not move the vertex")

    mesh_batch_before = call_tool(url, "get_mesh", {"objectId": cube_id})
    before_batch = {}
    for index in (1, 2):
        before_batch[index] = mesh_batch_before["vertices"][index * 3:index * 3 + 3]
    batch = call_tool(url, "move_vertices_batch", {
        "objectId": cube_id,
        "moves": [[1, 0.2, 0.0, 0.0], [2, 0.0, 0.3, 0.0], [1, 0.0, 0.1, 0.0]],
    })
    require(batch["movedVertices"] == 3, "move_vertices_batch count mismatch")
    require(batch["uniqueVerticesMoved"] == 2, "move_vertices_batch unique count mismatch")
    mesh_batch_after = call_tool(url, "get_mesh", {"objectId": cube_id})
    # The cube was rotated 15 degrees around Y above, so world-space deltas
    # map back into local space through the inverse rotation.
    import math
    yaw = math.radians(15.0)
    local_x = 0.2 * math.cos(yaw)
    local_z = 0.2 * math.sin(yaw)
    expected = {1: [before_batch[1][0] + local_x, before_batch[1][1] + 0.1,
                    before_batch[1][2] + local_z],
                2: [before_batch[2][0], before_batch[2][1] + 0.3,
                    before_batch[2][2]]}
    for index, target in expected.items():
        actual = mesh_batch_after["vertices"][index * 3:index * 3 + 3]
        require(all(abs(actual[i] - target[i]) < 1e-5 for i in range(3)),
                f"move_vertices_batch did not move vertex {index}")
    # One call must be reversible by one undo.
    call_tool(url, "undo")
    mesh_batch_undone = call_tool(url, "get_mesh", {"objectId": cube_id})
    for index, target in before_batch.items():
        actual = mesh_batch_undone["vertices"][index * 3:index * 3 + 3]
        require(all(abs(actual[i] - target[i]) < 1e-5 for i in range(3)),
                f"single undo did not restore batch vertex {index}")

    # Validation happens before any mutation, so a bad move cannot leave a
    # partial edit behind.
    invalid_batch = rpc(url, "tools/call", {
        "name": "move_vertices_batch",
        "arguments": {"objectId": cube_id,
                      "moves": [[1, 0.5, 0.0, 0.0], [999999, 0.5, 0.0, 0.0]]},
    })
    require(invalid_batch.get("isError") is True,
            "invalid batch vertex index should fail")
    mesh_after_invalid = call_tool(url, "get_mesh", {"objectId": cube_id})
    require(mesh_after_invalid["vertices"][3:6] == mesh_batch_undone["vertices"][3:6],
            "invalid batch mutated the mesh")

    call_tool(url, "select_objects", {"ids": [cube_id], "mode": "object"})

    bone = call_tool(url, "create_bone", {
        "name": "MCP smoke joint",
        "parentId": "",
        "head": [3.25, 0.65, 1.1],
        "length": 0.8,
    })
    bone_id = bone["id"]
    posed = call_tool(url, "set_bone_transform", {
        "boneId": bone_id,
        "rotation": [0, 0, 20],
    })
    require(abs(posed["rotation"][2] - 20) < 1e-6, "bone pose did not apply")

    bound = call_tool(url, "bind_skin", {"objectIds": [cube_id]})
    require(bound["objects"][0]["skin"]["bound"] is True, "skin was not bound")
    call_tool(url, "unbind_skin", {"objectIds": [cube_id]})

    # Topology tools -----------------------------------------------------
    mesh = call_tool(url, "get_mesh", {"objectId": cube_id, "includeEdges": True})
    base_face_count = mesh["faceCount"]
    base_vertex_count = mesh["vertexCount"]
    base_edge_pair = mesh["edges"][:2]

    extruded = call_tool(url, "extrude_faces", {
        "objectId": cube_id, "faceIndices": [0], "distance": 0.1,
    })
    require(extruded["faceCount"] > base_face_count, "extrude_faces added no faces")
    call_tool(url, "undo")
    restored = call_tool(url, "get_mesh", {"objectId": cube_id})
    require(restored["faceCount"] == base_face_count,
            "undo did not restore face topology")

    split = call_tool(url, "split_edges", {
        "objectId": cube_id, "edges": [base_edge_pair],
    })
    require(split["vertexCount"] == base_vertex_count + 1,
            "split_edges did not add exactly one vertex")
    require(split["selection"]["mode"] == "vertex", "split_edges did not enter vertex mode")
    require(len(split["selection"]["vertices"]) == 1, "split_edges did not select its vertex")
    call_tool(url, "undo")
    restored = call_tool(url, "get_mesh", {"objectId": cube_id})
    require(restored["vertexCount"] == base_vertex_count,
            "undo did not restore split topology")

    merged = call_tool(url, "merge_vertices", {
        "objectId": cube_id, "vertexIndices": [0, 1],
    })
    require(merged["vertexCount"] < base_vertex_count, "merge_vertices did not reduce vertices")
    call_tool(url, "undo")

    cut = call_tool(url, "loop_cut", {
        "objectId": cube_id, "edge": base_edge_pair, "offset": 0.25,
    })
    require(cut["faceCount"] > base_face_count, "loop_cut added no faces")
    require(len(cut["selection"]["edges"]) > 0, "loop_cut selected no edges")
    call_tool(url, "undo")

    edge_extruded = call_tool(url, "extrude_edges", {
        "objectId": cube_id, "edges": [base_edge_pair], "distance": 0.1,
    })
    require(edge_extruded["faceCount"] > base_face_count,
            "extrude_edges added no faces")
    call_tool(url, "undo")

    deleted = call_tool(url, "delete_vertices", {
        "objectId": cube_id, "vertexIndices": [0],
    })
    require(deleted["vertexCount"] == base_vertex_count - 1,
            "delete_vertices did not remove one vertex")
    call_tool(url, "undo")

    removed_faces = call_tool(url, "delete_faces", {
        "objectId": cube_id, "faceIndices": [0],
    })
    require(removed_faces["faceCount"] < base_face_count,
            "delete_faces did not remove a face")
    call_tool(url, "undo")

    mesh = call_tool(url, "get_mesh", {"objectId": cube_id})
    removed_face_vertices = mesh["faces"][0]
    call_tool(url, "delete_faces", {"objectId": cube_id, "faceIndices": [0]})
    created_face = call_tool(url, "create_face", {
        "objectId": cube_id, "vertexIndices": removed_face_vertices,
    })
    require(created_face["faceCount"] == base_face_count,
            "create_face did not restore the deleted quad")
    require(created_face["selection"]["mode"] == "face",
            "create_face did not enter face mode")
    require(len(created_face["selection"]["faces"]) == 1,
            "create_face did not select the new face")
    call_tool(url, "undo")
    call_tool(url, "undo")

    call_tool(url, "set_camera", {
        "target": [1, 1, 0], "yaw": 25, "pitch": 12, "distance": 7, "fov": 40,
    })
    call_tool(url, "focus_view", {"all": True})

    marker = call_tool(url, "create_primitive", {"kind": "sphere", "name": "Undo marker"})
    marker_id = marker["id"]
    call_tool(url, "undo")
    after_undo = call_tool(url, "get_scene")
    require(marker_id not in {obj["id"] for obj in after_undo["objects"]},
            "undo did not remove marker")
    call_tool(url, "redo")
    after_redo = call_tool(url, "get_scene")
    require(marker_id in {obj["id"] for obj in after_redo["objects"]},
            "redo did not restore marker")
    call_tool(url, "delete_objects", {"ids": [marker_id]})

    call_tool(url, "delete_bone", {"boneId": bone_id})
    call_tool(url, "delete_objects", {"ids": [cube_id]})

    # Notifications are accepted without a body.
    status, body = post(url, {"jsonrpc": "2.0", "method": "notifications/initialized"})
    require(status == 202, f"notification should return 202, got {status}: {body}")

    # Browser-originated requests are rejected to protect the local editor.
    status, _ = post(url, {
        "jsonrpc": "2.0", "id": 999, "method": "ping",
    }, origin="https://example.invalid")
    require(status == 403, f"Origin should be rejected, got {status}")

    invalid = rpc(url, "tools/call", {"name": "definitely_not_a_tool", "arguments": {}})
    require(invalid.get("isError") is True, "unknown tool should be an MCP error result")

    print("MCP smoke test passed.")
    print(f"  endpoint: {url}")
    print(f"  tools:    {len(tool_names)}")
    print("  scene, objects, mesh, materials, joints, skin, camera, undo/redo: OK")
    print("  batch welded-vertex moves (single undo step, atomic validation): OK")
    print("  effective UVs (auto-box and includeUVs switch): OK")
    print("  viewport PNG capture (clean + HUD, dimensions, MIME): OK")
    print("  topology (split/merge/delete/loop cut/extrude/create face): OK")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:6712/mcp")
    parser.add_argument("--launch", metavar="EXECUTABLE",
                        help="Launch a fresh Mimic process in headless mode.")
    parser.add_argument("--port", type=int, default=0,
                        help="Port for --launch. 0 picks a free port (default).")
    args = parser.parse_args()

    process: subprocess.Popen | None = None
    log_file = None
    log_path: Path | None = None
    try:
        if args.launch:
            executable = str(Path(args.launch).resolve())
            if not Path(executable).is_file():
                raise AssertionError(f"Mimic executable not found: {executable}")
            port = args.port or free_port()
            url = f"http://127.0.0.1:{port}/mcp"
            log_fd, raw_log_path = tempfile.mkstemp(prefix="mimic-mcp-smoke-", suffix=".log")
            log_path = Path(raw_log_path)
            log_file = os.fdopen(log_fd, "w")
            environment = os.environ.copy()
            environment["QT_QPA_PLATFORM"] = "offscreen"
            environment["QSG_RHI_BACKEND"] = "software"
            environment["XDG_CURRENT_DESKTOP"] = "GNOME"
            process = subprocess.Popen(
                [executable, "--mcp-port", str(port)],
                stdout=log_file, stderr=subprocess.STDOUT, env=environment)
            wait_for_health(url, process, log_path)
        else:
            url = args.url
        return run_smoke(url, expect_blank_start=process is not None)
    finally:
        if log_file is not None:
            log_file.close()
        if process is not None and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
        if log_path and log_path.exists():
            log = log_path.read_text(errors="replace")
            if process is not None and process.returncode not in (0, -15):
                print(log[-4000:], file=sys.stderr)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:
        print(f"MCP smoke test FAILED: {error}", file=sys.stderr)
        sys.exit(1)
