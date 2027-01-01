#!/usr/bin/env python3
"""The WCAG contrast of the text in boxes of a picture, such as a screenshot of a page (needs ImageMagick).

    python3 -I tools/measure_contrast.py PICTURE NAME=WIDTHxHEIGHT+X+Y...

The ground is the box's most common colour, the text the colour furthest from it in luminance that at least five
pixels have, so that a stray edge pixel does not count. A box should hold one text and its ground only.
"""
import collections
import re
import subprocess
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import usage


def luminance(rgb):
    parts = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (v / 255 for v in rgb)]
    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]


def contrast(picture, box):
    pixels = subprocess.run(["magick", picture, "-crop", box, "-depth", "8", "txt:-"], check=True, capture_output=True, text=True).stdout
    counts = collections.Counter(tuple(map(int, rgb)) for rgb in re.findall(r": \((\d+),(\d+),(\d+)", pixels))
    ground = counts.most_common(1)[0][0]
    text = max((colour for colour, n in counts.items() if n >= 5), key=lambda c: abs(luminance(c) - luminance(ground)))
    light, dark = sorted((luminance(text), luminance(ground)), reverse=True)
    return (light + 0.05) / (dark + 0.05), text, ground


if __name__ == "__main__":
    usage.check(__doc__)
    if len(sys.argv) < 3 or not all("=" in box for box in sys.argv[2:]):
        sys.exit(__doc__)
    for argument in sys.argv[2:]:
        name, box = argument.split("=", 1)
        ratio, text, ground = contrast(sys.argv[1], box)
        print(f"{name}: {ratio:.2f}:1, text {text} on {ground}")
