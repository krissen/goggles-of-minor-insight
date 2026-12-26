#!/usr/bin/env python3
"""Build the item catalog that GogglesCore bundles, from YACO's published data.

Source: OrnaCodex (YACO) by 67au, https://github.com/67au/OrnaCodex. The files are served at
https://yaco-api.fqegg.top (manifest.json, codex.<hash>.json, locales/en.<hash>.json) and
https://yaco-extra.fqegg.top (manifest.json, boss_scaling.<hash>.json).

Usage:
    tools/import_yaco.py DIR [-o Sources/GogglesCore/Resources/items.json]

DIR holds the downloaded files: manifest.json, extra.json (the extra manifest), codex.*.json,
en.*.json and boss.json. The output keeps only what assessment needs: the English name, the base
stats that scale with quality, the boss-scaling flag (1 boss, -1 normal, 0 unknown), and a
celestial flag on celestial weapons, which scale by their own rule.
"""

import argparse
import json
import sys
from pathlib import Path

ASSESS_STATS = ("hp", "mana", "attack", "magic", "defense", "resistance", "dexterity", "ward", "crit", "foresight")


def load(directory: Path, pattern: str) -> dict:
    matches = sorted(directory.glob(pattern))
    if len(matches) != 1:
        sys.exit(f"expected exactly one {pattern} in {directory}, found {len(matches)}")
    return json.loads(matches[0].read_text(encoding="utf-8"))


def build(directory: Path) -> dict:
    codex = load(directory, "codex.*.json")
    names = {e["id"]: e["name"] for e in load(directory, "en.*.json")["entries"] if e["category"] == "items"}
    boss = load(directory, "boss.json")
    items = []
    for entry in codex["entries"]:
        if entry["category"] != "items":
            continue
        stats = {k: v for k, v in (entry.get("stats") or {}).items() if k in ASSESS_STATS and v}
        if not stats:
            continue
        item = {"id": entry["id"], "name": names[entry["id"]], "stats": stats, "boss": boss.get(entry["id"], 0)}
        # Same test as YACO's isCelestialWeapon (src/utils/codex.ts).
        if entry.get("item_type") == "weapon" and entry.get("rarity") == "celestial":
            item["celestial"] = True
        items.append(item)
    items.sort(key=lambda item: item["id"])
    return {
        "source": "OrnaCodex (YACO) by 67au, https://github.com/67au/OrnaCodex",
        "codex_updated": load(directory, "manifest.json")["last_updated"],
        "boss_scaling_updated": load(directory, "extra.json")["last_updated"],
        "items": items,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("directory", type=Path)
    parser.add_argument("-o", "--output", type=Path, default=Path("Sources/GogglesCore/Resources/items.json"))
    args = parser.parse_args()
    catalog = build(args.directory)
    assert all(item["name"] and item["stats"] for item in catalog["items"]), "item without name or stats"
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(catalog, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(catalog['items'])} items written to {args.output}")


if __name__ == "__main__":
    main()
