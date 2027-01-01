#!/usr/bin/env python3
"""Build the item catalog and the names of raids and events that GogglesCore bundles, from YACO's published data.

Source: OrnaCodex (YACO) by 67au, https://github.com/67au/OrnaCodex. The files are served at
https://yaco-api.fqegg.top (manifest.json, codex.<hash>.json, locales/en.<hash>.json) and
https://yaco-extra.fqegg.top (manifest.json, boss_scaling.<hash>.json).

Usage:
    tools/import_yaco.py DIR [-o Sources/GogglesCore/Resources/items.json]
    tools/import_yaco.py DIR --report [--dropped FILE]

DIR holds the downloaded files: manifest.json, extra.json (the extra manifest), codex.*.json,
en.*.json and boss.json. The output keeps only what assessment needs: the English name, the base
stats that scale with quality, the boss-scaling flag (1 boss, -1 normal, 0 unknown), a
celestial flag on celestial weapons, which scale by their own rule, and the place the item goes
when the source gives one ("weapon__for_adornments_" for a weapon's adornment, which the source tells apart by its item type). The names of the raids and the events are kept beside the items. An item without any such stat is kept only when it is equipment, with
empty stats: it cannot be assessed from stats, but it can be recognized by name.
"""

import argparse
import json
import sys
from collections import Counter
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import guard_write

ASSESS_STATS = ("hp", "mana", "attack", "magic", "defense", "resistance", "dexterity", "ward", "crit", "foresight")
EQUIPMENT_PLACES = ("weapon", "off_hand", "head", "torso", "legs", "accessory")
# A weapon's adornments go in "weapon" like the weapons. Named like the armour's here, so that the app can tell them apart.
WEAPON_ADORNMENT = "weapon__for_adornments_"


def load(directory: Path, pattern: str) -> dict:
    matches = sorted(directory.glob(pattern))
    if len(matches) != 1:
        sys.exit(f"expected exactly one {pattern} in {directory}, found {len(matches)}")
    return json.loads(matches[0].read_text(encoding="utf-8"))


def drop_reason(entry: dict) -> str:
    """Why an entry without any non-zero assessable stat is left out."""
    stats = entry.get("stats") or {}
    if not stats:
        return "no stats"
    return "assessable stats all zero" if any(k in ASSESS_STATS for k in stats) else "only stats that are not assessed"


def report(directory: Path, kept: list, dropped: list) -> None:
    """Counts of what the source holds, what is left out and why, and what is kept per place."""
    entries = load(directory, "codex.*.json")["entries"]
    source = [e for e in entries if e["category"] == "items"]
    assert len(source) == len(kept) + len(dropped), "an item is neither kept nor dropped"
    print(f"{len(entries)} entries, {len(source)} items, {len(kept)} kept, {len(dropped)} dropped")
    for reason, count in Counter(d["reason"] for d in dropped).most_common():
        print(f"  dropped, {reason}: {count}")
    without = [item for item in kept if not item["stats"]]
    print(f"{len(without)} of the kept have no assessable stats")
    for label, group in (("kept", kept), ("kept without stats", without)):
        print(f"by place, {label}: " + ", ".join(f"{k} {v}" for k, v in Counter(i.get("place", "missing") for i in group).most_common()))
    kept_ids = {item["id"] for item in kept}
    for label, group in (("kept", True), ("dropped", False)):
        values = Counter(e.get("item_type") or "missing" for e in source if (e["id"] in kept_ids) == group)
        print(f"item_type, {label}: " + ", ".join(f"{k} {v}" for k, v in values.most_common()))


def build(directory: Path, dropped: list | None = None) -> dict:
    codex = load(directory, "codex.*.json")
    names = {e["id"]: e["name"] for e in load(directory, "en.*.json")["entries"] if e["category"] == "items"}
    boss = load(directory, "boss.json")
    items = []
    for entry in codex["entries"]:
        if entry["category"] != "items":
            continue
        stats = {k: v for k, v in (entry.get("stats") or {}).items() if k in ASSESS_STATS and v}
        place = entry.get("place")
        if not stats and place not in EQUIPMENT_PLACES:
            if dropped is not None:
                dropped.append({"id": entry["id"], "name": names[entry["id"]], "reason": drop_reason(entry), "place": place})
            continue
        item = {"id": entry["id"], "name": names[entry["id"]], "stats": stats, "boss": boss.get(entry["id"], 0)}
        if place:
            item["place"] = WEAPON_ADORNMENT if entry.get("item_type") == "adornment" and place == "weapon" else place
        # Same test as YACO's isCelestialWeapon (src/utils/codex.ts).
        if entry.get("item_type") == "weapon" and entry.get("rarity") == "celestial":
            item["celestial"] = True
        items.append(item)
    items.sort(key=lambda item: item["id"])
    raid_names = {e["id"]: e["name"] for e in load(directory, "en.*.json")["entries"] if e["category"] == "raids"}
    raids = sorted({raid_names[e["id"]] for e in codex["entries"] if e["category"] == "raids"})
    # A filter in the source, where "None" stands for an item of no event.
    events = sorted(name for key, name in load(directory, "en.*.json")["msg"]["events"].items() if key != "none")
    return {
        "source": "OrnaCodex (YACO) by 67au, https://github.com/67au/OrnaCodex",
        "codex_updated": load(directory, "manifest.json")["last_updated"],
        "boss_scaling_updated": load(directory, "extra.json")["last_updated"],
        "items": items,
        "raids": raids,
        "events": events,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("directory", type=Path)
    parser.add_argument("-o", "--output", type=Path, default=Path("Sources/GogglesCore/Resources/items.json"))
    parser.add_argument("--report", action="store_true", help="print what is left out and why, and write no catalog")
    parser.add_argument("--dropped", type=Path, help="write the left-out items, with the reason for each, to this file, and write no catalog")
    args = parser.parse_args()
    output = None if args.report or args.dropped else args.output
    args.dropped, output = guard_write.check(args.dropped, output)
    args.output = output or args.output
    dropped = []
    catalog = build(args.directory, dropped)
    if args.report or args.dropped:
        report(args.directory, catalog["items"], dropped)
        if args.dropped:
            args.dropped.write_text(json.dumps({"items": dropped}, ensure_ascii=False) + "\n", encoding="utf-8")
        return
    assert all(i["name"] and (i["stats"] or i.get("place") in EQUIPMENT_PLACES + (WEAPON_ADORNMENT,)) for i in catalog["items"]), "item without name, or neither stats nor equipment"
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(catalog, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(catalog['items'])} items and {len(catalog['raids'])} raid names and {len(catalog['events'])} event names written to {args.output}")


if __name__ == "__main__":
    main()
