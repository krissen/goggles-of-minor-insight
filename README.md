# Orna Goggles

[![License][license-shield]](LICENSE)
[![BuyMeCoffee][buymecoffeebadge]][buymecoffee]

This is a companion app for the GPS game Orna by Northern Forge Studios. Orna Goggles is in no way affiliated with Northern Forge Studios. It is a fan project built to scratch my personal, highly subjective needs. See the [disclaimer](#disclaimer).

1. The primary use was to scan in-game inventory items, to assess the items. Yes, there already was a Discord bot for that, but it was such a chore to use and most often it couldn't successfully read adorned items. The app offers a keyboard, for ease of use.

   Open an item in your inventory and a notification shows its quality, for example "188% Dokkalfar Sword". Open the rename dialog, switch to the Orna Goggles keyboard and one tap inserts that name. <!-- INSERT GIF HERE -->

2. A secondary use is to keep track of your stats. Have I progressed in competitive? In my region? How have I fared over time? The game only tells you your current level(s). Orna Goggles reads it, saves it, and shows a nice graph of how wisely you've spent your time. <!-- INSERT IMAGE HERE, maybe two; one of the ranking graph. One of, idk, some other stats. -->

3. A third use is to keep track of your kingdom wars. Who attacked whom? Who won? How did the whole war go? Scroll through Attack and Defense on your kingdom's War page, and Orna Goggles reads each pair and its result, saves the war, and lets you share it as one picture or as a table. <!-- INSERT IMAGE HERE, of a shared war picture -->

## Using it

1. Open Orna Goggles and allow notifications.
2. Tap Start capture and choose to share the screen. Then switch to Orna.
3. Open an item in your inventory. A notification shows its quality.
4. Open the rename dialog and switch to the Orna Goggles keyboard with the globe key. Tap Clear to empty the field, and then the name at the top of the keyboard to insert it.
5. Stop the capture in the app when you are done.

About, behind the gear, says who makes the app, shows the version and the licences, and links to this documentation.

The Start tab lists the things the app scans for: items, your player record and your kingdom's war. Each row shows what was read last and when. If something is left to read, the row has an orange mark and says what to do in the game, for example "Attack is read. Scroll Defense to its end in the game." Tap a row to open its page.

An adorned item needs one more step: *scroll down.* Scroll slowly down the item's screen until you see "Slots" under DETAILS. The app reads the stats of the adornments as they pass and the number of filled slots, takes what the adornments add off the item's stats, and assesses what is left. The question mark stays if a row was missed or if more than one quality would fit. <!-- INSERT GIF of scanning an adorned item -->

An item that has been assessed by the loupe shows its rating readily. In that case, the app uses that rating instead of calculating from the stats. Some accessories show no stats and can only be assessed with the loupe. A forged item whose level line is not on the screen also stays as a question mark, because its stats fit more than one level.

## Documentation

For players:

- [Reading items from screenshots](docs/user/items.md)
- [The player record and regional rank](docs/user/player-record.md)
- [Wishlists](docs/user/wishlists.md)
- [Kingdom wars](docs/user/kingdom-wars.md)
- [Kingdom raids](docs/user/kingdom-raids.md)
- [Notifications](docs/user/notifications.md)
- [The name template](docs/user/name-template.md)
- [The keyboard](docs/user/keyboard.md)
- [Language and appearance](docs/user/language-and-appearance.md)
- [Moving your data](docs/user/moving-your-data.md)
- [Recording a fault for a report](docs/user/reporting-a-fault.md)

For developers:

- [Building](docs/developer/building.md)
- [How it works](docs/developer/how-it-works.md)
- [Prior art](docs/developer/prior-art.md)
- [The style book](docs/developer/style.md)

## Privacy

Everything happens on the phone. The app has no account and no server. It uses the network for one thing: when you tap Fetch names under War, it fetches the page whose address you have entered. The keyboard has no network code and works without Full Access.

The keyboard does not record what you type. The calibration records your touches on its own text, and keeps only how far from each key's centre they land. When you run the app from Xcode you get a debug build, which also keeps the touches of that text in a file in the app. All of it stays on the phone unless you export it: the file from Export all data also holds the keyboard calibration and its touches.

The player record and the banner are files in the app. The app also keeps the name of the last item it read, and when it read it. The place of a measurement is saved only if you turn that on. The app asks for the approximate position only, and saves what it gets rounded to a hundredth of a degree. With the switch on, the place is looked up when you turn the switch on and when a capture starts, and it is stored only with a measurement. The place is also in the file you export, so look at who you send that file to.

Screenshots are read from the pictures you choose. The app does not ask for access to the rest of your photo library.

Save diagnostics is a switch behind the gear in the app and is off by default. While it is on, the app writes a log of what it and its keyboard do, and of every notification as it was worded, which can name items, your lists and other players. A second switch adds all text the app reads from the screen, whichever app is showing, together with the five latest frames. The log goes on until you remove it in the app or delete the app. The Diagnostics page shares the log, the text and the frames as one zip, and removes them; see [recording a fault for a report](docs/user/reporting-a-fault.md).

The app reads the screen and types a name when you tap a key. It does not play the game for you.

## Requirements

- A physical iPhone with iOS 27 or later. ScreenCaptureKit does not build for the simulator.
- The game set to English. The app finds an item by its English name and reads the English words on the item screen. If you play in another language you can help the app learn it: see [issue #8](https://github.com/krissen/orna-goggles/issues/8).
- Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- Python 3 for the catalog tool, and Node 22.13 or later for the reference table (tested with Node 26).

## Building

Orna Goggles is not on the App Store, so you have to build it yourself. That takes a Mac with Xcode and an iPhone, and [Building, step by step](docs/developer/building.md) takes you through it.

Do not hand out builds. The catalog that a build bundles is third-party data.

Base stats and boss scaling come from [YACO (OrnaCodex)](https://github.com/67au/OrnaCodex) by 67au.

## Credits

- The scaling and quality formulas are ported from YACO's `src/utils/assess.ts` (MIT, © 67au). Its licence is reproduced in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). `tools/yaco_reference.mjs` runs YACO's own code to produce a table that the tests check the port against.
- [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) showed that live assessment from screen reading worked. However, it is Android-only. The list of element words comes from its source.
- I looked at Poke Genie, which works through notifications and a keyboard.
- The idea that the keyboard takes every touch in one view and finds the nearest key itself comes from [tasty-imitation-keyboard](https://github.com/archagon/tasty-imitation-keyboard). (No code was copied or harmed in the process.)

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
