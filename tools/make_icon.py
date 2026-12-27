#!/usr/bin/env python3
"""Draws the app icon: a corked vial under a magnifying glass, as pixel art on a 32 by 32 grid.

The picture is our own drawing, made from the shapes below, and no game art goes into it.
The glass shows the flask enlarged, most in the middle, so that it bulges.

There are two icons, for the phone's light and dark appearance. Only the background differs.

    python3 -I tools/make_icon.py            writes icon.png and icon-dark.png in App/Assets.xcassets/AppIcon.appiconset
    python3 -I tools/make_icon.py out.png    writes out.png and out-dark.png somewhere else, to look at a change first
"""
import math
import struct
import sys
import zlib
from pathlib import Path

GRID, SIZE = 32, 1024
BACKS = {"": (226, 220, 200), "-dark": (18, 22, 17)}  # parchment for the light appearance, near black for the dark
BACK, OUTLINE = BACKS[""], (12, 12, 10)
GLASS, SHINE = (190, 214, 200), (236, 246, 238)
SWIRL = ((58, 178, 84), (52, 120, 222), (218, 62, 50))  # three arms of a vortex, in the game's colours for superior, famed and ornate
CORK, CORK_DARK = (176, 126, 70), (128, 86, 44)
BRASS, BRASS_LIGHT, BRASS_DARK = (214, 170, 60), (246, 214, 120), (140, 104, 30)
LENS = (14.5, 16.5, 5.5, 7.2)  # centre x, centre y, radius of the glass, radius with the rim


def flask(x, y):
    """The colour of the flask at a point on the grid, or None outside it: a corked vial that leans to the right."""
    along = ((x - 15) - (y - 16)) / math.sqrt(2)   # from the rounded bottom, lower left, towards the cork
    across = ((x - 15) + (y - 16)) / math.sqrt(2)
    if 9.5 <= along <= 13.5 and abs(across) <= 3.2:
        return CORK_DARK if across > 0.8 else CORK
    wide = 5.6 if 7.5 <= along < 9.5 else 4.6      # the lip is wider than the tube
    edge = math.hypot(along + 6, across) if along < -6 else abs(across)
    if along >= 9.5 or edge > wide:
        return None
    if edge > wide - 1.3 or along > 8.4:
        return OUTLINE
    if along < 1 + across * 0.5:                   # the liquid lies level although the vial leans
        far, turn = math.hypot(along + 2.5, across), math.atan2(across, along + 2.5)
        return SWIRL[int(turn * 3 / (2 * math.pi) + far * 0.45 + 3.8) % 3]
    return SHINE if across < -0.8 else GLASS


def scene(x, y):
    return flask(x, y) or BACK


def pixel(col, row):
    x, y = col + 0.5, row + 0.5
    cx, cy, glass, rim = LENS
    far = math.hypot(x - cx, y - cy)
    if far <= glass:
        # Enlarged in the middle and not at all at the rim, so the picture bulges.
        zoom = 1.7 - 0.7 * (far / glass) ** 2
        r, g, b = scene(cx + (x - cx) / zoom, cy + (y - cy) / zoom)
        glint = math.hypot(x - cx + 3.2, y - cy + 3.2) < 0.8
        return (255, 255, 255) if glint else (min(r + 22, 255), min(g + 26, 255), min(b + 24, 255))
    if far <= rim:
        return BRASS_LIGHT if x + y < cx + cy - 6 else BRASS_DARK if x + y > cx + cy + 8 else BRASS
    along, across = (x - cx + y - cy) / math.sqrt(2), abs(x - y - cx + cy) / math.sqrt(2)
    if rim < along <= rim + 8 and across <= 1.8:
        return BRASS_DARK if across > 1.0 else BRASS
    return scene(x, y)


def png(path):
    rows = [[pixel(col, row) for col in range(GRID)] for row in range(GRID)]
    scale = SIZE // GRID
    raw = b"".join(b"\x00" + b"".join(bytes(c) * scale for c in row) for row in rows for _ in range(scale))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    head = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    root = Path(__file__).resolve().parent.parent
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "App/Assets.xcassets/AppIcon.appiconset/icon.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    for suffix, back in BACKS.items():
        BACK = back
        png(out.with_name(out.stem + suffix + out.suffix))
        print(out.with_name(out.stem + suffix + out.suffix))
        if len(sys.argv) == 1:  # the same picture for use inside the app, which cannot show its own icon
            png(root / "App/Assets.xcassets/Logo.imageset" / ("logo" + suffix + ".png"))
