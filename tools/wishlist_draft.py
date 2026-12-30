#!/usr/bin/env python3
"""Draft wishlists from the build grid of a spreadsheet, one file for each build column. Standard library only.

A draft is a starting point that the player edits: the sheet is someone's build as they wrote it, names are matched only when they are exactly a catalog name, and the rest is listed under "unmatched" to be fixed by hand (with the catalog names found inside it, if any). The order of the entries is the order of the sheet and says nothing sure about preference, so no rank is written.

Usage: python3 -I tools/wishlist_draft.py CATALOG.json FILE.xlsx --sheet NAME [--sheet NAME ...] -o DIR [--overview FILE] [--short-forms FILE] [--force]
       python3 -I tools/wishlist_draft.py --self-test

--overview writes all the drafted lists as one page to read, in Swedish, in the order the sheets were given, with the items that most lists name at the top. A draft that differs from the file already there is not written over without --force, since that file may hold the player's edits.

--short-forms reads the table that build_grid_match.py --adornments --short-forms writes: an adornment the sheet names in other words gets the name chosen there.

A list whose name or purpose states a specialization in specializations.json gets its statPriority.

A wishlist is JSON: format (1), name, optional class, purpose, inspiredBy and statPriority, and entries of slot, item (the catalog id), name, and optionally note, rank and adornments: what the item should be adorned with, each a name and, when told, item (the catalog id), count, quality, note, shared ("armor": meant for the armor as a whole, so it stands on every armor piece but counts once) and or (other adornments, each a name, item and note, any of which does instead, in the same number and quality). An adornment row of the sheet gives them to the entries of its slot. The app would match a scanned item on the id; a name the catalog has twice gives one entry for each id.
"""
import argparse
import json
import pathlib
import re
import sys
from collections import Counter

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import guard_write
import xlsx_dump
from build_grid_match import (
    adornment_cells,
    adornments,
    catalog_name,
    entries,
    is_adornment,
    label_of,
    norm,
    read_short_forms,
    rows_of,
    slot_cells,
)

# What a specialization makes a build after, by the game's own text for it, in the form of a wishlist's statPriority.
# Blade of Finesse: "Your attack grows when equipped with less defence."
SPECIALIZATIONS = json.loads((pathlib.Path(__file__).resolve().parent / "specializations.json").read_text(encoding="utf-8"))


def stated_priority(*texts):
    said = " ".join(texts).lower()
    return [stat for name, priority in SPECIALIZATIONS.items() if name.lower() in said for stat in priority]


def builds(sheet):
    """(block, column, name, class, specialisation) of each build: the columns of each "class" row, block by block."""
    header, inside, spec, found, block = [], True, {}, [], 0  # rows above the first label are titles too
    for _, cells in rows_of(sheet):
        label = label_of(cells)
        if label:
            inside = label == "build"
            if inside:
                header = []
        if inside:
            header.append({c: v for c, v in cells if c > 3})
        if label == "class":
            block += 1
            found += [[block, c, header, v] for c, v in cells if c > 3]
            header = []  # the next block has its own title, or none
        if label == "specialization":
            spec.update(((block, c), v) for c, v in cells if c > 3)
    out = []
    for block, column, head, cls in found:
        # A title can start one or two columns left of its build, where cells are merged.
        words = [next((row[c] for c in (column, column - 1, column - 2) if c in row), "") for row in head]
        out.append((block, column, clean(" ".join(w for w in words if w)), clean(cls), clean(spec.get((block, column), ""))))
    return out


def clean(text):
    return " ".join(xlsx_dump.one_line(text).replace(" / ", " ").split())


def in_catalog(found, adornment_ids, short_forms):
    """An adornment as written, with the catalog's name and id where the name, or its short form, is one."""
    written = norm(found["name"])
    key = catalog_name(written, adornment_ids)
    if not key and written in short_forms:
        key = catalog_name(norm(short_forms[written]), adornment_ids)
        # "Ashen X" or "X (Ashen)": the name is replaced, the word must not be lost.
        if key and "ashen" in found["name"].lower() and not key.startswith("ashen "):
            found = {**found, "note": "ashen"}
    return {**found, "name": adornment_ids[key]["name"], "item": adornment_ids[key]["id"]} if key else found


