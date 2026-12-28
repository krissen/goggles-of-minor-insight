# Orna Goggles

[![License][license-shield]](LICENSE)
[![BuyMeCoffee][buymecoffeebadge]][buymecoffee]

This is a companion app for the GPS game Orna by Northern Forge Studios. Orna Goggles is in no way affiliated with Northern Forge Studios. It is a fan project built to scratch my personal, highly subjective needs. See the [disclaimer](#disclaimer).

The primary use was to scan in-game inventory items, to assess the items. Yes, there already was Rawrbot, but it was such a chore to use and most often it couldn't successfully read adorned items. The app offers a keyboard, for ease of use.

Open an item in your inventory and a notification shows its quality, for example "188% Dokkalfar Sword". Open the rename dialog, switch to the Orna Goggles keyboard and one tap inserts that name. <!-- INSERT GIF HERE -->

A secondary use is to keep track of your stats. Have I progressed in competitive? In my region? How have I fared over time? The game only tells you your current level(s). Orna Goggles reads it, saves it, and shows a nice graph of how wisely you've spent your time. <!-- INSERT IMAGE HERE, maybe two; one of the ranking graph. One of, idk, some other stats. -->

## Using it

1. Open Orna Goggles and allow notifications.
2. Tap Start capture and choose to share the screen. Then switch to Orna.
3. Open an item in your inventory. A notification shows its quality.
4. Open the rename dialog and switch to the Orna Goggles keyboard with the globe key. Tap Clear to empty the field, and then the name at the top of the keyboard to insert it.
5. Stop the capture in the app when you are done.

An adorned item needs one more step: *scroll down.* Slowly down the item's screen until you see "Slots" under DETAILS. The app reads the stats of the adornments as they pass and the number of filled slots, takes what the adornments add off the item's stats, and assesses what is left. The question mark stays if a row was missed or if more than one quality would fit. <!-- INSERT GIF of scanning an adorned item -->

An item that has been assessed by the loupe shows its rating readily. In that case, the app uses that rating instead of calculating from the stats. Some accessories show no stats and can only be assessed with the loupe. A forged item whose level line is not on the screen also stays as a question mark, because its stats fit more than one level.

## Documentation

For players:

- [Reading items from screenshots](docs/user/items.md)
- [The player record and regional rank](docs/user/player-record.md)
- [Wishlists](docs/user/wishlists.md)
- [Kingdom wars](docs/user/kingdom-wars.md)
- [The name template](docs/user/name-template.md)
- [The keyboard](docs/user/keyboard.md)
- [Language and appearance](docs/user/language-and-appearance.md)
- [Moving your data](docs/user/moving-your-data.md)

For developers:

- [How it works](docs/developer/how-it-works.md)
- [Prior art](docs/developer/prior-art.md)
- [The style book](docs/developer/style.md)


## Privacy

Everything happens on the phone. The app has no account and no server. It uses the network for one thing: when you tap Fetch names under War, it fetches the page whose address you have entered. The keyboard has no network code and works without Full Access.

The keyboard does not record what you type. The calibration records your touches on its own text, and keeps only how far from each key's centre they land. When you run the app from Xcode you get a debug build, which also keeps the touches of that text in a file in the app. All of it stays on the phone.

The player record and the banner are files in the app. The place of a measurement is saved only if you turn that on. It is rounded to a hundredth of a degree, about a kilometre, and is taken when the capture starts. The place is also in the file you export, so look at who you send that file to.

Screenshots are read from the pictures you choose. The app does not ask for access to the rest of your photo library.

Save diagnostics is a switch behind the gear in the app and is off by default. While it is on, the app writes to its Documents folder all text it reads from the screen, whichever app is showing, together with the five latest frames. The log starts anew with each capture. The files cannot be opened on the phone; copy them to a Mac with `xcrun devicectl device copy from`, and delete the app to remove them.

The app reads the screen and types a name when you tap a key. It does not play the game for you.

## Requirements

- A physical iPhone with iOS 27 or later. ScreenCaptureKit does not build for the simulator.
- The game set to English. The app finds an item by its English name and reads the English words on the item screen. If you play in another language you can help the app learn it: see [issue #8](https://github.com/krissen/orna-goggles/issues/8).
- Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- Python 3 for the catalog tool, and Node 22.13 or later for the reference table (tested with Node 26).

## Building

<!-- TOO TERSE! Suggest having a *short* version here, and an elaborated version as a separate document. -->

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

<!-- KEEP CREDITS etc below ON THE MAIN PAGE, readme-->

## Credits

- The scaling and quality formulas are ported from YACO's `src/utils/assess.ts` (MIT, © 67au). Its licence is reproduced in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). `tools/yaco_reference.mjs` runs YACO's own code to produce a table that the tests check the port against.
- [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) showed that live assessment from screen reading worked. However, it is Android-only. The list of element words comes from its source.
- I looked at Poke Genie, which works through notifications and a keyboard.
- The idea that the keyboard takes every touch in one view and finds the nearest key itself comes from [tasty-imitation-keyboard](https://github.com/archagon/tasty-imitation-keyboard). (No code was copied nor harmed in the process.)

More background is in [docs/developer/prior-art.md](docs/developer/prior-art.md). To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Disclaimer

Orna Goggles is built by a player for other players. It is a fan project and is not affiliated with Northern Forge Studios in any way. The game, its names and its art belong to them.

All faults in the app are mine. I will gladly fix them if I hear of them, so please [open an issue](https://github.com/krissen/orna-goggles/issues).

Like it? [Buy me a coffee!](https://coff.ee/krissen)

## Licence

MIT. See [LICENSE](LICENSE).

[license-shield]: https://img.shields.io/github/license/krissen/orna-goggles.svg
[buymecoffee]: https://coff.ee/krissen
[buymecoffeebadge]: https://img.shields.io/badge/buy%20me%20a%20coffee-donate-yellow.svg
