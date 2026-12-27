#!/usr/bin/env python3
"""Measure how much of a spreadsheet's build grids a script can read, by matching gear cells against the item catalog. Standard library only.

A build grid is a block with slot labels (WEAPON, HEAD, ...) in one of the first three columns and one column per build. Unlabelled rows under a label hold alternatives for the same slot.

Usage: python3 -I tools/build_grid_match.py CATALOG.json FILE.xlsx... [--unmatched N] [--skip-hidden] [--column SHEET:LETTERS] [--matched N]
       python3 -I tools/build_grid_match.py --self-test

Prints per sheet with a "class" row: builds (class cells), gear entries (a cell split on commas, slashes, line breaks and "or"), entries whose name is exactly a catalog name, entries that contain a catalog name among other words, and the rest. CATALOG.json is the file tools/import_yaco.py writes. Adornment rows are not counted: they are not in that catalog.
"""
import argparse
import json
import pathlib
import re
import sys
from collections import Counter

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import xlsx_dump  # noqa: E402

SLOTS = {"weapon", "offhand", "off-hand", "head", "headpiece", "armor", "legs", "legwear", "accessory", "accessory 1", "accessory 2"}


def norm(s):
    s = re.sub(r"\([^)]*\)", " ", s.lower().replace("’", "'"))
    return " ".join(re.sub(r"[^a-z0-9' ]", " ", s).split())


def entries(value):
    return [n for part in re.split(r"[,/\n]|\bor\b", value) if (n := norm(part))]


def grid(sheet):
    """(number of builds, gear entries) of one sheet."""
    rows = {}
    for (row, col), (_, value) in sorted(sheet["cells"].items()):
        rows.setdefault(row, []).append((col, value.strip()))
    builds, found, block, last = 0, [], False, 0
    for row, cells in sorted(rows.items()):
        label = next((v.lower().rstrip(": ") for c, v in cells if c <= 3), "")
        if label == "class":
            builds += sum(c > 3 for c, _ in cells)
        if label:
            block = label in SLOTS
        elif row > last + 1:
            block = False
        last = row
        if block:
            found += [e for c, v in cells if c > 3 for e in entries(v)]
    return builds, found


def classify(entry, names, longest_first):
    if entry in names:
        return "exact"
    padded = f" {entry} "
    return "contains" if any(f" {n} " in padded for n in longest_first) else "other"


def self_test():
    cells = [(1, 1, "CLASS"), (1, 5, "Deity"), (2, 1, "WEAPON"), (2, 5, "Iron Bow, any lute"), (3, 5, "best Iron Bow you have"),
             (4, 1, "Adorns"), (4, 5, "Ruby"), (9, 5, "Iron Bow")]
    builds, found = grid({"cells": {(r, c): ("", v) for r, c, v in cells}})
    assert builds == 1 and found == ["iron bow", "any lute", "best iron bow you have"], found
    assert [classify(e, {"iron bow"}, ["iron bow"]) for e in found] == ["exact", "other", "contains"]
    print("ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("catalog", nargs="?")
    ap.add_argument("files", nargs="*")
    ap.add_argument("--unmatched", type=int, default=0, help="also list the N most frequent entries that are not exact")
    ap.add_argument("--matched", type=int, default=0, help="also list the N most frequent entries that are exactly a catalog name")
    ap.add_argument("--skip-hidden", action="store_true")
    ap.add_argument("--column", metavar="SHEET:LETTERS", help="match one column of one sheet (a table of items) instead of build grids")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.files:
        ap.error("give the catalog and at least one xlsx")
    with open(a.catalog, encoding="utf-8") as f:
        names = {norm(i["name"]) for i in json.load(f)["items"]}
    longest = sorted((n for n in names if n), key=len, reverse=True)
    total, rest, hits = Counter(), Counter(), Counter()
    for path in a.files:
        for sheet in xlsx_dump.read(path):
            if a.skip_hidden and sheet["hidden"]:
                continue
            builds, found = grid(sheet)
            if a.column:
                name, _, letters = a.column.rpartition(":")
                if sheet["name"] != name:
                    continue
                col = xlsx_dump.position(letters + "1")[1]
                builds, found = 0, [n for (_, c), (_, v) in sorted(sheet["cells"].items()) if c == col and (n := norm(v))]
            elif not (builds and found):
                continue
            count = Counter(classify(e, names, longest) for e in found)
            rest.update(e for e in found if e not in names)
            hits.update(e for e in found if e in names)
            total.update(count, builds=builds, entries=len(found))
            print(f"{pathlib.Path(path).stem} | {xlsx_dump.one_line(sheet['name'])}{' [hidden]' if sheet['hidden'] else ''}: builds {builds}, "
                  f"entries {len(found)}, exact {count['exact']}, contains {count['contains']}, other {count['other']}")
    print("total: " + ", ".join(f"{k} {total[k]}" for k in ("builds", "entries", "exact", "contains", "other")))
    for title, counts, n in (("not exact", rest, a.unmatched), ("exact", hits, a.matched)):
        if n:
            print(f"{title}:")
        for entry, times in counts.most_common(n):
            print(f"{times:4} {entry}")


if __name__ == "__main__":
    main()
