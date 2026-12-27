# Orna Goggles

An iPhone app that reads the quality of an item in Orna while you look at it, and helps you rename the item so that the quality is in its name.

Open an item in your inventory and a notification shows its quality, for example "188% Dokkalfar Sword". Open the rename dialog, switch to the Orna Goggles keyboard and one tap inserts that name.

Orna Goggles is a fan project and is not affiliated with Northern Forge Studios. See the [disclaimer](#disclaimer).

## Status

Early and experimental. It runs on the developer's phone and is not on the App Store.

Assessment has been checked against eleven item screens from the game, at level 1 and level 10 and with and without anguish. Levels 2 to 9 have not been checked against the game. The game's Appraiser's Loupe has confirmed six assessments. Five of those six items were forged and adorned. The loupe disagreed about a ring whose stats fit 112.5 %. The app now leaves that ring without a quality until its rating is on the screen. Three celestial weapons from a screen recording come out at 100 %. The app first had to take the Titan pieces off two of them.

## Using it

1. Open Orna Goggles and allow notifications.
2. Tap Start capture and choose to share the screen. Then switch to Orna.
3. Open an item in your inventory. A notification shows its quality.
4. Open the rename dialog and switch to the Orna Goggles keyboard with the globe key. Tap Clear to empty the field, and then the name at the top of the keyboard to insert it.
5. Stop the capture in the app when you are done.

An adorned item needs one more step. The app shows a question mark where the quality would be, and the notification asks you to scroll. Scroll slowly down the item's screen until you see "Slots" under DETAILS. The app reads the stats of the adornments as they pass and the number of filled slots, takes what the adornments add off the item's stats, and assesses what is left. The question mark stays if a row was missed or if more than one quality would fit.

An item that the loupe has already been used on shows its rating, and the app then takes the quality from that. Some accessories show no stats and can only be assessed that way. A forged item whose level line is not on the screen also stays at a question mark, because its stats fit more than one level.

## How it works

The app reads the screen through ScreenCaptureKit while Orna is in the foreground. Apple's Vision framework reads the text on each frame. Only a frame that is clearly an item screen counts, so the rename dialog, the keyboard and other apps do not replace the latest item.

The stats on screen are then compared with the item's base stats. All stats must agree on the quality. When they do not, the app shows a question mark. The usual reason is that the item is adorned.

## The name

The keyboard inserts a name built from a template you choose in the app, such as `{quality}% {base}`. That standard gives "190% Arisen Qatvanga". Arisen, Fey and Ashen make it another item and belong to the name. An element word such as Angelic or Natural is left out. `{element}` puts the element word back. `{name}` is the name as the game shows it, without the quality word (Ornate, Famed and so on).

When the stats allow more than one quality, the name takes the lowest. `{quality.max}` and `{quality.range}` give the other readings. A celestial weapon has no quality of its own, so its name carries none.

## The keyboard

Besides the name, the keyboard has plain keys for searching and small edits, so that you do not have to switch keyboards in Orna. In the app you can change the letters from English to Swedish, Finnish, Norwegian, Danish or German.

The keyboard's settings are on a page of their own in the app:

- Keys type when the finger touches, not when it lifts.
- Aim above the touch. If your fingers land below where you aim, the keyboard can aim a number of points higher.
- Calibrate keyboard to your touch. You type a short English text, and the keyboard learns where your touches land on each key.
- Correct misspelt words. A word is corrected in the chosen language when it ends. Deleting straight afterwards puts your own word back. The words of the game's item names are left alone.
- Key clicks.
- Keyboard haptics. iOS gives a keyboard haptics only with Full Access. The keyboard works without Full Access, and we suggest leaving it off unless you want haptics.

Not built yet: word suggestions, swipe typing, an emoji layer and a layout for landscape. The return key names what it does in English only.

## Privacy

Everything happens on the phone. The app has no account, no server and no network access of its own, and the keyboard works without Full Access.

The keyboard does not record what you type. The calibration records your touches on its own text, and keeps only how far from each key's centre they land. When you run the app from Xcode you get a debug build, which also keeps the touches of that text in a file in the app. All of it stays on the phone.

Save diagnostics is a switch in the app and is off by default. While it is on, the app writes to its Documents folder all text it reads from the screen, whichever app is showing, together with the five latest frames. The log starts anew with each capture. The files cannot be opened on the phone; copy them to a Mac with `xcrun devicectl device copy from`, and delete the app to remove them.

The app reads the screen and types a name when you tap a key. It does not play the game for you.

## Requirements

- A physical iPhone with iOS 27 or later. ScreenCaptureKit does not build for the simulator.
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

4. On the phone, add the keyboard under Settings › General › Keyboard › Keyboards.

## Data

Base stats and boss scaling come from [YACO (OrnaCodex)](https://github.com/67au/OrnaCodex) by 67au. `tools/import_yaco.py` turns YACO's published files into the small catalog the app bundles. The catalog is generated locally and is not part of this repository.

## Credits

- The scaling and quality formulas are ported from YACO's `src/utils/assess.ts` (MIT, © 67au). Its licence is reproduced in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). `tools/yaco_reference.mjs` runs YACO's own code to produce a table that the tests check the port against.
- [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) showed that live assessment from screen reading worked. However, it is Android-only. The list of element words comes from its source.
- Like Poke Genie, the app works through notifications and a keyboard.
- The idea that the keyboard takes every touch in one view and finds the nearest key itself comes from [tasty-imitation-keyboard](https://github.com/archagon/tasty-imitation-keyboard). No code is taken from it.

More background is in [docs/prior-art.md](docs/prior-art.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Disclaimer

Orna Goggles is built by a player for other players. It is a fan project and is not affiliated with Northern Forge Studios in any way. The game, its names and its art belong to them.

All faults in the app are mine. I will gladly fix them if I hear of them, so please [open an issue](https://github.com/krissen/orna-goggles/issues).

## Licence

MIT. See [LICENSE](LICENSE).
