#!/usr/bin/env python3
"""Cuts test fixtures for the raid reader from the rows of tools/measure_raid.swift.

    tools/raid_fixtures.py OUT_DIR local/raid-measure/0634.tsv ...

One file a recording, raid-NAME.txt: a time in seconds and the lines of the screen from then on. Only lines the game
itself writes are kept (headings, raid names, buttons, costs), so no player or kingdom name can reach a fixture. What
stands in a raid's place is "?" unless it is like a name in the catalog, and the app's own notices are left out. A row is written when those lines change, and every 0.25 s while the picture moves.
"""
import csv
import difflib
import functools
import json
import pathlib
import re
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import guard_write
import usage
from raid_rules import changed

KEPT = re.compile(r"START RAID|\d ?orns|Started:|HOLD TO BATTLE|KINGDOM RAIDS|SUMMON A RAID|LOBBY|RAID COMPLETE|Battle with Kingdom")
OWN = re.compile(r"orns\W.*today")
ITEMS = pathlib.Path(__file__).resolve().parent.parent / "Sources/GogglesCore/Resources/items.json"


@functools.cache
def raids():
    # The dungeon is no raid, but a recording opens its page.
    return [name.upper() for name in json.loads(ITEMS.read_text())["raids"]] + ["MIMICKING OF KINGS"]


def named(line):
    """The line if it can be a raid's name, read right or nearly so."""
    return line if difflib.get_close_matches(line.replace(" (BERSERK)", "").upper(), raids(), 1, 0.6) else "?"


def kept(text):
    lines = [line for line in text.split(" | ") if not OWN.search(line)]
    out = []
    for i, line in enumerate(lines):
        if line == "Kingdom Raid" and i + 1 < len(lines):
            out += [line, named(lines[i + 1])]
        elif KEPT.search(line):
            out.append(line)
    return " | ".join(out)


def main(out, paths):
    for path in paths:
        with open(path, newline="") as f:
            rows = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
        written, last, at, previous = [], None, 0.0, rows[0]
        for row in rows:
            t, text = float(row["t"]), kept(row["text"])
            if text != last or (changed(previous, row) and t - at >= 0.25) or row is rows[-1]:
                written.append(f"{t:.3f}\t{text}\n")
                last, at = text, t
            previous = row
        name = path.rsplit("/", 1)[-1].removesuffix(".tsv")
        with open(f"{out}/raid-{name}.txt", "w") as f:
            f.writelines(written)
        print(f"raid-{name}.txt: {len(written)} rows of {len(rows)}")


if __name__ == "__main__":
    usage.check(__doc__)
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    out, = guard_write.check(sys.argv[1])
    main(out, sys.argv[2:])
