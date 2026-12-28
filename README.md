# Orna Goggles

[![License][license-shield]](LICENSE)
[![BuyMeCoffee][buymecoffeebadge]][buymecoffee]

An iPhone app that reads the quality of an item in Orna while you look at it, and helps you rename the item so that the quality is in its name.

Open an item in your inventory and a notification shows its quality, for example "188% Dokkalfar Sword". Open the rename dialog, switch to the Orna Goggles keyboard and one tap inserts that name.

The app also keeps your player record. When you look at Player Record in the game, it saves your ranks and statistics for the day and shows how they change over time.

Orna Goggles is a fan project and is not affiliated with Northern Forge Studios. See the [disclaimer](#disclaimer).

## Status

Early and experimental. It runs on the developer's phone and is not on the App Store.

Assessment has been checked against eleven item screens from the game, at level 1 and level 10 and with and without anguish. Levels 2 to 9 have not been checked against the game. The game's Appraiser's Loupe has confirmed six assessments. Five of those six items were forged and adorned. The loupe disagreed about a ring whose stats fit 112.5 %. The app now leaves that ring without a quality until its rating is on the screen. Three celestial weapons from a screen recording come out at 100 %. The app first had to take the Titan pieces off two of them.

The player record has been checked against two screen recordings of the same record, one scrolled calmly and one that visits other screens and scrolls fast. All 54 values were read correctly from both. Reading from screenshots, the banner and import of an older rank log have been tried on a phone. Export followed by import on another phone has not.

## Using it

The app opens on Start, where the capture button and Scan screenshots are. What is read has a tab of its own: Inventory, Record and Kingdom. Each can be turned on or off under Sections, behind the gear. A section that is off has no tab, reads nothing and sends no notices, and what was read before stays on the phone. Kingdom is off until you turn it on, unless the app already holds wars.

1. Open Orna Goggles and allow notifications.
2. Tap Start capture and choose to share the screen. Then switch to Orna.
3. Open an item in your inventory. A notification shows its quality.
4. Open the rename dialog and switch to the Orna Goggles keyboard with the globe key. Tap Clear to empty the field, and then the name at the top of the keyboard to insert it.
5. Stop the capture in the app when you are done.

An adorned item needs one more step. The app shows a question mark where the quality would be, and the notification asks you to scroll. Scroll slowly down the item's screen until you see "Slots" under DETAILS. The app reads the stats of the adornments as they pass and the number of filled slots, takes what the adornments add off the item's stats, and assesses what is left. The question mark stays if a row was missed or if more than one quality would fit.

An item that the loupe has already been used on shows its rating, and the app then takes the quality from that. Some accessories show no stats and can only be assessed that way. A forged item whose level line is not on the screen also stays at a question mark, because its stats fit more than one level.

### From screenshots

You do not have to share the screen. Tap Scan screenshots and choose screenshots from your photo library. The app reads them the same way as a capture. For an adorned item, choose the screenshots in order from the top of the item's screen down to "Slots".

## The player record

Start a capture. In the game, tap Achievements in the menu and then the Player Record tab. Scroll slowly to the bottom. A notification tells you when your ranks are saved and asks you to keep scrolling. A second one tells you how many values were read when you reach the end.

The app saves every line that has a label and a value: the player's details, the three ranks, events, guilds, anguish and statistics. Each day has one measurement. Reading the record again the same day adds to it or replaces what has changed.

The Record tab in the app shows your banner, your ranks with the change since the last measurement, and a chart of any rank or statistic over time. The banner is saved again each time the top of Player Record is on the screen, so it follows when you change your look.

A screenshot of Player Record is read the same way, and its values are saved under the day the screenshot was taken. When a screenshot carries no date of its own, the app asks for the day, and saves nothing from it if you cancel.

### Regional rank

A regional rank is your place among the players of one region. A community guide from 2020 says that a region is a square of ten degrees of latitude and longitude, and that your origin town decides which square you are in. The game has not confirmed this.

The app can save where the phone is with each measurement. The switch is off until you turn it on. The chart then draws the regional rank as one line for each square, so that a move to another region does not look like a jump in rank. The app assumes that the squares start at whole tens of degrees. If you read your record far from your origin town, the square may be the wrong one.

### Moving your data

Export and import are behind the gear at the top right. Export all data makes one file with your record and its banner, the wars, the wishlists, the name template, which sections are on, the keyboard settings and the calibration. Import data reads such a file. It also reads a list of ranks with one line for each day, written as `Date;Global;Regional;Competitive`, for example `2025-03-01;7000;300;1200`. The file wins: its settings replace the app's, and where the app and the file have the same day, the file's values are taken. Wishlists in the file are added to those in the app. When that would remove or replace a calibration or values of a day, or turn a section on or off, the app says what and asks first. A list of ranks changes only the ranks of a day, and keeps its other values.

Deleting the app deletes its data, so export first if you want to keep it.

## Wishlists

A wishlist holds the items wanted for a build, slot by slot. When the app assesses an item that is on one of your lists, the title of the notification begins with an emoji and the text names the list, with the rank of the item if it has one. The emoji is a party face unless you choose another. Leave it empty for none.

Tap Your lists under Wishlists on the Inventory tab to import a list from a file, to see its entries, to share it or to remove it. A list shows for each item on it when it was last scanned and at what quality, with the best quality so far. Lists cannot be written or changed in the app, and the app comes with none. A list that you have already imported is not added again. A changed list is added beside the old one, which you can then remove.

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

`adornments` says what the item should be adorned with. Once the slots of such an item have been read, the notification and the Inventory tab say how many of each wanted adornment are on it, and what is missing.

```json
"adornments": [
  {"name": "Steady Hands of Selene", "item": "steady-hands-of-selene", "count": 5, "quality": "ornate"},
  {"name": "Crimson Pinion", "count": 8, "or": [{"name": "Lyncus' Bristle"}]}
]
```

Each adornment has a `name`. The rest is optional: `item` (the id in the catalog, absent when the list says it in other words), `count`, `quality` (the lowest wanted: `broken`, `poor`, `superior`, `famed`, `legendary` or `ornate`), `note`, and `shared`, which is `armor` when the adornment is meant for the armour as a whole. It then stands on every armour piece and counts once. `or` lists other adornments that do instead, in the same number and quality: any of them, or some of each, makes up the number.

A list can also say what "better" means for its build, with `statPriority` on the list or on a single entry, where the entry wins. It is a list of stats, the most wanted first: `attack`, `magic`, `defense`, `resistance`, `dexterity`, `ward`, `crit`, `hp`, `mana` or `foresight`. A stat the build wants as low as possible is written with `:low`, as in `defense:low` for a Blade of Finesse build, whose attack grows with little defence. When the first stat is wanted low, the notification and the Inventory tab say so.

```json
{"format": 1, "name": "Example", "statPriority": ["defense:low", "attack"], "entries": [
  {"slot": "weapon", "item": "some-blade", "name": "Some Blade"}]}
```

## Kingdom wars

Start a capture and open your kingdom's War page in the game. Open both Attack and Defense and scroll each list to its end. The app reads each pair, who attacked whom and who won, and saves the war under the Kingdom tab, which has to be turned on first. Screenshots of the page are read the same way. During a capture a notice says when the reading has begun, when the end of a list has been seen, and when both lists are read, with the number of pairs. The two lists of a war have the same number of pairs, so if the numbers differ the notice says which list to scroll again.

During a capture you can scroll a little and pause. Each pause is taken as one picture, and you are told when to scroll on. The reading may finish after you have, and if it fell behind, a notice says when it has caught up. Behind the gear you choose how you are told (a notice with or without sound, a vibration, or nothing), how still the page has to be, or turn this off.

The Kingdom tab shows the pairs of each list with their results, and how the war stands. The standing counts the attacks each kingdom has won, as the counters in the game do, and the line for each list shows the defences won too. Until the war is decided, the standing is that of the battles read so far. Share as a picture makes one picture of the whole war. Share as a table gives the pairs as comma-separated text, with one row for each pair and both scores on every row.

A pair that lies under one of the app's own notices is left unread, also with the stops turned off and on screenshots you choose, and the notice about the list asks for it again. Read from half a pair, a class could be taken for a name.

Player names are hard to read from the screen. The app counts how each name is read, and shows the reading it has seen most often, the same one in Attack and Defense. Tap a name that was misread to correct it. The app remembers the correction and uses it in later readings. A kingdom may also keep its wars on a web page. Enter the address of that page under Names and tap Fetch names, and the app spells the kingdoms and players the way the page does. A name that you have corrected yourself stays as you wrote it. This works for pages built like the one titled Orna War Tracker. On other pages the app finds no names.

The reading has been checked against screenshots of one finished war and a recording of one that was going on. In both, the attacks it read as won added up to the counters under the kingdoms' names, which count attacks only: 1 to 9 over 24 pairs, and 6 to 2 over 26. A capture on a phone read all 26 pairs of the second war.

## How it works

The app reads the screen through ScreenCaptureKit while Orna is in the foreground. Apple's Vision framework reads the text on each frame. Only a frame that is clearly an item screen counts, so the rename dialog, the keyboard and other apps do not replace the latest item.

The stats on screen are then compared with the item's base stats. All stats must agree on the quality. When they do not, the app shows a question mark. The usual reason is that the item is adorned.

## Language

The app, its notifications and the keyboard are in English and Swedish, and follow the phone's language. To use another language for Orna Goggles alone, tap Language behind the gear, which opens the app's page in iOS Settings. What the game writes, such as item names, stats and headings, stays in English.

## Appearance

The app looks like the game: black ground, the game's two typefaces and headings between grey rules. The Diagnostics page is drawn as a green terminal. Under Appearance, behind the gear, you can choose the system's look instead. Text follows the phone's text size in both.

## The name

The keyboard inserts a name built from a template you choose in the app, such as `{quality}% {base}`. That standard gives "190% Arisen Qatvanga". Arisen, Fey and Ashen make it another item and belong to the name. An element word such as Angelic or Natural is left out. `{element}` puts the element word back. `{name}` is the name as the game shows it, without the quality word (Ornate, Famed and so on). You build the template from blocks on the page that Change the template opens. There is a block for each variable, and you can put spaces and text of your own between them and drag the blocks into the order you want. The game takes names of up to 64 characters, where an emoji counts as two or more, and the preview says when a name is longer. With Empty the field before the name is inserted turned on, the key with the name on the keyboard replaces what is in the field, so you do not have to clear it first. The Clear key is then left out, which gives the name more room.

When the stats allow more than one quality, the name takes the lowest. `{quality.max}` and `{quality.range}` give the other readings. A celestial weapon has no quality of its own, so its name carries none.

## The keyboard

Besides the name, the keyboard has plain keys for searching and small edits, so that you do not have to switch keyboards in Orna. In the app you can change the letters from English to Swedish, Finnish, Norwegian, Danish or German.

The keyboard's settings are on a page of their own in the app:

- Key clicks.
- Keyboard haptics. iOS gives a keyboard haptics only with Full Access. The keyboard works without Full Access, and we suggest leaving it off unless you want haptics.
- Correct misspelt words. A word is corrected in the chosen language when it ends. Deleting straight afterwards puts your own word back. The words of the game's item names are left alone.
- Keys type when the finger touches, not when it lifts. Off in a new installation.
- Calibrate keyboard to your touch. You type a short text with all the letters of your keyboard, and the keyboard learns where your touches land on each key. Every time you type it again adds to what it knows, and a touch far from the others for the same key is left out. The page shows how many rounds and touches the calibration rests on, and draws how far each key has been moved.
- Aim above the touch. If your fingers land below where you aim, the keyboard can aim a number of points higher.

Not built yet: word suggestions, swipe typing, an emoji layer and a layout for landscape.

## Privacy

Everything happens on the phone. The app has no account and no server. It uses the network for one thing: when you tap Fetch names under Names on the Kingdom tab, it fetches the page whose address you have entered. The keyboard has no network code and works without Full Access.

The keyboard does not record what you type. The calibration records your touches on its own text, and keeps only how far from each key's centre they land. When you run the app from Xcode you get a debug build, which also keeps the touches of that text in a file in the app. All of it stays on the phone.

The player record and the banner are files in the app. The place of a measurement is saved only if you turn that on. It is rounded to a hundredth of a degree, about a kilometre, and is taken when the capture starts. The place is also in the file you export, so look at who you send that file to.

Screenshots are read from the pictures you choose. The app does not ask for access to the rest of your photo library.

Save diagnostics is a switch under Diagnostics, behind the gear in the app, and is off by default. While it is on, the app writes what it does to `log.txt` in its Documents folder. The log holds counts and settings, not the text of the screen, and goes on from one capture to the next.

A second switch, also off by default, saves the text of the screen too: all text the app reads, whichever app is showing, other players' names included, goes to `screen.txt`, together with the five latest frames. Turning the second switch off removes that file and the frames. Past 10 MB, the oldest lines of either file are dropped. Turning Save diagnostics off removes nothing; the button under Diagnostics removes both files and the frames. The files cannot be opened on the phone; copy them to a Mac with `xcrun devicectl device copy from`. The button removes them, and so does deleting the app.

The app reads the screen and types a name when you tap a key. It does not play the game for you.

## Requirements

- A physical iPhone with iOS 27 or later. ScreenCaptureKit does not build for the simulator.
- The game set to English. The app finds an item by its English name and reads the English words on the item screen. If you play in another language you can help the app learn it: see [issue #8](https://github.com/krissen/orna-goggles/issues/8).
- Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- Python 3 for the catalog tool, and Node 22.13 or later for the reference table (tested with Node 26).

## Building

1. Get the item data. It is not kept in this repository; see Data below.

   Make a folder of your own for YACO's files, for example with `mkdir -p local/yaco`; `local/` is ignored by git. Save `https://yaco-api.fqegg.top/manifest.json` there as `manifest.json` and `https://yaco-extra.fqegg.top/manifest.json` as `extra.json`. The first names a `codex.<hash>.json` and, under `locales`, an `en.<hash>.json`; the second names a `boss_scaling.<hash>.json`. Download `codex.<hash>.json` and `locales/en.<hash>.json` from the first host and `boss_scaling.<hash>.json` from the second, and put all three directly in the folder, without a `locales` subfolder. Keep the names of the first two and save the third as `boss.json`. Then build the catalog from the root of the repository:

   ```sh
   tools/import_yaco.py local/yaco
   ```

   Without the catalog the project still builds, but the app knows no items and says so, and the tests that need the catalog are skipped. The recordings of the game are not in the repository either, so the tests that replay them are skipped too.

2. Run the tests of the assessment engine. To also check the port against YACO's own code, save `src/utils/assess.ts` from [YACO's repository](https://github.com/67au/OrnaCodex) as `local/assess.ts` and run `tools/yaco_reference.mjs local/assess.ts` first.

   ```sh
   swift test
   ```

3. Generate the Xcode project and build for your phone.

   ```sh
   xcodegen generate
   open OrnaGoggles.xcodeproj
   ```

   The identifiers in the project belong to the developer's team. To sign with your own, change `io.github.krissen` to a prefix of your own in `project.yml` (the bundle identifiers and both App Group entries) and in `Shared/SharedStore.swift`, and generate the project again. Then pick your team for both targets under Signing & Capabilities in Xcode. XcodeGen writes the project anew each time, so the team has to be picked again after every `xcodegen generate`. Turn on Developer Mode on the phone, then build and run.

   Do not hand out builds. The catalog that a build bundles is third-party data.

   Each build says which one it is. The Diagnostics page behind the gear shows the version, the commit as `git describe` names it, the branch and the time of the build, and the diagnostics log carries the same line.

4. On the phone, add the keyboard under Settings › General › Keyboard › Keyboards.

## Data

Base stats and boss scaling come from [YACO (OrnaCodex)](https://github.com/67au/OrnaCodex) by 67au. `tools/import_yaco.py` turns YACO's published files into the small catalog the app bundles. Each entry also records the slot of the item when YACO gives it. Equipment whose stats cannot be assessed is kept with empty stats, so that the app still recognizes it by name. The catalog is generated locally and is not part of this repository.

## Credits

- The scaling and quality formulas are ported from YACO's `src/utils/assess.ts` (MIT, © 67au). Its licence is reproduced in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). `tools/yaco_reference.mjs` runs YACO's own code to produce a table that the tests check the port against.
- [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) showed that live assessment from screen reading worked. However, it is Android-only. The list of element words comes from its source.
- Like Poke Genie, the app works through notifications and a keyboard.
- The idea that the keyboard takes every touch in one view and finds the nearest key itself comes from [tasty-imitation-keyboard](https://github.com/archagon/tasty-imitation-keyboard). No code is taken from it.

More background is in [docs/prior-art.md](docs/prior-art.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Disclaimer

Orna Goggles is built by a player for other players. It is a fan project and is not affiliated with Northern Forge Studios in any way. The game, its names and its art belong to them.

All faults in the app are mine. I will gladly fix them if I hear of them, so please [open an issue](https://github.com/krissen/orna-goggles/issues).

Like it? [Buy me a coffee!](https://coff.ee/krissen)

## Licence

MIT. See [LICENSE](LICENSE).

[license-shield]: https://img.shields.io/github/license/krissen/orna-goggles.svg
[buymecoffee]: https://coff.ee/krissen
[buymecoffeebadge]: https://img.shields.io/badge/buy%20me%20a%20coffee-donate-yellow.svg
