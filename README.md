# Orna Goggles

An iPhone app that reads the quality of an item in Orna while you look at it, and helps you rename the item so that the quality is in its name.

Open an item in your inventory and a notification shows its quality, for example "188% Dokkalfar Sword". Open the rename dialog, switch to the Orna Goggles keyboard and one tap inserts that name.

Orna Goggles is a fan project. It is not affiliated with or endorsed by Northern Forge Studios.

## Status

Early and experimental. It runs on the developer's phone and is not on the App Store. Assessment has been checked against eleven item screens from the game, at level 1 and level 10 and with and without anguish. Six items, five of them forged and adorned, have been assessed from what the screen shows, and the game's Appraiser's Loupe confirmed all six. An item that the loupe has already been used on shows its rating, and the app then takes the quality from that. An item with no stats, as some accessories are, can only be assessed that way. When the stats allow more than one quality, the name takes the lowest; `{quality.max}` and `{quality.range}` give the other readings. Three celestial weapons from a screen recording come out at 100 %, which their unadorned stats give exactly.

## How it works

The app reads the screen through ScreenCaptureKit while Orna is in the foreground. You start the capture yourself in the system's screen sharing dialog, and stop it when you are done.

Apple's Vision framework reads the text on each frame. Only a frame that is clearly an item screen counts, so the rename dialog, the keyboard and other apps do not replace the latest item.

The stats on screen are then compared with the item's base stats. All stats must agree on the quality. When they do not, usually because the item is adorned, the app shows a question mark where the quality would be.

An adorned item can still be assessed. Scroll down its screen, past the adornments, to the line "Slots" under DETAILS. The app reads the stats of the adornments as they pass and the number of filled slots, takes what the adornments add off the item's stats, and assesses what is left. The question mark stays if a row was missed or if more than one quality would fit.

A custom keyboard shows the latest item and inserts a name built from a template you choose, such as `{quality}% {base}`. That standard gives "190% Arisen Qatvanga": words that make it another item, like Arisen, Fey and Ashen, belong to the name, and the element word, like Angelic or Natural, is left out. `{element}` puts it back, and `{name}` is the whole name as the game shows it.

The app has a switch named Save diagnostics, which is off by default. While it is on, the app writes all text it reads from the screen, from any app, and the five latest frames to its Documents folder.

Everything happens on the phone. The app has no account, no server and no network access of its own, and the keyboard works without Full Access. The keyboard also has plain keys for searching and small edits, with English letters unless you choose another language in the app. It corrects misspelt words in that language when a word ends, and deleting straight afterwards puts your own word back. The keyboard's settings are on a page of their own in the app. There you can also type a short text so that the keyboard learns where your touches land on each key; only that text is recorded, and it stays on the phone. iOS gives a keyboard haptics only with Full Access, so the keyboard asks for it, and it is off unless you turn it on. We suggest leaving it off unless you want haptics. It reads the screen and types a name when you tap a key. It does not play the game for you.

## Requirements

- iOS 27 or later, on a physical iPhone. ScreenCaptureKit does not build for the simulator.
- Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- Python 3 for the catalog tool, and a recent Node for the reference table (tested with Node 26).

## Building

1. Get the item data. It is not kept in this repository; see Data below.

   Download YACO's two manifests into a folder of your own, for example `local/yaco`. Save the one from `yaco-api.fqegg.top` as `manifest.json` and the one from `yaco-extra.fqegg.top` as `extra.json`. The first names a `codex.<hash>.json` and a `locales/en.<hash>.json`, the second a `boss_scaling.<hash>.json`. Download those three into the same folder, keep the names of the first two and save the third as `boss.json`. Then build the catalog:

   ```sh
   tools/import_yaco.py local/yaco
   ```

   Without the catalog the project still builds, but the app knows no items and the tests that need the catalog are skipped.

2. Run the tests of the assessment engine. To also check the port against YACO's own code, save YACO's `src/utils/assess.ts` as `local/assess.ts` and run `tools/yaco_reference.mjs local/assess.ts` first.

   ```sh
   swift test
   ```

3. Generate the Xcode project and build for your phone.

   ```sh
   xcodegen generate
   open OrnaGoggles.xcodeproj
   ```

   In Xcode, pick your team for both targets under Signing & Capabilities and check the App Group. Then build and run on the phone.

4. On the phone, add the keyboard under Settings › General › Keyboard › Keyboards.

## Data

Base stats and boss scaling come from [YACO (OrnaCodex)](https://github.com/67au/OrnaCodex) by 67au. `tools/import_yaco.py` turns YACO's published files into the small catalog the app bundles. The catalog is generated locally and is not part of this repository.

## Credits

- The scaling and quality formulas are ported from YACO's `src/utils/assess.ts` (MIT, © 67au). Its licence is reproduced in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). `tools/yaco_reference.mjs` runs YACO's own code to produce a table that the tests check the port against.
- [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) showed that live assessment from the screen works, on Android.
- The interaction model, notifications plus a keyboard, follows Poke Genie.

More background is in [docs/prior-art.md](docs/prior-art.md).

## Licence

MIT. See [LICENSE](LICENSE).
