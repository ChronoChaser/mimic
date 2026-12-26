"""Build Whack's SVG lockups and native icon containers from the vector mark."""
from pathlib import Path
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[1] / "assets/branding/whack"


def containers(images):
    sizes = sorted(n for n in images if n <= 256)
    offset = 6 + 16 * len(sizes)
    ico = struct.pack("<HHH", 0, 1, len(sizes))
    for size in sizes:
        ico += struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(images[size]), offset)
        offset += len(images[size])
    (ROOT / "app-icon.ico").write_bytes(ico + b"".join(images[n] for n in sizes))
    slots = [("icp4",16), ("icp5",32), ("icp6",64), ("ic07",128), ("ic08",256),
             ("ic09",512), ("ic10",1024), ("ic11",32), ("ic12",64), ("ic13",256), ("ic14",512)]
    entries = [(tag.encode() + struct.pack(">I", 8 + len(images[n])), images[n]) for tag, n in slots]
    toc = b"".join(header for header, _ in entries)
    data = b"TOC " + struct.pack(">I", len(toc)+8) + toc + b"".join(h+b for h,b in entries)
    (ROOT / "app-icon.icns").write_bytes(b"icns" + struct.pack(">I", 8+len(data)) + data)


def render(name, width, height):
    return subprocess.check_output(["magick", "-background", "none", "-size", f"{width}x{height}",
                                    "RSVG:" + str(ROOT / name), "-strip", "PNG32:-"])


def build():
    mark = (ROOT / "spellbook-mark.svg").read_text().split(">",1)[1].split("</svg>")[0]
    svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 '
    badge = svg + '''1024 1024">
  <defs><linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
    <stop stop-color="#443A6C"/><stop offset="1" stop-color="#141A32"/>
  </linearGradient></defs>
  <rect x="32" y="32" width="960" height="960" rx="218" fill="url(#bg)"/>
  <rect x="34" y="34" width="956" height="956" rx="216" fill="none" stroke="#B8A4EA" stroke-opacity=".35" stroke-width="4"/>
  <g transform="translate(-94 -77) scale(1.185)">''' + mark + '</g>\n</svg>\n'
    wordmark = svg + '''730 200">
  <g transform="translate(-55 -62) scale(.33)">''' + mark + '''</g>
  <g transform="translate(257 41)" fill="none" stroke="#F3EFFC" stroke-width="15" stroke-linecap="square" stroke-linejoin="bevel">
    <path d="M9 24 25 94H35L55 49 75 94H85L101 24"/>
    <path d="M128 24V94M128 59H186M186 24V94"/>
    <path d="M213 94 245 24H255L287 94M226 71H274"/>
    <path d="M369 34 356 24H323L309 38V80L323 94H356L369 84"/>
    <path d="M397 24V94M399 67 453 24M420 51 455 94"/>
  </g>
</svg>
'''
    (ROOT / "app-icon.svg").write_text(badge)
    (ROOT / "logo-on-dark.svg").write_text(wordmark)
    (ROOT / "logo-on-dark.png").write_bytes(render("logo-on-dark.svg",1460,400))
    (ROOT / "spellbook-mark.png").write_bytes(render("spellbook-mark.svg",1328,1044))
    images = {n:render("app-icon.svg",n,n) for n in [16,24,32,48,64,128,256,512,1024]}
    for n in [256,1024]:
        (ROOT / f"app-icon-{n}.png").write_bytes(images[n])
    containers(images)


if __name__ == "__main__":
    build()
