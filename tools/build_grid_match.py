#!/usr/bin/env python3
"""Measure how much of a spreadsheet's build grids a script can read, by matching gear cells against the item catalog. Standard library only.

A build grid is a block with slot labels (WEAPON, HEAD, ...) in one of the first three columns and one column per build. Unlabelled rows under a label hold alternatives for the same slot.

Usage: python3 -I tools/build_grid_match.py CATALOG.json FILE.xlsx... [--unmatched N] [--skip-hidden] [--column SHEET:LETTERS] [--matched N] [--adornments [--short-forms FILE]]
       python3 -I tools/build_grid_match.py --self-test

With --adornments it instead counts how the adornment rows write what they name: the forms, the slot each is for, and with --unmatched the names that are not exactly an adornment of the catalog.

--short-forms writes the names in other words as a table. A short form with several candidates gets one "by context", with the reason, when only one can go on the slot it stands on, or else when the build grids write one of them in full and never another. A name the player wrote in the table is kept.

Prints per sheet with a "class" row: builds (class cells), gear entries (a cell split on commas, slashes, line breaks and "or"), entries whose name is exactly a catalog name, entries that contain a catalog name among other words, and the rest. CATALOG.json is the file tools/import_yaco.py writes. Adornment rows are not counted here, only with --adornments.
"""
import argparse
import itertools
import json
import pathlib
import re
import sys
import tempfile
from collections import Counter, defaultdict

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import xlsx_dump

# The label of a slot row, and the slot's name in the item catalog.
SLOTS = {"weapon": "weapon", "offhand": "off_hand", "off-hand": "off_hand", "head": "head", "headpiece": "head", "armor": "torso",
         "legs": "legs", "legwear": "legs", "accessory": "accessory", "accessory 1": "accessory", "accessory 2": "accessory"}


def norm(s):
    s = re.sub(r"\([^)]*\)", " ", s.lower().replace("’", "'"))
    return " ".join(re.sub(r"[^a-z0-9' ]", " ", s).split())


def entries(value):
    """(as written, normalised) for each item a cell names. "(Arisen) X" names both X and Arisen X."""
    # "Ymir/Vritra Charm" is one name written with a slash, not a lone word or an item: read the slash as a space.
    value = re.sub(r"(^|[,/\n]\s*)([\w']+)/(?=\w[\w']* )", r"\1\2 ", value)
    out = []
    for part in re.split(r"[,/\n]|\bor\b", value):
        part = part.strip()
        if whole := re.fullmatch(r"\(([^()]*)\)", part):
            part = whole[1]
        both = re.fullmatch(r"\(arisen\)\s*(.+)", part, re.IGNORECASE)
        out += [(p, n) for p in ((both[1], "Arisen " + both[1]) if both else (part,)) if (n := norm(p))]
    return out


def rows_of(sheet):
    """The non-empty cells of each row as (column, value), in order."""
    rows = {}
    for (row, col), (_, value) in sorted(sheet["cells"].items()):
        rows.setdefault(row, []).append((col, value.strip()))
    return sorted(rows.items())


def label_of(cells):
    return next((v.lower().rstrip(": ") for c, v in cells if c <= 3), "")


def slot_cells(sheet):
    """(block, column, slot, value) of every cell in a slot row or in the unlabelled rows under it.

    A sheet may stack blocks of builds in the same columns. The block is the number of "class" rows seen so far.
    """
    slot, last, block = None, 0, 0
    for row, cells in rows_of(sheet):
        label = label_of(cells)
        block += label == "class"
        if label:
            slot = SLOTS.get(label)
        elif row > last + 1:
            slot = None
        last = row
        if slot:
            yield from ((block, c, slot, v) for c, v in cells if c > 3)


