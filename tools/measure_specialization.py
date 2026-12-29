#!/usr/bin/env python3
"""Measures what the drafted lists of one specialization ask for against the others: the evidence for a row in
specializations.json. For each group it prints the sheet cells of the lists' build columns that speak of quality or
defence, and where their items stand on a stat among the catalog's items of the same slot (0 is the least).

Usage: python3 -I -B tools/measure_specialization.py SPECIALIZATION STAT DRAFTS_DIR FILE.xlsx [LIST ...]

DRAFTS_DIR is what wishlist_draft.py wrote from FILE.xlsx. Lists named after it are measured as a group of their own.
Run it from the repository root.
"""
import collections
import glob
import json
import pathlib
import re
import statistics
import sys

sys.dont_write_bytecode = True
sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
import usage

usage.check(__doc__)
import xlsx_dump
from build_grid_match import adornment_cells, slot_cells
from wishlist_draft import builds

if len(sys.argv) < 5:
    sys.exit(__doc__)
SPEC, STAT, DRAFTS, FILE, *NAMED = sys.argv[1:]
items = {i['id']: i for i in json.loads(pathlib.Path('Sources/GogglesCore/Resources/items.json').read_text())['items']}
by_place = collections.defaultdict(list)
for i in items.values():
    by_place[i.get('place')].append(i['stats'].get(STAT, 0))
drafts = {p.rsplit('/', 1)[1][:-5]: json.loads(pathlib.Path(p).read_text()) for p in glob.glob(DRAFTS + '/*.json')}
states = {n for n, d in drafts.items() if SPEC.lower() in (d['name'] + d['purpose']).lower()}
groups = {'state it': states, 'others': set(drafts) - states}
if NAMED:
    groups.update({'named': set(NAMED), 'all but the named': set(drafts) - set(NAMED)})

def rank(item):
    """Share of the slot's catalogue items with less defence, ties counted half."""
    values, mine = by_place[item.get('place')], item['stats'].get(STAT, 0)
    return (sum(v < mine for v in values) + sum(v == mine for v in values) / 2) / len(values)

WORDS = re.compile(r'broken|\bpoor\b|low[- ]?quality|quality|low def|less def|no def|minimal def', re.IGNORECASE)
sheets = {s['name']: s for s in xlsx_dump.read(pathlib.Path(FILE))}
stem = pathlib.Path(FILE).stem
drafts = {n: d for n, d in drafts.items() if n.startswith(stem + '-')}
said, seen = collections.defaultdict(list), collections.Counter()
for name in sorted({d['inspiredBy'].split(', sheet ')[1] for d in drafts.values()}):
    sheet = sheets[name]
    for number, (block, column, *_) in enumerate(builds(sheet), 1):
        key = re.sub(r'[^a-z0-9]+', '-', f'{stem}-{name}'.lower()).strip('-') + f'-{number}'
        others = {b[1] for b in builds(sheet) if b[0] == block}
        cells = [v for b, c, _, v in slot_cells(sheet) if (b, c) == (block, column)]
        cells += [v for b, c, _, v in adornment_cells(sheet) if b == block and (c == column or c == column - 1 and c not in others)]
        seen[key] = len(cells)
        said[key] = [v for v in cells if WORDS.search(v)]
for label, names in groups.items():
    entries = [e for n in names if n in drafts for e in drafts[n]['entries']]
    print(f"== {label}: {len(names)} lists, {sum(seen[n] for n in names)} gear and adornment cells, {sum(len(said[n]) for n in names)} of them speak of quality or defence")
    for n in sorted(names & set(drafts)):
        for v in said[n]:
            print('     ', n, repr(v))
    ranks = [rank(items[e['item']]) for e in entries if e['item'] in items]
    low = sum(r <= 0.25 for r in ranks); high = sum(r >= 0.75 for r in ranks)
    none = sum(items[e['item']]['stats'].get(STAT, 0) <= 0 for e in entries if e['item'] in items)
    print(f"   {len(ranks)} items: mean {STAT} rank in slot {statistics.mean(ranks):.2f}, median {statistics.median(ranks):.2f}; in the lowest quarter {low} ({100*low/len(ranks):.0f} %), highest quarter {high} ({100*high/len(ranks):.0f} %); {STAT} 0 or less {none} ({100*none/len(ranks):.0f} %)")
    for slot in ('weapon', 'off_hand', 'head', 'torso', 'legs', 'accessory'):
        r = [rank(items[e['item']]) for e in entries if e['item'] in items and e['slot'] == slot]
        d = [items[e['item']]['stats'].get(STAT, 0) for e in entries if e['item'] in items and e['slot'] == slot]
        if r:
            print(f"      {slot}: {len(r)} items, mean rank {statistics.mean(r):.2f}, median {STAT} {statistics.median(d)}")
