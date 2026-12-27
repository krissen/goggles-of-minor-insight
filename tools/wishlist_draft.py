#!/usr/bin/env python3
"""Draft wishlists from the build grid of a spreadsheet, one file for each build column. Standard library only.

A draft is a starting point that the player edits: the sheet is someone's build as they wrote it, names are matched only when they are exactly a catalog name, and the rest is listed under "unmatched" to be fixed by hand (with the catalog names found inside it, if any). The order of the entries is the order of the sheet and says nothing sure about preference, so no rank is written.

Usage: python3 -I tools/wishlist_draft.py CATALOG.json FILE.xlsx --sheet NAME [--sheet NAME ...] -o DIR
       python3 -I tools/wishlist_draft.py --self-test

A wishlist is JSON: name, optional class, purpose and inspiredBy, and entries of slot, item (the catalog id), name, and optionally note and rank. The app would match a scanned item on the id; a name the catalog has twice gives one entry for each id.
"""
import argparse
import json
import pathlib
import re
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import xlsx_dump  # noqa: E402
from build_grid_match import entries, label_of, norm, rows_of, slot_cells  # noqa: E402


def builds(sheet):
    """(column, name, class, specialisation) of each build: the columns of a "class" row."""
    header, inside, spec, found = [], True, {}, []  # rows above the first label are titles too
    for _, cells in rows_of(sheet):
        label = label_of(cells)
        if label:
            inside = label == "build"
            if inside:
                header = []
        if inside:
            header.append({c: v for c, v in cells if c > 3})
        if label == "class":
            found += [[c, header, v] for c, v in cells if c > 3]
        if label == "specialization":
            spec.update((c, v) for c, v in cells if c > 3)
    out = []
    for column, head, cls in found:
        # A title can start one or two columns left of its build, where cells are merged.
        words = [next((row[c] for c in (column, column - 1, column - 2) if c in row), "") for row in head]
        out.append((column, clean(" ".join(w for w in words if w)), clean(cls), clean(spec.get(column, ""))))
    return out


def clean(text):
    return " ".join(xlsx_dump.one_line(text).replace(" / ", " ").split())


def drafts(sheet, items, source):
    by_name = {}
    for item in items:
        by_name.setdefault(norm(item["name"]), []).append(item)
    longest = sorted((n for n in by_name if n), key=len, reverse=True)
    cells = list(slot_cells(sheet))
    columns = builds(sheet)
    for column, name, cls, spec in columns:
        listed, unmatched = {}, {}
        for _, col, slot, value in cells:
            if col != column:
                continue
            for written, key in entries(value):
                for item in by_name.get(key, []):
                    listed.setdefault((slot, item["id"]), {"slot": slot, "item": item["id"], "name": item["name"]})
                if key not in by_name:
                    inside = [by_name[n][0]["name"] for n in longest if f" {n} " in f" {key} "]
                    unmatched.setdefault((slot, key), {"slot": slot, "text": clean(written), **({"suggestions": inside} if inside else {})})
        yield {
            "name": name or f"{sheet['name']}, column {column}",
            **({"class": cls} if cls else {}),
            "purpose": ", ".join(filter(None, (clean(sheet["name"]), spec))),
            "inspiredBy": source,
            "entries": list(listed.values()),
            "unmatched": list(unmatched.values()),
        }


def outside(sheet):
    """Gear cells that stand in no build's column, and so are in no draft."""
    columns = {b[0] for b in builds(sheet)}
    return [v for _, col, _, v in slot_cells(sheet) if col not in columns and entries(v)]


def self_test():
    cells = [(1, 1, "BUILD"), (1, 4, "Test run"), (2, 1, "CLASS"), (2, 5, "Mage"), (2, 8, "Thief"), (3, 1, "WEAPON"),
             (3, 5, "Iron Bow, any lute"), (4, 5, "Iron Bow"), (4, 8, "best Oak Bow you have"), (5, 1, "Adorns"), (5, 5, "Oak Bow"),
             (6, 1, "ARMOR"), (6, 7, "Iron Bow")]
    sheet = {"name": "S", "cells": {(r, c): ("", v) for r, c, v in cells}}
    items = [{"id": "iron-bow", "name": "Iron Bow"}, {"id": "oak-bow", "name": "Oak Bow"}, {"id": "oak-bow-2", "name": "Oak Bow"}]
    first, second = drafts(sheet, items, "invented")
    assert first["name"] == "Test run" and first["class"] == "Mage"
    assert first["entries"] == [{"slot": "weapon", "item": "iron-bow", "name": "Iron Bow"}]
    assert first["unmatched"] == [{"slot": "weapon", "text": "any lute"}]
    assert second["entries"] == [] and second["unmatched"] == [{"slot": "weapon", "text": "best Oak Bow you have", "suggestions": ["Oak Bow"]}]
    assert outside(sheet) == ["Iron Bow"]
    print("ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("catalog", nargs="?")
    ap.add_argument("file", nargs="?", type=pathlib.Path)
    ap.add_argument("--sheet", action="append", help="a sheet with a build grid; may be given more than once")
    ap.add_argument("-o", "--output", type=pathlib.Path, help="directory for the drafts")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not (a.file and a.sheet and a.output):
        ap.error("give the catalog, the xlsx, --sheet and -o")
    with open(a.catalog, encoding="utf-8") as f:
        items = json.load(f)["items"]
    sheets = {s["name"]: s for s in xlsx_dump.read(a.file)}
    if missing := [n for n in a.sheet if n not in sheets]:
        sys.exit(f"no sheet {missing} in {a.file}")
    a.output.mkdir(parents=True, exist_ok=True)
    for name in a.sheet:
        sheet = sheets[name]
        slug = re.sub(r"[^a-z0-9]+", "-", f"{a.file.stem}-{name}".lower()).strip("-")
        for number, draft in enumerate(drafts(sheet, items, f"{a.file.name}, sheet {name}"), 1):
            path = a.output / f"{slug}-{number}.json"
            path.write_text(json.dumps(draft, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            print(f"{path.name}: {draft.get('class', '?')} | {draft['name']} | entries {len(draft['entries'])}, unmatched {len(draft['unmatched'])}")
            if draft["unmatched"]:
                print("    " + "; ".join(f"{u['slot']}: {u['text']}" for u in draft["unmatched"]))
        for value in outside(sheet):
            print(f"  in no build column of {name}: {xlsx_dump.one_line(value)}")


if __name__ == "__main__":
    main()