# The label of an adornment row, and the slot it speaks of. A bare "Adorns" row is about the slot above it.
# "armor" is the armor as a whole: its row names no piece.
ADORNMENT_ROWS = {"adorns": None, "weapon adornments": "weapon", "armor adornments": "armor", "weapon adorns": "weapon", "armor adorns": "armor"}
QUALITIES = ("broken", "poor", "superior", "famed", "legendary", "ornate")


def adornment_cells(sheet):
    """(block, column, slot, value) of every cell in an adornment row or in the unlabelled rows under it."""
    slot, above, last, block = None, None, 0, 0
    for row, cells in rows_of(sheet):
        label = label_of(cells)
        block += label == "class"
        if label:
            above = SLOTS.get(label, above if label in ADORNMENT_ROWS or label == "anguish" else None)
            slot = (ADORNMENT_ROWS[label] or above) if label in ADORNMENT_ROWS else None
        elif row > last + 1:
            slot = None
        last = row
        if slot:
            yield from ((block, c, slot, v) for c, v in cells if c > 3)


# A slot named in a cell, "Offhand: ...". It holds for all that follows it, until another is named.
SLOT_PREFIX = re.compile(r"\b(off-?hand|weapon|head|armor|legs)\s*:", re.IGNORECASE)


def adornments(value):
    """What an adornment cell names, one dict each: name, and when told count, quality, note and the slot it is for.

    "5x X" is a count, "2-3 X" the lower one with the range as a note, "Superior+ X" the lowest quality wanted,
    "X/Y", "X or Y" and "(opt: Y)" a choice, "Offhand: X" another slot's. Anything else stays in the name, as written.
    """
    before, *named = SLOT_PREFIX.split(value)
    out = adornments_of(before)
    for slot, part in zip(named[::2], named[1::2]):
        out += [{**found, "slot": SLOTS[slot.lower()]} for found in adornments_of(part)]
    return out


def adornments_of(value):
    """The adornments of a cell, or of the part of one that is for a single slot.

    What is written as one or the other ("A/B", "A or B", "A (or B)", "A (opt: B)") is one adornment with the
    others under "or". Count and quality are the choice's, whichever of them they are written at.
    """
    # A bracket is read as "or ...", and what it joins with "+" is one choice, not two adornments.
    value = re.sub(r"\(\s*(?:opt\w*\s*:|or\b)\s*((?:[^()]|\([^()]*\))*)\)?", lambda m: f" or {m[1].replace(' + ', chr(0))}, ", value, flags=re.IGNORECASE)
    # "Ashen/Ruby" is one name written with a slash; two names have a space in one of them.
    value = re.sub(r"(^|[,\n+]\s*)((?:\d+x\s+)?[A-Za-z']+)/(?=[A-Za-z']+\s*(?:$|[,\n+]))", r"\1\2 ", value)
    # "ashen/crimson pinions" is Ashen Pinions or Crimson Pinions.
    value = re.sub(r"\b(ashen)/(?=[A-Za-z']+ ([A-Za-z']+))", r"\1 \2/", value, flags=re.IGNORECASE)
    out, either = [], False
    for at, part in enumerate(re.split(r"(,|\n|/|\s\+\s(?!stats\b)|\s(?=\d+x\s)|\bthen\b|\bor\b)", value)):
        if at % 2:  # a separator
            either = either or part in ("/", "or")
            continue
        part = " ".join(part.replace(chr(0), " + ").split()).strip(" .")
        found = {}
        note = None
        if count := re.match(r"(\d+)(\s*-\s*\d+)?\s*(?:x\+?\s*|\s+)", part, re.IGNORECASE):
            found["count"], part = int(count[1]), part[count.end():]
            if count[2]:
                note = f"{count[1]}-{count[2].strip(' -')}"
        if quality := re.match(rf"(?:full\s+)?({'|'.join(QUALITIES)})\+?\s+", part, re.IGNORECASE):
            found["quality"], part = quality[1].lower(), part[quality.end():]
        if not norm(part):
            continue
        found = {"name": part, **found, **({"note": note} if note else {})}
        if either and out:
            for key in ("count", "quality"):
                if key in found:
                    out[-1].setdefault(key, found.pop(key))
            out[-1].setdefault("or", []).append(found)
        else:
            out.append(found)
        either = False
    return out