def drafts(sheet, items, source, short_forms=None):
    short_forms = short_forms or {}
    by_name = {}
    for item in items:
        by_name.setdefault(norm(item["name"]), []).append(item)
    longest = sorted((n for n in by_name if n), key=len, reverse=True)
    cells = list(slot_cells(sheet))
    adorned = list(adornment_cells(sheet))
    adornment_ids = {key: found[0] for key, found in ((k, [i for i in v if is_adornment(i)]) for k, v in by_name.items()) if found}
    columns = builds(sheet)
    for block, column, name, cls, spec in columns:
        listed, unmatched = {}, {}
        for part, col, slot, value in cells:
            if (part, col) != (block, column):
                continue
            for written, key in entries(value):
                for item in by_name.get(key, []):
                    listed.setdefault((slot, item["id"]), {"slot": slot, "item": item["id"], "name": item["name"]})
                if key not in by_name:
                    inside = [by_name[n][0]["name"] for n in longest if f" {n} " in f" {key} "]
                    unmatched.setdefault((slot, key), {"slot": slot, "text": clean(written), **({"suggestions": inside} if inside else {})})
        others = {b[1] for b in columns if b[0] == block}
        for part, col, slot, value in adorned:
            # The sheets merge an adornment's cells, so its text mostly stands one column left of the build's.
            if part != block or not (col == column or col == column - 1 and col not in others):
                continue
            for found in adornments(value):
                target = found.pop("slot", slot)
                others_written = found.pop("or", [])
                found = in_catalog(found, adornment_ids, short_forms)
                if others_written:
                    found["or"] = [in_catalog(other, adornment_ids, short_forms) for other in others_written]
                pieces = ("head", "torso", "legs") if target == "armor" else (target,)
                if target == "armor":
                    found["shared"] = "armor"
                wearers = [e for e in listed.values() if e["slot"] in pieces]
                for entry in wearers:
                    if found not in entry.setdefault("adornments", []):
                        entry["adornments"].append(found)
                if not wearers:  # no item to carry it, so it is left for the player
                    home = pieces[-1] if len(pieces) == 1 else "torso"
                    unmatched.setdefault((home, "+" + found["name"]), {"slot": home, "text": "adornment: " + written_out(found)})
        purpose = ", ".join(filter(None, (clean(sheet["name"]), spec)))
        priority = stated_priority(name, purpose)
        yield {
            "format": 1,
            "name": name or f"{sheet['name']}, column {column}",
            **({"class": cls} if cls else {}),
            "purpose": purpose,
            **({"statPriority": priority} if priority else {}),
            "inspiredBy": source,
            "entries": list(listed.values()),
            "unmatched": list(unmatched.values()),
        }


def written_out(adornment):
    others = "".join(" or " + written_out(other) for other in adornment.get("or", []))
    words = [f"{adornment['count']}x" if "count" in adornment else "", f"{adornment['quality'].title()}+" if "quality" in adornment else "", adornment["name"]]
    return " ".join(filter(None, words)) + (f" ({adornment['note']})" if "note" in adornment else "") + others


def outside(sheet):
    """Gear cells that stand in no build's column, and so are in no draft."""
    columns = {b[:2] for b in builds(sheet)}
    return [v for block, col, _, v in slot_cells(sheet) if (block, col) not in columns and entries(v)]


SLOT_NAMES = {"weapon": "weapon", "off_hand": "off-hand", "head": "head", "torso": "armor", "legs": "legs", "accessory": "accessory"}


def overview(lists):
    """The lists as one Markdown page in Swedish. The game's own words stay in English."""
    counts = Counter(key for draft in lists for key in {(e["name"], e["slot"]) for e in draft["entries"]})
    common = sorted(((n, key) for key, n in counts.items() if n > 1), key=lambda c: (-c[0], c[1]))
    out = ["# Önskelistor: översikt", "",
           f"{len(lists)} listor. Utkasten kommer ur ett kalkylblad och är inte kontrollerade för hand. \"Omatchat\" är text som inte är exakt ett föremålsnamn.",
           "", "## Jaga först", "", "Föremål som står i flest listor (minst två).", "",
           "| Föremål | Slot | Antal listor |", "|---|---|---|"]
    out += [f"| {name} | {SLOT_NAMES[slot]} | {n} |" for n, (name, slot) in common]
    for draft in lists:
        who = f" ({draft['class']})" if "class" in draft else ""
        out += ["", f"## {draft['purpose']}: {draft['name']}{who}", ""]
        for slot, title in SLOT_NAMES.items():
            have = list(dict.fromkeys(e["name"] for e in draft["entries"] if e["slot"] == slot))
            missing = [u["text"] for u in draft["unmatched"] if u["slot"] == slot]
            parts = [", ".join(have)] if have else []
            if missing:
                parts.append("*omatchat:* " + "; ".join(missing))
            worn = [written_out(a) for e in draft["entries"] if e["slot"] == slot for a in e.get("adornments", [])]
            if worn:
                parts.append("*adornments:* " + ", ".join(dict.fromkeys(worn)))
            if parts:
                out.append(f"- **{title}:** " + " · ".join(parts))
    return "\n".join(out) + "\n"


