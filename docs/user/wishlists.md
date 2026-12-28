# Wishlists

A wishlist holds the items wanted for a build, slot by slot. When the app assesses an item that is on one of your lists, the title of the notification begins with an emoji and the text names the list, with the rank of the item if it has one. The emoji is a party face unless you choose another. Leave it empty for none.

Tap Your lists under Wishlists on the Assess tab to import a list from a file, to see its entries, to share it or to remove it. Lists cannot be written or changed in the app, and the app comes with none. A list that you have already imported is not added again. A changed list is added beside the old one, which you can then remove.

One file holds one list, written as JSON:

```json
{
  "format": 1,
  "name": "Ember build",
  "class": "Mage",
  "purpose": "Raids",
  "inspiredBy": "A friend",
  "entries": [
    {"slot": "weapon", "item": "ash-wand", "name": "Ash Wand", "rank": 1, "note": "Any element"}
  ]
}
```

`format` is 1. `name` and `entries` are required, while `class`, `purpose` and `inspiredBy` are optional. `inspiredBy` is free text or a link. Each entry has a `slot` (`weapon`, `off_hand`, `head`, `torso`, `legs` or `accessory`), an `item`, which is the id in the item catalog, and a `name` for the reader. `note`, `rank` and `adornments` are optional, and rank 1 is the first choice in the slot. The app ignores other keys. An entry whose id is not in the catalog is kept, shown by its name and marked as unknown.

`adornments` says what the item should be adorned with. The app keeps it in the list and does not show or compare it.

```json
"adornments": [
  {"name": "Steady Hands of Selene", "item": "steady-hands-of-selene", "count": 5, "quality": "ornate"},
  {"name": "any 2% ward adorns", "note": "alternative"}
]
```

Each adornment has a `name`. The rest is optional: `item` (the id in the catalog, absent when the list says it in other words), `count`, `quality` (the lowest wanted: `broken`, `poor`, `superior`, `famed`, `legendary` or `ornate`), `note`, and `shared`, which is `armor` when the adornment is meant for the armour as a whole. It then stands on every armour piece and counts once.