def flat(found):
    """Every name of a list of adornments, the alternatives too, each with what it shares with its choice."""
    for entry in found:
        shared = {key: entry[key] for key in ("count", "quality", "slot") if key in entry}
        yield {key: value for key, value in entry.items() if key != "or"}
        for other in entry.get("or", []):
            yield {**shared, **other, "alternative": True}


def forms(entry, names):
    """The ways one adornment is written, for the count of each."""
    name = norm(entry["name"])
    found = catalog_name(name, names)
    kind = "catalog name" if found == name else "plural or possessive of a catalog name" if found else \
        "a condition or advice" if re.search(r"\b(any|best|anything|that|if|or|etc|needed|preferred)\b|%", name) else "other words"
    return [kind] + [f"with a {key}" for key in ("count", "quality", "slot") if key in entry] + (["alternative"] if entry.get("alternative") else [])


def catalog_name(name, names):
    """The name of the catalog that this one is, as it stands or but for one word's plural or possessive, or None."""
    if name in names:
        return name
    words = name.split()
    tries = (" ".join(words[:i] + [other] + words[i + 1:])
             for i, word in enumerate(words)
             for other in (word.removesuffix("s"), word.removesuffix("'s"), word.removesuffix("'")) if other != word)
    return next((t for t in tries if t in names), None)


def is_adornment(item):
    return "adornment" in item.get("place", "") or "augment" in item.get("place", "")


def words(name):
    return {w.removesuffix("'s").removesuffix("'").removesuffix("s") for w in norm(name).split() if w not in ("of", "the")}


def candidates(short, names):
    """The catalog names a sheet's short form may stand for: those with all its words, or else those it is the initials of.

    When there are none, "Ashen" or a quality before the name is taken apart from it and the rest is tried.
    """
    bare = re.sub(rf"^(ashen|{'|'.join(QUALITIES)}) ", "", short)
    for form in dict.fromkeys((short, bare)):
        wanted = words(form)
        found = [n for n in names if wanted and wanted <= words(n)]
        if not found and " " not in form:
            found = [n for n in names if " " in n and "".join(w[0] for w in n.split()) in (form, form.removesuffix("s").removesuffix("'"))]
        if found:
            return sorted(found)
    return []


# The catalog's places for what goes on a slot. A slot not listed rules nothing out.
FITS = {"weapon": ("weapon__for_adornments_", "augment__for_celestial_weapons_"), **dict.fromkeys(("armor", "head", "torso", "legs"), ("armor__for_adornments_",))}
# The candidates chosen so far are written 9 and 17 times and their rivals never, so any limit up to 9 chooses the same.
WRITTEN = 3


def by_context(found, slots, places, full):
    """The one candidate that the sheets' own context points to, and why, or (None, "")."""
    fits = [n for n in found if all(places[n] in FITS.get(s, (places[n],)) for s in slots)]
    if len(fits) == 1:
        return fits[0], f"the only one that can go on {', '.join(sorted(slots))}"
    written = [n for n in fits if full[n]]
    if len(written) == 1 and full[written[0]] >= WRITTEN:
        return written[0], f"written in full {full[written[0]]} times in the builds, the others never"
    return None, ""


def read_short_forms(path):
    """short form: chosen name, for the lines of the table that have one."""
    if not path.exists():
        return {}
    rows = (line.split("\t") for line in path.read_text(encoding="utf-8").splitlines() if not line.startswith("#"))
    return {row[0]: row[1].strip() for row in rows if len(row) > 1 and row[1].strip()}


