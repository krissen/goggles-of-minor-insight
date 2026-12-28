#!/usr/bin/env python3
"""Can the top of a screen tell what page it is? tools/classify_screens.py SCREEN.TXT ...

Reads the app's saved screen texts. Each screen's kind is told from all of its text; then, for the first 9 and 14
lines (what a top fifth and a top third of a frame held in the middle of tools/measure_top.swift's runs), it says how
many screens of the kind still show a word that tells it, and how many screens of other kinds show that word there.
The lines have no places, so a number of lines stands in for a share of the height.
"""
import re, sys, collections

PARTS = (("fifth, 9 lines", 9), ("third, 14 lines", 14), ("whole", None))
WORDS = {"war": lambda l: "KINGDOM WAR" in l or "VS" in l,
         "item": lambda l: "Inventory" in l,
         "record": lambda l: "Player Record" in l or "Leaderboards" in l}


def kind(outcome, lines):
    if any("ORNA GOGGLES" in x for x in lines): return "app's own page"
    if outcome == "stop on the war page" or "KINGDOM WAR" in lines or lines.count("VS") > 1: return "war"
    if "Player Record" in lines or any(x in ("RANKINGS", "STATISTICS") for x in lines): return "record"
    if any(x.startswith(("STATS", "ADORNMENTS", "Slots ")) for x in lines): return "item"
    return "other"


screens = {}
for name in sys.argv[1:]:
    for text in open(name, encoding="utf-8", errors="replace"):
        match = re.match(r".*? ms \[(.*?)\]: (.*)", text.rstrip("\n"))
        if match:
            screens[text] = (match[1], [x.lstrip("~") for x in match[2].split(" | ")])
if not screens:
    sys.exit(__doc__)
counts = collections.Counter(kind(*s) for s in screens.values())
print(f"{len(screens)} screens: " + ", ".join(f"{n} {k}" for k, n in counts.most_common()))
for name, limit in PARTS:
    print(f"== {name}")
    for of, has in WORDS.items():
        right = sum(has(lines[:limit]) for o, lines in screens.values() if kind(o, lines) == of)
        wrong = collections.Counter(kind(o, lines) for o, lines in screens.values() if kind(o, lines) != of and has(lines[:limit]))
        print(f"{of:7} told {right:4} of {counts[of]:4} ({100 * right / max(counts[of], 1):3.0f}%), also shown by {sum(wrong.values())} others {dict(wrong)}")
