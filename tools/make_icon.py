#!/usr/bin/env python3
"""Draws the app icon: a corked vial behind a pair of goggles, as pixel art on a 32 by 32 grid.

The picture is our own drawing, made from the shapes below, and no game art goes into it.
The glass over the flask shows it enlarged, most in the middle, so that it bulges.

There are two icons, for the phone's light and dark appearance. Only the background differs.

    python3 -I tools/make_icon.py            writes icon.png and icon-dark.png in App/Assets.xcassets/AppIcon.appiconset,
                                             and the logo shown in the app
    python3 -I tools/make_icon.py out.png    writes out.png and out-dark.png somewhere else, to look at a change first
"""
import math
import struct
import sys
import zlib
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import guard_write
import usage

GRID, SIZE = 32, 1024
BACKS = {"": (226, 220, 200), "-dark": (18, 22, 17)}  # parchment for the light appearance, near black for the dark
BACK, OUTLINE = BACKS[""], (12, 12, 10)
GLASS, SHINE = (190, 214, 200), (236, 246, 238)
SWIRL = ((58, 178, 84), (52, 120, 222), (218, 62, 50))  # three arms of a vortex, in the game's colours for superior, famed and ornate
CORK, CORK_DARK = (176, 126, 70), (128, 86, 44)
BRASS, BRASS_LIGHT, BRASS_DARK = (214, 170, 60), (246, 214, 120), (140, 104, 30)
LENSES = ((9.5, 16.5), (22.5, 16.5))  # the centres of the two glasses
GLASS_RADIUS, RIM_RADIUS = 4.9, 6.4
PIVOT, TILT = (16, 16.5), math.radians(14)  # the goggles are turned about this point, clockwise
FLASK_SCALE = 1.25
FLASK_AT = (9.7, 17.9)  # where the middle of the swirl is drawn
TINT = (96, 140, 150)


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


def turned(x, y, back=False):
    """A point of the picture in the goggles' own upright frame, or with `back` the other way round."""
    angle = -TILT if back else TILT
    dx, dy = x - PIVOT[0], y - PIVOT[1]
    return (PIVOT[0] + dx * math.cos(angle) + dy * math.sin(angle), PIVOT[1] - dx * math.sin(angle) + dy * math.cos(angle))


def scene(x, y):
    # The flask is drawn larger than its own grid and moved, so that the swirl lies behind the left glass.
    cx, cy = FLASK_AT
    return flask(15 + (x - cx) / FLASK_SCALE - 1.77, 16 + (y - cy) / FLASK_SCALE + 1.77) or BACK


def pixel(col, row):
    x, y = col + 0.5, row + 0.5
    u, v = turned(x, y)  # the goggles sit askew; their shapes are easier to say upright
    for lens in LENSES:
        far = math.hypot(u - lens[0], v - lens[1])
        if far <= GLASS_RADIUS:
            # Enlarged in the middle and not at all at the rim, so the picture bulges.
            zoom = 1.7 - 0.7 * (far / GLASS_RADIUS) ** 2
            cx, cy = turned(*lens, back=True)
            seen = scene(cx + (x - cx) / zoom, cy + (y - cy) / zoom)
            if math.hypot(u - lens[0] + 2.6, v - lens[1] + 2.6) < 0.8:
                return (255, 255, 255)
            if seen == BACK:
                # Glass with nothing behind it shows the background, with a breath of its own colour.
                return tuple(round(back * 0.88 + tint * 0.12) for back, tint in zip(BACK, TINT))
            return (min(seen[0] + 22, 255), min(seen[1] + 26, 255), min(seen[2] + 24, 255))
        if far <= RIM_RADIUS:
            return BRASS_LIGHT if u + v < lens[0] + lens[1] - 5 else BRASS_DARK if u + v > lens[0] + lens[1] + 6 else BRASS
    left, right = LENSES[0][0], LENSES[1][0]
    level = v - LENSES[0][1]
    if left < u < right and abs(level) <= 1.2:
        return BRASS  # the bridge between the two glasses
    # A dark line around the brass, so that the goggles stand out from the flask and the background.
    if any(math.hypot(u - lens[0], v - lens[1]) <= RIM_RADIUS + 1 for lens in LENSES) or (left < u < right and abs(level) <= 2.2):
        return OUTLINE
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
    usage.check(__doc__)
    root = Path(__file__).resolve().parent.parent
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "App/Assets.xcassets/AppIcon.appiconset/icon.png"
    out, = guard_write.check(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    for suffix, back in BACKS.items():
        BACK = back
        icon, = guard_write.check(out.with_name(out.stem + suffix + out.suffix))
        png(icon)
        print(icon)
        if len(sys.argv) == 1:  # the same picture for use inside the app, which cannot show its own icon
            logo, = guard_write.check(root / "App/Assets.xcassets/Logo.imageset" / ("logo" + suffix + ".png"))
            png(logo)