def propose_short_forms(path, counts, names, slots, places, full):
    """Writes the table of short forms, ambiguous first, and returns the entries of each status.

    A name already in the table is kept: it is the player's own choice, and so is an emptied one in a row chosen by context.
    """
    kept, rows, totals = read_short_forms(path), [], Counter()
    if path.exists():
        kept.update((r[0], "") for line in path.read_text(encoding="utf-8").splitlines() if not line.startswith("#")
                    if len(r := line.split("\t")) > 3 and not r[1].strip() and r[3] in ("by context", "chosen"))
    for short, n in counts.items():
        found = candidates(short, names)
        best, why = (found[0], "") if len(found) == 1 else by_context(found, slots[short], places, full)
        proposed = names[best] if best else ""
        choice = kept.get(short, proposed)
        status = "chosen" if choice != proposed else "by context" if why else "mapped" if proposed else "ambiguous" if found else "missing"
        totals[status] += n
        order = ("ambiguous", "missing", "by context", "chosen", "mapped").index(status)
        row = (short, choice, str(n), status, "; ".join(names[f] for f in found), *([why] if status == "by context" else []))
        rows.append((order, -n, short, "\t".join(row)))
    head = ("# Write the name meant in the second column; an empty one leaves the short form as the sheet has it.\n"
            "# \"by context\" was chosen for you, for the reason in the last column: write another name, or none, to overrule it.\n"
            "# short form\tname\tentries\tstatus\tcandidates\treason\n")
    path.write_text(head + "".join(row[-1] + "\n" for row in sorted(rows)), encoding="utf-8")
    return totals


def adornment_report(files, items, skip_hidden, unmatched, short_forms=None):
    """Prints how often each form of writing an adornment occurs in the build grids."""
    names = {norm(i["name"]): i["name"] for i in items if is_adornment(i)}
    places = {norm(i["name"]): i["place"] for i in items if is_adornment(i)}
    by_words = {frozenset(words(n)): n for n in names}
    slots, full = defaultdict(set), Counter()
    cells, total, written, rest, short = 0, 0, Counter(), Counter(), Counter()
    for path in files:
        for sheet in xlsx_dump.read(path):
            if skip_hidden and sheet["hidden"] or not grid(sheet)[0]:
                continue
            for _, _, slot, value in adornment_cells(sheet):
                found = list(flat(adornments(value)))
                cells += bool(found)
                written["cells with several"] += len(found) > 1
                for entry in found:
                    total += 1
                    kind = forms(entry, names)
                    written.update(kind + [f"for {entry.get('slot', slot)}"])
                    if name := by_words.get(frozenset(words(entry["name"]))):
                        full[name] += 1
                    if kind[0] != "catalog name":
                        rest[norm(entry["name"])] += 1
                    if kind[0] == "other words":
                        short[norm(entry["name"])] += 1
                        slots[norm(entry["name"])].add(entry.get("slot", slot))
    print(f"adornment cells {cells}, entries {total}, {len(names)} adornments in the catalog")
    for form, n in sorted(written.items(), key=lambda pair: (-pair[1], pair[0])):
        print(f"{n:5} {form}")
    for name, n in rest.most_common(unmatched):
        print(f"      not exact: {n:3} {name}")
    if short_forms:
        totals = propose_short_forms(short_forms, short, names, slots, places, full)
        print(f"{sum(short.values())} entries in other words, {len(short)} short forms: " + ", ".join(f"{totals[s]} {s}" for s in ("mapped", "by context", "chosen", "ambiguous", "missing")))


