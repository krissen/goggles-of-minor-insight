# Prior art

This page says what exists, what we took from it and why we chose as we did. *Unverified* marks a claim that has not been tested on a device or read in the primary source.

## Orna projects

| Project | What it is | Licence | Use for us |
|---|---|---|---|
| [Pokrzywnik/Orna-Fight-Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) | Android companion app (Kotlin) with live item assessment through screen capture and OCR. | None stated | Read for how it parses the item screen. No code is copied. Our list of element words comes from its `ItemMatcher.kt`, and the words are the game's own. |
| [67au/OrnaCodex](https://github.com/67au/OrnaCodex) (YACO) | Web codex with an assess view. | MIT | Assessment formula and types (`src/utils/assess.ts`, `src/types/assess.ts`). |
| [67au/OrnaCodexCrawler](https://github.com/67au/OrnaCodexCrawler), [OrnaCodexEntries](https://github.com/67au/OrnaCodexEntries) | Crawler and build scripts for the codex data. | None / MIT | How the item base stats are obtained. |
| [mauromaiodev/orna-item-quality](https://github.com/mauromaiodev/orna-item-quality) | Web app that reads a screenshot with Gemini. | None stated | States the formula compactly and tests it. We avoid a cloud LLM. |
| [Ethiraric/ornaguide-rs](https://github.com/Ethiraric/ornaguide-rs) | Rust client for the orna.guide API. | MIT | A reference if the app should ever call orna.guide. |

The release notes of [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) 3.0 name tracking of proofs and keys, undo of the last scan, and start and stop from the overlay. Its live assessment is in English only. The source states no licence, so we take ideas only.

## The assessment formula

From OrnaCodex [`src/utils/assess.ts`](https://github.com/67au/OrnaCodex) (MIT, copyright 67au).

- The per-level increment is `ceil(base / 10)` for normal items and `ceil(base / 8)` for boss-scaling items. Negative base stats use the divisors -75 and -600.
- A stat at a level is `ceil((base + (level == 1 ? 0 : level * increment)) * (quality + forgeBonus) / 100)`. The forge bonus is `level - 10` for levels 11–13 (Masterforged, Demonforged, Godforged) and 0 otherwise. Celestial weapons have 20 levels, normal scaling and no forge bonus.
- Quality comes from the largest observed stat apart from crit and dexterity. Estimate `round(observed / statAt100 * (100 + forgeBonus) - forgeBonus)` and step by one until the computed stat matches. Below 100 several qualities give the same number, so the result is a range.
- Crit does not scale. Dexterity scales with level and not with quality. Each anguish level adds 3 to quality, except for ward and foresight.
- Quality below 100 is poor or broken, 100 regular, 101–119 superior, 120–139 famed, 140–169 legendary, and 170 and above ornate.
- Items with scaling slots get 1 more adornment slot above quality 100, 2 from 170, 3 at Masterforged and Demonforged, and 4 at Godforged.

The base stats and the boss scaling come from a codex database and not from the screen. The Swift port gives the same stat as YACO's functions on 6 237 combinations. The formula also agrees with the game's Appraiser's Loupe, which rates an item at half its quality with the forge bonus. One Superior ring got a rating that its stats do not fit, so the game may keep finer quality than whole per cent or the base values may be off. The app shows no quality for such an item until the rating is on the screen. Levels 2–9 are untested against the game, and only anguish levels 3 and 4 have been seen.

Where we differ:

- YACO assesses from the largest stat alone. We require all stats to agree, and report "no single quality fits" when they do not.
- The app reads the plain stats in the STATS box of an anguished item.
- Fight Tracker marks disagreeing stats as possibly adorned. The app takes the adornments off instead. It collects the distinct adornment rows while the screen is scrolled, without counting them, since identical rows cannot be told apart between frames. It accepts a quality only when every way of filling the slots with those rows that leaves explainable stats gives the same one.
- Every frame must show a row already seen or the ADORNMENTS header, or the quality stays "?" until the rows are scrolled through again. A row skipped within a run of identical rows, or one that cannot be read, goes unnoticed.

## Orna Fight Tracker's assessor

The assessor of Orna Fight Tracker (`ItemAssessor.kt`) differs from ours in three rules, each tried on our stored readings of the game: 111 items, 108 of them in the catalog. The screens in test files and replay scenarios are measured apart, since some of them are invented. We take ideas from it and copy no code.

- Scaling. For a boss item it tries both scalings and keeps the one that explains more stats; for another item it turns to boss scaling when normal scaling gives nothing. We follow the catalog and try both only when the catalog does not know. Trying both for every item gives one quality for 102 items against our 103, and turning to the other scaling only on failure gives the same 103. With the ratings hidden, the stats alone give the rating's quality for all 11 rated items that get one answer, each way.
- Quality words. Its bands are Broken 70–89, Poor 90–100, Superior 101–120, Famed 121–140, Legendary 141–170 and Ornate 171–200. We keep ours, where Ornate starts at 170, because the stats of one Ornate item give exactly 170. That rests on our formula and not on a loupe rating, and the other boundaries have no case on our screens.
- Numbers. It drops a comma or full stop inside a number and reads "2.052" as 2052. We take that, and count an apostrophe and a no-break space too, before exactly three digits, in stat lines and in the player record. Without the rule "1,654" reads as 1 with no sign of error, and "1.654" as nothing. Our screens have ordinary spaces only, so the rule changes no reading of them.

## Item data

- YACO serves static files. `https://yaco-api.fqegg.top/manifest.json` names the current `codex.<hash>.json` and `locales/en.<hash>.json`, and `https://yaco-extra.fqegg.top/manifest.json` names `boss_scaling.<hash>.json`.
- Boss scaling is a hand-maintained table in [67au/OrnaCodexExtra](https://github.com/67au/OrnaCodexExtra) with 1 (boss), -1 (normal) and 0 (unknown). That repository states no licence.
- We take the base stats from these community datasets, with origin and licence stated.
- YACO has language files for English and for Chinese in two scripts. They hold the item names and a part of the labels on the item page. The words the app steers by are not among them.
- Arisen variants are separate items and element prefixes are not, so the lookup drops element words in front of a name and no other word. The 55 words are those in Fight Tracker's `ItemMatcher.kt`.
- The catalogue and reference table are kept out of git and built by `tools/import_yaco.py` and `tools/yaco_reference.mjs`. Tests quote only single base values and lines of screen text.

## Capture and platform

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) is available from iOS 27.0. It "replaces ReplayKit for screen streaming and mirroring", and "a broadcast extension is no longer necessary".
- Apple documents [capture in the background](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios), and its sample also keeps an audio session. One project reports suspension despite the background mode ([LensLink #161](https://github.com/MyNamesEMurray/LensLink/pull/161)).
- The app declares only the `screen-capture` background mode and keeps no audio session, and capture keeps running while Orna is in front. It does without the sample's `com.apple.developer.screen-recording` entitlement, which a free Personal Team cannot provision.
- The person starts capture through the system picker, and there is no silent start. Frames arrive in a callback, so no recording file is needed. `minimumFrameInterval` is unavailable on iOS, so the app drops frames itself.
- Capture needs a physical device. A beta-era note says the framework does not build for the simulator ([Kavsoft](https://x.com/_Kavsoft/status/2070998684192677965)).
- How capture holds over a long session, and what happens when the phone locks, are untested.
- Poke Genie does the same for another game, with a keyboard and scanning from screenshots or recordings ([listing](https://apps.apple.com/se/app/poke-genie/id1143920524)).

The capture also sees notifications, the rename dialog and the keyboard. So the item name is taken from the body of the screen, the last valid scan is kept, and only a frame that parses as an item screen, with the name repeated under the picture, updates the result. Recordings and logs are replayed through the same code as the app (`Tracker`), and past misreadings are kept as tests.

## Northern Forge's terms

From [the terms](https://playorna.com/terms) (read 2026-12-26).

- Section 7 allows refusing service for "Using third-party software to interface with the product for the purpose of automation" and for "Contributing to or performing the development of tools made to automate use of the Service". The app reads the screen and inserts a name when the person taps a key. We do not consider that automation, but the call is Northern Forge's.
- Section 13 (i) prohibits using the site "to spam, phish, pharm, pretext, spider, crawl, or scrape". So we do not crawl the codex on playorna.com. The community datasets were built by crawlers.
- Section 13 (d) prohibits infringing their intellectual property, which covers game art and the name.

## App Store name

Guideline 5.2.1 covers third-party trademarks in names, and forum threads report rejections of "X for [game]" titles ([thread 84709](https://developer.apple.com/forums/thread/84709)). Northern Forge publishes its own "The Codex: Official Orna Guide". The repository is named `orna-goggles`, and the app can fall back to "Goggles" with Orna in the subtitle.

## Naming items

- Players put quality first, as in "193% Swansong" or "129% Icy Swansong". Fight Tracker copies "name quality%", as does a button in YACO. Poke Genie has presets and a format of the player's own ([announcement](https://x.com/pokegenieinfo/status/1045346864604880896)).
- In a handful of r/OrnaRPG posts, mostly from 2019 to 2022, the commonest habit is the quality in per cent in the name. Some add an emoji, and amities are named after what they do, as in "40% crit / bb1".
- The rename field takes 64 characters, and an emoji counts as two or more.
- We build the name from blocks, with presets and a live preview. The default template is `{quality}% {base}`, and `{element}` puts the element word back.

## Keyboard

The keyboard is our own. Orna accepts a third-party keyboard in its rename dialog. Without Full Access a keyboard has [no network and only reads the app's shared container](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard), so it can show the latest scan and cannot write anything back. Ours writes no log and records nothing that is typed.

Candidates were [KeyboardKit](https://github.com/KeyboardKit/KeyboardKit) (maintained, but closed source with paid features), [TastyImitationKeyboard](https://github.com/archagon/tasty-imitation-keyboard) (from iOS 8, unmaintained) and [Keymochi BaseKeyboard](https://github.com/Keymochi/BaseKeyboard) (not maintained as a framework). A closed-source dependency fits badly in an MIT repository that others should be able to build, and what we need is small. Apple gives no way to reuse the system keyboard's keys, and developers report a glass container around custom keyboards on iOS 26 and later (Apple's forums, threads 800971 and 800838).

It lacks word suggestions, swipe typing, an emoji layer and a landscape layout. Spelling is corrected with `UITextChecker`, which does not know which word is likely next.

### Touches

- One view takes every touch and looks up the nearest key, and types a held key when a second finger lands. The idea is from TastyImitationKeyboard's `ForwardingView.swift`, whose header says all rights reserved, so no code is used.
- System edge gestures can delay keys at the left edge (Apple's forums, thread 654645). The keyboard defers them, a fix Apple has not confirmed.
- Gaps between keys took no touches until the key area got a grey tint at 2 % alpha. LocalFlow's pull request 35 reports the same, and Apple has not confirmed the cause.
- The iPhone's keyboard resizes each key's target by how likely the letter is (Gunawardana, Paek and Meek, "Usability Guided Key-Target Resizing for Soft Keyboards", 2010). Unlimited resizing was worse than fixed targets on some of their test sets.
- The offset between aimed and reported point differs between people, and a model per person cuts errors (Weir et al., "A User-Specific Machine Learning Approach for Improving Touch Accuracy on Mobile Devices", 2012, and arXiv 2410.02264, 2024).

We therefore take the nearest key, use no letter probabilities and let the player calibrate an offset for each key by typing a known text, or set a fixed lift. Touches far from their key's median are left out.

## Player record

The app pairs each value with the label on the same line, because taking the numbers in reading order, as an earlier Scriptable shortcut did, shifts the values when one is misread. It can import that shortcut's file. The leaderboard lists other players and is not read.

[The Ultimate Orna User Interface Guide](https://ornalegends.com/home/the-ultimate-orna-ui-guide) (Shabbash, 6 September 2020) says that the regional board "filters players into a 10 x 10 lat/long grid" by the region of the origin town, which can be changed once every seven days. The app assumes that the squares start at whole tens of degrees and tells the player so. It saves where the phone is, which differs from the origin town when the player travels, since the origin town is not on this screen.

## Kingdom wars

[Picsew](https://apps.apple.com/us/app/id1208145167) and [Scrollie](https://apps.apple.com/us/app/id6757146579) make one long screenshot from a recording of any app, which gives a picture of a war and no data. Kingdoms keep their own records, for instance a web page titled Orna War Tracker that holds one JSON object with members, wars and one row for each battle. The table the app shares has the columns of those rows, and the app takes the spelling of names from that page.

### Joining a scrolled list into one picture

`tools/stitch_war.swift` makes one picture of each war list from a recording. It runs on a computer and is not part of the app.

Besides Picsew and Scrollie, [Tailor](https://apps.apple.com/us/app/id1494098739) makes long screenshots on the phone. Open projects are [stitch-it](https://github.com/edend10/stitch-it) (no licence stated) and [LongImageStitcher](https://github.com/Haibo-Zhou/LongImageStitcher) (no licence stated), which use OpenCV's stitcher, [seamshot](https://github.com/jaeheeMin/seamshot) (no licence stated), which matches rows, and [PinTool](https://github.com/jayson-sheyue/PinTool) (MIT), which compares the columns that change.

Apple's [image registration request](https://developer.apple.com/documentation/vision/vntranslationalimageregistrationrequest) gives a wrong distance with full confidence for frames that hardly overlap, so the joining is our own.

- Still frames are picked with ffmpeg's [freezedetect](https://ffmpeg.org/ffmpeg-filters.html#freezedetect) at 0.003 and 0.25 seconds, since the moving characters make its usual limit miss stops. `tools/measure_stills.py` repeats the measurement.
- Frames are joined by the text lines that both hold, so a stretch scrolled past is noticed and not guessed. The pixels only correct the distance, and the seam goes where the frames differ least, as in seamshot.
- The Attack and Defense lists look alike and are told apart by their heading. Lines above the tabs are compared only with each other.
- A recording made in HDR converts to half the light, which a fixed factor measured on one phone corrects.

## Kingdom raid count

We found no tool that counts what a player spends on kingdom raids. [orna-raid-resource-bot](https://github.com/jkerry/orna-raid-resource-bot), a Discord bot with no licence stated and no change since 2021, plans how a kingdom splits its orns between raids. That is a budget and not a count. The release notes of [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker/releases) up to 3.3 name proofs and keys, not raids. We therefore build our own. The community wiki says that a [kingdom summons a raid by spending kingdom orns](https://ornarpg.fandom.com/wiki/Raids).

The rule rests on eleven starts in eight recordings, and on three holds that were let go. They were measured with `tools/measure_raid.swift`.

- The raid's cost page is headed "Kingdom Raid". It gives the name, the cost before "orns" and a START RAID button that is held.
- After a start the same raid's page says "Started:" and its button reads HOLD TO BATTLE. A start is counted when that page is read within 10 s of the cost page. A hold let go early leads to no such page.
- Starts without the glitch that hides the top of the page are reported but not recorded, so nothing rests on the glitch.
- The rule reads text and not colour. The button of a berserk raid is red before and after the start, so a rule that starts from the amber of the hold misses it.
- "(BERSERK)" can stand in the name on one of the two pages and not on the other, so names are compared without it.
- The coin before the cost is sometimes read as a digit. The cost is the grouped digits before "orns" that most reads give.
- The list of raids opens raids that others have started, so a cost page is forgotten when the list is read. A scrolled list shows no heading to know it by, so the rule cannot rely on this.
- The started page can be in view for as little as 1.4 s. A reading every 2 s can miss it, so the app has to read faster while a cost page awaits its start.
- A lobby gathers players for the fight of a raid that is already started. It counts nothing.
- The game does not show whether two players share the cost.

The rule is `RaidReader` in `Sources/GogglesCore` and the sums are `RaidLog`.

## Look of the game

The colours follow the game's player record, and headings are set in Cinzel Decorative Bold, which matches the game's, with text in Merriweather Sans Light, which is close to it. Both have the SIL Open Font Licence and are bundled with the app.

## Build identity

A build phase with `git describe` is the usual way ([XcodeGen's build scripts](https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md#build-script)). We write a resource file into the built app, so that no generated file lies in the source tree. Script sandboxing is off for the app target, since the script reads the git directory.

## Localization

The app uses Apple's [String Catalog](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog), which XcodeGen picks up among a target's sources. `GogglesCore` has no catalogue, because catalogues in Swift packages have had trouble with `swift build` ([Apple Developer Forums](https://developer.apple.com/forums/thread/739447)). Whether a language chosen for the app alone in iOS Settings also reaches its keyboard is *unverified*.

## Wishlists

[Destiny Item Manager](https://destinyitemmanager.com) reads plain-text [wish lists](https://github.com/DestinyItemManager/DIM/wiki/Creating-Wish-Lists) that are [shared as files](https://github.com/48klocs/dim-wish-list-sources), and [a community draft](https://github.com/kj415j45/kj-wishlist-draft) proposes JSON. [Path of Building](https://github.com/PathOfBuildingCommunity/PathOfBuilding) keeps whole builds. The Orna community keeps builds in spreadsheets. We take a small text file that a player can edit and share, matched on an id that does not change, with a note on each entry.

## Log coverage

[SwiftLint](https://github.com/realm/SwiftLint) takes custom rules, and [Harmonize](https://github.com/perrystreetsoftware/Harmonize) has architecture tests with a baseline. `tools/check_log.py` uses a baseline too and needs no new dependency. It judges each save or hand-over by its innermost function or closure, since one log line anywhere in a SwiftUI `body` would otherwise pass every action in it.