def self_test():
    cells = [(1, 1, "BUILD"), (1, 4, "Test run"), (2, 1, "CLASS"), (2, 5, "Mage"), (2, 8, "Thief"), (3, 1, "WEAPON"),
             (3, 5, "Iron Bow, any lute"), (4, 5, "Iron Bow"), (4, 8, "best Oak Bow you have"), (5, 1, "Adorns"), (5, 5, "Oak Bow"),
             (6, 1, "ARMOR"), (6, 7, "Iron Bow")]
    sheet = {"name": "S", "cells": {(r, c): ("", v) for r, c, v in cells}}
    items = [{"id": "iron-bow", "name": "Iron Bow"}, {"id": "oak-bow", "name": "Oak Bow"}, {"id": "oak-bow-2", "name": "Oak Bow"}]
    first, second = drafts(sheet, items, "invented")
    assert first["name"] == "Test run" and first["class"] == "Mage"
    assert first["entries"] == [{"slot": "weapon", "item": "iron-bow", "name": "Iron Bow", "adornments": [{"name": "Oak Bow"}]}]
    assert first["unmatched"] == [{"slot": "weapon", "text": "any lute"}]
    assert second["entries"] == [] and second["unmatched"] == [{"slot": "weapon", "text": "best Oak Bow you have", "suggestions": ["Oak Bow"]}]
    assert outside(sheet) == ["Iron Bow"] and first["format"] == 1
    stacked = [(1, 1, "CLASS"), (1, 5, "Mage"), (2, 1, "SPECIALIZATION"), (2, 5, "Ice"), (3, 1, "WEAPON"), (3, 5, "Iron Bow"),
               (5, 1, "CLASS"), (5, 5, "Thief"), (6, 1, "SPECIALIZATION"), (6, 5, "Fire"), (7, 1, "WEAPON"), (7, 5, "Oak Bow")]
    upper, lower = drafts({"name": "S", "cells": {(r, c): ("", v) for r, c, v in stacked}}, items, "invented")
    assert [e["item"] for e in upper["entries"]] == ["iron-bow"] and upper["purpose"] == "S, Ice"
    assert [e["item"] for e in lower["entries"]] == ["oak-bow", "oak-bow-2"] and lower["purpose"] == "S, Fire"
    swash = {(1, 1): "CLASS", (1, 5): "Mage", (2, 1): "SPECIALIZATION", (2, 5): "Blade of Finesse (Swashbuckler)", (3, 1): "WEAPON", (3, 5): "Iron Bow"}
    (low,) = drafts({"name": "S", "cells": {k: ("", v) for k, v in swash.items()}}, items, "invented")
    assert low["statPriority"] == ["defense:low"] and "statPriority" not in first and stated_priority("Disciple of Finesse") == []
    page = overview([first, second, first])
    assert "| Iron Bow | weapon | 2 |" in page and "- **weapon:** Iron Bow · *omatchat:* any lute" in page
    assert page.index("Test run") < page.index("(Thief)")
    rows = {(1, 1): "CLASS", (1, 5): "Mage", (2, 1): "WEAPON", (2, 5): "Iron Bow", (3, 1): "Adorns", (3, 4): "5x Oak Gems, Offhand: any gem",
            (4, 1): "Armor adorns", (4, 5): "Superior+ Elm Gem", (5, 1): "ARMOR", (5, 5): "Iron Coat", (6, 1): "LEGS", (6, 5): "Iron Legs"}
    worn = [{"id": i, "name": n} for i, n in (("iron-bow", "Iron Bow"), ("iron-coat", "Iron Coat"), ("iron-legs", "Iron Legs"))]
    gems = [{"id": "oak-gem", "name": "Oak Gem", "place": "armor__for_adornments_"}]
    (only,) = drafts({"name": "S", "cells": {k: ("", v) for k, v in rows.items()}}, worn + gems, "invented")
    bow, coat, legs = only["entries"]
    assert bow["adornments"] == [{"name": "Oak Gem", "count": 5, "item": "oak-gem"}], bow
    assert coat["adornments"] == legs["adornments"] == [{"name": "Elm Gem", "quality": "superior", "shared": "armor"}]
    assert only["unmatched"] == [{"slot": "off_hand", "text": "adornment: any gem"}]
    (short,) = drafts({"name": "S", "cells": {k: ("", v) for k, v in {**rows, (3, 4): "5x Ashen OG"}.items()}}, worn + gems, "invented", {"ashen og": "Oak Gem"})
    assert short["entries"][0]["adornments"] == [{"name": "Oak Gem", "count": 5, "note": "ashen", "item": "oak-gem"}], short["entries"][0]
    (short,) = drafts({"name": "S", "cells": {k: ("", v) for k, v in {**rows, (3, 4): "OG (Ashen)"}.items()}}, worn + gems, "invented", {"og": "Oak Gem"})
    assert short["entries"][0]["adornments"][0]["note"] == "ashen"
    (either,) = drafts({"name": "S", "cells": {k: ("", v) for k, v in {**rows, (3, 4): "5x OG/Elm Gem"}.items()}}, worn + gems, "invented", {"og": "Oak Gem"})
    assert either["entries"][0]["adornments"] == [{"name": "Oak Gem", "count": 5, "item": "oak-gem", "or": [{"name": "Elm Gem"}]}], either["entries"][0]
    assert "5x Oak Gem or Elm Gem" in overview([either])
    assert "- **weapon:** Iron Bow · *adornments:* 5x Oak Gem" in overview([only]) and "Superior+ Elm Gem" in overview([only])
    print("ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("catalog", nargs="?")
    ap.add_argument("file", nargs="?", type=pathlib.Path)
    ap.add_argument("--sheet", action="append", help="a sheet with a build grid; may be given more than once")
    ap.add_argument("-o", "--output", type=pathlib.Path, help="directory for the drafts")
    ap.add_argument("--overview", type=pathlib.Path, help="also write the lists as one page to read")
    ap.add_argument("--short-forms", type=pathlib.Path, help="the table of adornment names in other words")
    ap.add_argument("--force", action="store_true", help="write over drafts that have changed")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not (a.file and a.sheet and a.output):
        ap.error("give the catalog, the xlsx, --sheet and -o")
    a.output, a.overview = guard_write.check(a.output, a.overview)
    with open(a.catalog, encoding="utf-8") as f:
        items = json.load(f)["items"]
    sheets = {s["name"]: s for s in xlsx_dump.read(a.file)}
    if missing := [n for n in a.sheet if n not in sheets]:
        sys.exit(f"no sheet {missing} in {a.file}")
    a.output.mkdir(parents=True, exist_ok=True)
    lists = []
    for name in a.sheet:
        sheet = sheets[name]
        slug = re.sub(r"[^a-z0-9]+", "-", f"{a.file.stem}-{name}".lower()).strip("-")
        for number, draft in enumerate(drafts(sheet, items, f"{a.file.name}, sheet {name}", read_short_forms(a.short_forms) if a.short_forms else {}), 1):
            path, = guard_write.check(a.output / f"{slug}-{number}.json")
            text = json.dumps(draft, ensure_ascii=False, indent=2) + "\n"
            if not a.force and path.exists() and path.read_text(encoding="utf-8") != text:
                sys.exit(f"{path} has changed; give --force to write over it")
            path.write_text(text, encoding="utf-8")
            lists.append(draft)
            print(f"{path.name}: {draft.get('class', '?')} | {draft['name']} | entries {len(draft['entries'])}, unmatched {len(draft['unmatched'])}")
            if draft["unmatched"]:
                print("    " + "; ".join(f"{u['slot']}: {u['text']}" for u in draft["unmatched"]))
        for value in outside(sheet):
            print(f"  in no build column of {name}: {xlsx_dump.one_line(value)}")
    if a.overview:
        a.overview.write_text(overview(lists), encoding="utf-8")
        print(f"overview of {len(lists)} lists: {a.overview}")


if __name__ == "__main__":
    main()