def grid(sheet):
    """(number of builds, gear entries) of one sheet."""
    builds = sum(c > 3 for _, cells in rows_of(sheet) if label_of(cells) == "class" for c, _ in cells)
    return builds, [n for *_, v in slot_cells(sheet) for _, n in entries(v)]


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
    assert adornments("5x Steady Hands of Selene\n(or Arms)") == [{"name": "Steady Hands of Selene", "count": 5, "or": [{"name": "Arms"}]}]
    assert adornments("1x Ruby + 2-3 Oak Gem (opt: Elm Gem)") == [{"name": "Ruby", "count": 1}, {"name": "Oak Gem", "count": 2, "note": "2-3", "or": [{"name": "Elm Gem"}]}]
    assert adornments("Full Superior+ Gems, Offhand: Oak Soul") == [{"name": "Gems", "quality": "superior"}, {"name": "Oak Soul", "slot": "off_hand"}]
    # The slot a cell names holds however what follows is written.
    forms_of = {"Oak Soul": ["Oak Soul"], "5x Oak Soul": ["Oak Soul"], "Oak Soul (or Elm Gem)": ["Oak Soul", "Elm Gem"],
                "Superior+ Oak Soul": ["Oak Soul"], "Oak Soul, 2x Elm Gem\nAsh Gem": ["Oak Soul", "Elm Gem", "Ash Gem"]}
    for prefix, slot in (("", None), ("Offhand: ", "off_hand"), ("Head: ", "head")):
        for form, names in forms_of.items():
            found = list(flat(adornments(prefix + form)))
            assert [(a["name"], a.get("slot")) for a in found] == [(n, slot) for n in names], (prefix + form, found)
            later = list(flat(adornments(prefix + form + ", Legs: 3x Fir Gem (or Yew Gem)")))
            assert [(a["name"], a.get("slot")) for a in later] == [(n, slot) for n in names] + [("Fir Gem", "legs"), ("Yew Gem", "legs")], later
    assert [a["name"] for a in flat(adornments("3x Ashen/Ruby, Souls of Oak/Elm Eyes"))] == ["Ashen Ruby", "Souls of Oak", "Elm Eyes"]
    assert [a["name"] for a in adornments("Oak Gem 6x Elm Gem + Ash Gem, any gem + stats")] == ["Oak Gem", "Elm Gem", "Ash Gem", "any gem + stats"]
    # Every way to write a choice, with everything a choice can carry: one adornment, the other under "or".
    for one in ("{a}/{b}", "{a} / {b}", "{a} or {b}", "{a}, or {b}", "{a}\nor {b}", "{a} (or {b})", "{a}\n(opt: {b})"):
        for count, quality, note, slot in itertools.product(("", "3x "), ("", "Superior+ "), ("", " (Ashen)"), ("", "Offhand: ")):
            written = slot + one.format(a=count + quality + "Oak Gem", b="Elm Gem" + note)
            shared = {**({"count": 3} if count else {}), **({"quality": "superior"} if quality else {})}
            assert adornments(written) == [{"name": "Oak Gem", **shared, "or": [{"name": "Elm Gem" + note}], **({"slot": "off_hand"} if slot else {})}], (written, adornments(written))
    assert adornments("Oak Gem / 2x Elm Gem") == [{"name": "Oak Gem", "count": 2, "or": [{"name": "Elm Gem"}]}]
    assert adornments("7x Oak Gem + 1x Ash Gem (or Fir + Yew)")[1] == {"name": "Ash Gem", "count": 1, "or": [{"name": "Fir + Yew"}]}
    assert adornments("ashen/crimson pinions") == [{"name": "ashen pinions", "or": [{"name": "crimson pinions"}]}]
    assert forms({"name": "Oak Eyes", "count": 2}, {"oak eye"}) == ["plural or possessive of a catalog name", "with a count"]
    assert forms({"name": "any ward gem"}, set()) == ["a condition or advice"]
    rows = {(1, 1): "CLASS", (1, 5): "Mage", (2, 1): "WEAPON", (2, 5): "Iron Bow", (3, 1): "Adorns", (3, 5): "Ruby", (4, 5): "Opal",
            (5, 1): "Armor adorns", (5, 5): "Onyx", (6, 1): "PET", (6, 5): "Cat"}
    assert [(s, v) for _, _, s, v in adornment_cells({"cells": {k: ("", v) for k, v in rows.items()}})] == [("weapon", "Ruby"), ("weapon", "Opal"), ("armor", "Onyx")]
    assert [n for _, n in entries("(Arisen) Iron Bow / (Oak Bow)")] == ["iron bow", "arisen iron bow", "oak bow"]
    assert [n for _, n in entries("Ymir/Vritra Charm")] == ["ymir vritra charm"]
    assert [n for _, n in entries("Fire Essence/Vritra Charm, Oak Bow/Elm Bow")] == ["fire essence", "vritra charm", "oak bow", "elm bow"]
    names = {norm(n): n for n in ("Steady Hands of Selene", "Jewel of Creation", "Lyncus' Bristle", "Beard Bristle", "Arms of Selene")}
    assert candidates("hand of selene", names) == ["steady hands of selene"]
    assert candidates("jocs", names) == candidates("ashen joc", names) == ["jewel of creation"]
    assert candidates("bristles", names) == ["beard bristle", "lyncus' bristle"] and candidates("opal", names) == []
    with tempfile.TemporaryDirectory() as folder:
        table = pathlib.Path(folder) / "short.tsv"
        counts = Counter({"jocs": 3, "bristles": 2, "opal": 1})
        slots, places, full = defaultdict(set, bristles={"head"}), dict.fromkeys(names, FITS["head"][0]), Counter()
        propose = lambda: propose_short_forms(table, counts, names, slots, places, full)
        assert propose() == {"mapped": 3, "ambiguous": 2, "missing": 1}
        table.write_text(table.read_text().replace("bristles\t\t", "bristles\tBeard Bristle\t"))
        full["lyncus' bristle"] = WRITTEN
        assert propose() == {"mapped": 3, "chosen": 2, "missing": 1}
        assert read_short_forms(table) == {"jocs": "Jewel of Creation", "bristles": "Beard Bristle"}
        table.unlink()
        assert propose() == {"mapped": 3, "by context": 2, "missing": 1} and "\tLyncus' Bristle\t2\tby context\t" in table.read_text()
        assert propose()["by context"] == 2
        table.write_text(table.read_text().replace("bristles\tLyncus' Bristle", "bristles\t"))
        assert propose()["chosen"] == 2 and "bristles" not in read_short_forms(table)
    both = ["beard bristle", "lyncus' bristle"]
    assert by_context(both, {"head"}, places, Counter(dict.fromkeys(both, WRITTEN))) == (None, "")
    assert by_context(both, {"head"}, places, Counter({both[0]: WRITTEN - 1})) == (None, "")
    assert by_context(both, {"head"}, {**places, both[0]: FITS["weapon"][1]}, Counter())[0] == both[1]
    # A weapon takes its own adornments as well as a celestial's augments.
    for place in FITS["weapon"]:
        assert by_context(both, {"weapon"}, {**places, both[0]: place}, Counter())[0] == both[0], place
    print("ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("catalog", nargs="?")
    ap.add_argument("files", nargs="*")
    ap.add_argument("--unmatched", type=int, default=0, help="also list the N most frequent entries that are not exact")
    ap.add_argument("--matched", type=int, default=0, help="also list the N most frequent entries that are exactly a catalog name")
    ap.add_argument("--skip-hidden", action="store_true")
    ap.add_argument("--column", metavar="SHEET:LETTERS", help="match one column of one sheet (a table of items) instead of build grids")
    ap.add_argument("--adornments", action="store_true", help="count the ways the adornment rows of the build grids are written")
    ap.add_argument("--short-forms", type=pathlib.Path, help="with --adornments: write the table of names in other words, for wishlist_draft.py to read")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.files:
        ap.error("give the catalog and at least one xlsx")
    with open(a.catalog, encoding="utf-8") as f:
        items = json.load(f)["items"]
    if a.adornments:
        return adornment_report(a.files, items, a.skip_hidden, a.unmatched, a.short_forms)
    names = {norm(i["name"]) for i in items}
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
