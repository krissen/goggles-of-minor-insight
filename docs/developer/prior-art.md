# Prior art

This is the survey made on 2026-12-26 and 2026-12-27, before and while the first version was built. Each claim links to its source. A claim marked *unverified* has not been tested on a device or read in the primary source.

## Orna projects

| Project | What it is | Licence | Use for us |
|---|---|---|---|
| [Pokrzywnik/Orna-Fight-Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) | Android companion app (Kotlin). Live item assess through MediaProjection and PaddleOCR (ONNX), overlay with quality, tap to copy "name + quality%". Active (pushed 2026-11-13). | None stated | Closest functional match. Read for how the item screen is detected and parsed (`ItemAssessmentPipeline.kt`, `ItemMatcher.kt`, `ItemAssessor.kt`). No code is copied from it. The list of element words is taken from `ItemMatcher.kt` with the source stated; the words are the game's own. |
| [67au/OrnaCodex](https://github.com/67au/OrnaCodex) (YACO) | Web codex (Vue) with an assess view. | MIT | Assessment formula and types (`src/utils/assess.ts`, `src/types/assess.ts`). Reusable with attribution. |
| [67au/OrnaCodexCrawler](https://github.com/67au/OrnaCodexCrawler), [OrnaCodexEntries](https://github.com/67au/OrnaCodexEntries) | Crawler and build scripts for the codex data. | None / MIT | How the item base stats are obtained. The data itself comes from playorna.com; see the section on Northern Forge's terms. |
| [mauromaiodev/orna-item-quality](https://github.com/mauromaiodev/orna-item-quality) | Web app: screenshot in, quality out, reading done by Gemini. | None stated | Its README states the formula compactly and has tests for it. Shows that the screenshot flow works. It uses a cloud LLM, which we avoid. |
| [Ethiraric/ornaguide-rs](https://github.com/Ethiraric/ornaguide-rs) | Rust client for the orna.guide API. | MIT | A reference if the app should ever call orna.guide. The API was not reached on the survey date (*unverified*). |

No iOS app for Orna item assessment was found on the App Store (Swedish storefront) or on GitHub.

## The formula, read in OrnaCodex `src/utils/assess.ts` (MIT, copyright 67au)

- Per-level increment: `ceil(base / 10)` for normal items and `ceil(base / 8)` for boss-scaling items. Negative base stats use the divisors -75 and -600.
- Stat at a level: `ceil((base + (level == 1 ? 0 : level * increment)) * (quality + forgeBonus) / 100)`. The forge bonus is `level - 10` for levels 11–13 (Masterforged, Demonforged, Godforged) and 0 otherwise. Celestial weapons have 20 levels and no forge bonus.
- Quality from an observed stat: take the stat with the largest absolute value, excluding crit and dexterity, estimate `round(observed / statAt100 * (100 + forgeBonus) - forgeBonus)` and step by one until the computed stat matches. For stats below 100 several qualities give the same number, so the result is a range and the code marks whether it is exact.
- Crit does not scale. Dexterity scales with level but not with quality. Each anguish level adds 3 to quality, except for ward and foresight.
- Quality names: below 100 poor or broken, 100 regular, 101–119 superior, 120–139 famed, 140–169 legendary, 170 and above ornate.
- Adornment slots: +1 above quality 100, +2 from 170, +3 at Masterforged and Demonforged, +4 at Godforged, for items with scaling slots.

The function needs the item's base stats and whether it uses boss scaling. Both come from a codex database, not from the screen.

## Platform, read in Apple's documentation

- ScreenCaptureKit is available from iOS 27.0. The framework page says it "replaces ReplayKit for screen streaming and mirroring" and that "a broadcast extension is no longer necessary" ([ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit)).
- Background capture is a documented feature. The framework page tells you to configure a background mode to capture while the app is in the background. Apple's sample declares two background modes "so ScreenCaptureKit continues to run while the app isn't frontmost", one so "the stream survives backgrounding for full-display capture" ([Capturing screen content on iOS](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios)). The extracted text dropped the key names; read them in the sample project.
- The sample keeps a microphone session alive. Before a full-display capture it activates an `AVAudioSession` in the `playAndRecord` category so the microphone tap keeps producing samples in the background. Whether screen capture alone, without the audio session, keeps the app running is not stated. One project reports that its app was suspended despite the background mode ([LensLink #161](https://github.com/MyNamesEMurray/LensLink/pull/161)). The spike below shows that capture alone was enough.
- The person starts capture through the system picker. `SCContentSharingPicker.present()` gives a full-display filter; there is no silent start. Frames arrive in an `SCStreamOutput` callback, so no recording file is needed.
- The persistent capture entitlement is macOS only (VNC apps, macOS 14.4) and does not apply to us.
- The sample requires a physical device running iOS 27. A beta-era note says the framework does not build for the simulator ([Kavsoft](https://x.com/_Kavsoft/status/2070998684192677965)).
- Apple's article on custom keyboards says that a keyboard without open access has read-only access to the containing app's shared containers and no network ([Configuring open access for a custom keyboard](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard), read through a search summary, not in full). The keyboard can therefore show the latest scan, but it cannot write history or preferences back.
- Poke Genie's App Store listing confirms a keyboard for checking values without leaving the game, and scanning from screenshots or screen recording ([listing](https://apps.apple.com/se/app/poke-genie/id1143920524)). A user review reports that live scanning breaks with an invalid broadcast session.

## Northern Forge's terms, read at playorna.com/terms on 2026-12-26

- Under section 7 (Fair play), service may be refused for "Using third-party software to interface with the product for the purpose of automation" and for "Contributing to or performing the development of tools made to automate use of the Service". Our app reads the screen and inserts a name when the person taps a key. It plays nothing on its own, but it is third-party software used alongside the game, and whether Northern Forge counts it as automation is their call.
- Section 13 (i) prohibits using the site "to spam, phish, pharm, pretext, spider, crawl, or scrape". The item base stats live in the codex on playorna.com. Crawling it ourselves would break this clause, and the existing community datasets were built by crawlers.
- Section 13 (d) prohibits infringing their intellectual property, which covers game art and the name.

## App Store name

Guideline 5.2.1 covers third-party trademarks in names and metadata. Forum threads report rejections of "X for [game]" titles, in one case despite a letter from the publisher ([thread 84709](https://developer.apple.com/forums/thread/84709)). Northern Forge Studios publishes its own "The Codex: Official Orna Guide". No published policy on third-party tools was found. The repository is named `orna-goggles`; the app can fall back to "Goggles" with Orna named in the subtitle.

## Feasibility spike, 2026-12-26

Run on an iPhone 16 Pro with iOS 27.3, built with Xcode 27.3 and a free Personal Team. The diagnostic log and frames are kept locally under `local/spike-2026-12-26/`.

- Capture survives without an audio session while Orna is frontmost. The app received 3 482 frames in 71 seconds, about 49 per second, at the full 1206 × 2622 pixels. Only the `screen-capture` background mode was needed. The `com.apple.developer.screen-recording` entitlement from Apple's sample could not be provisioned for the Personal Team, and capture worked without it.
- Vision reads the item screen correctly. `.accurate` recognition took 300–450 ms per frame and returned the stat lines verbatim, for example `Att: 329 (+316) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9)`. A new item was picked up on the next two-second pass.
- Orna accepts a third-party keyboard in its rename dialog, and `textDocumentProxy.insertText` fills the field.
- The keyboard reads the App Group container without Full Access. It showed the item and a frame counter that the app wrote.
- The App Group must be registered once in Xcode's Signing & Capabilities pane. `xcodebuild -allowProvisioningUpdates` did not register it for the Personal Team.
- `SCStreamConfiguration.minimumFrameInterval` is unavailable on iOS, so the app cannot ask for fewer frames and has to drop them itself.

The spike also showed what the parser has to handle:

- Our own notification banner covers the header line of the item screen. The item name must be taken from the body of the screen, not the header.
- Behind the rename dialog the item screen is dimmed and reads as garbage (`AlL: 241(7234)`). The last valid scan must be kept.
- The capture also sees the keyboard, the screenshot sheet and other apps' notifications. Only a frame that parses as an item screen may update the result.
- Once, after returning from the screenshot sheet, the keyboard area was blank until the dialog was reopened. Not reproduced.

Two decisions were made on 2026-12-26. Item base stats are taken from the community datasets, with origin and licence stated. Reading the screen and inserting a name on a key press is not considered automation under section 7.

## Item data

- YACO serves its data as static files: `https://yaco-api.fqegg.top/manifest.json` names the current `codex.<hash>.json` and `locales/en.<hash>.json`, and `https://yaco-extra.fqegg.top/manifest.json` names `boss_scaling.<hash>.json`. On 2026-12-26 the codex was dated 2026-09-03 and held 2 759 items, of which 2 337 have at least one of the ten stats the app reads.
- Boss scaling is a hand-maintained table in [67au/OrnaCodexExtra](https://github.com/67au/OrnaCodexExtra) with the values 1 (boss scaling), -1 (normal) and 0 (unknown). That repository states no licence.
- Arisen variants are separate items; element prefixes are not. "Arisen Deathbringer" has its own entry and base stats. Element words such as "Icy" or "Angelic" are not part of any name in the data. The lookup therefore drops the element words in front of a name, and no other word. The 55 words are those listed in Fight Tracker's `ItemMatcher.kt` (read on 2026-12-27); the two that occur in our own logs, "Natural" and "Shocking", are among them.
- The catalog and the reference table are not kept in git. They are built locally by `tools/import_yaco.py` and `tools/yaco_reference.mjs`. Tests quote single base values and the lines of screen text they need.

## Assessment, verified

- Checked against the game, five items read on device come out in the quality class the game shows: Fail-not 177 % and Dokkalfar Sword 188 % (Ornate), Arisen Deathbringer 181 % (Ornate), Boulderbold 127 % (Famed), Annwn Rapier 115 % (Superior). All five were level 1. Six more screens were read from screenshots on 2026-12-27 and all come out exact within Ornate: Arisen Stone Dagger at level 1 (196 % and 180 %) and at level 10 (190 % and 171 %), Court Staff 192 % and Ancient Jinn Staff 183 %. The level 10 daggers fit only with boss scaling, and their dexterity of 108 matches the level 10 value for a base of 48.
- Checked against YACO, the Swift port gives the same stat as YACO's own functions on 6 237 combinations of base, level, scaling and quality, and recovers a range that holds YACO's answer on every one.
- All stats must agree. YACO assesses from the largest stat alone. That gave an adorned item an exact-looking 222 %. We take the overlap of what every stat allows and report "no single quality fits" when they disagree or when the item shows a stat it should not have.
- Anguished items show their plain stats in the STATS box, which is what the app reads. The separate ANGUISHED STATS box shows 888 for the dagger at 171 % and Anguished 4, which is the stat at 183 %. That agrees with YACO's rule of 3 per anguish level, but only Anguished 4 has been seen.
- Adorned items are assessed by taking the adornments off the stats. Fight Tracker marks stats that disagree with the others as possibly adorned (`ItemAssessor.kt`), and YACO does not work back from a screen. Neither reads the adornment rows. The app collects the distinct rows while the screen is scrolled. It does not count them, because identical rows cannot be told apart between frames. It then tries every way to fill the slots that "Slots 12/12" reports with at least one of each row, and accepts a quality only when every way that leaves stats a quality can explain gives the same one. A row that no frame showed would be made up for with more of the rows that were read, so the app also checks that the frames follow on each other: every frame must show a row that an earlier frame showed, or the ADORNMENTS header. When one does not, the quality stays "?" until the rows have been scrolled through again from the top. A row skipped in the middle of a run of identical rows is not noticed, and neither is a row that is on screen but cannot be read.
- One adorned item has been run through this, from seven screenshots read with `tools/ocr.swift` on 2026-12-27: a Godforged Swansong at level 13 with twelve adornments of six kinds. Attack, magic and ward all give 195 % once the adornments are off. The item lacks defense, resistance and dexterity, and those come out at zero. Its ANGUISHED STATS box gives 204 % at Anguished 3, which is again 3 per level. A second adorned item, a Masterforged Ymir Brilliant Feathers at level 11 with three of fifteen slots filled, gives 172 % from attack and ward.
- The Appraiser's Loupe confirmed both on 2026-12-27. It rates the Feathers 86.5 and the Swansong 99.0 out of 100, which is half of the quality with the forge bonus: (172 + 1) / 2 and (195 + 3) / 2. The second rating was predicted before the loupe was used. Another tool had given their owner 188 % and 193 %.
- OCR misreads adornment rows that the close button covers ("Att: 14 Mag: 14 Def: 1"), so rows are only taken from the part of the frame above the button.
- Celestial weapons follow YACO's rule: level 20, normal scaling and no forge bonus. A screen recording from 2026-12-27 shows a Celestial Staff without adornments whose magic, resistance, ward and foresight are exactly the catalog's values at level 20 and quality 100, and two Celestial Lutes that also give 100 % once their five Titan pieces are taken off. Four of the pieces on one lute lower resistance.
- The recording is replayed through the same code as the app runs (`Tracker`), at two frames a second. It showed a header that slides under the status bar and reads as "07:00 | Inventory", which made the clock the item's name. An item screen now counts only when the name above "Inventory" is repeated under the picture.
- The app's diagnostics log can be replayed in the same way. A log from 2026-12-27 with nine items showed five more ways a reading goes wrong: an anguished row read as two lines, a long adornment row that wraps, a row cut off at the screen's edge, the header read as "STATS-", and a "Renamed" banner over the next item's header, which left the previous item held while the new item's rows were collected. Each has a test built from the log's lines.
- A third loupe was used on armour. A Godforged Fey Yeti Coat with eight adornments of six kinds solved to 161 %, and the loupe gave 82.0, which is (161 + 3) / 2.
- A fourth loupe covers forge level 12 and negative base stats: a Demonforged Arisen Plagued Cuirass Diabolus with HP −434 and mana −482 solved to 174 %, and the loupe gave 88.0, which is (174 + 2) / 2.
- An item the loupe has been used on shows "Rating: 100.0/100" on its own screen. The app reads it, takes the quality from it and logs whether the stats agree, so every such item the player opens is a check of the formula at no cost.
- "Natural" in a name is an element prefix: the app's log shows the element tag EARTHEN on a Natural Fallen Sky Helmet and none on a plain one, and the game's codex lists only "Fallen Sky Helmet".
- Two more loupes on 2026-12-27: a Demonforged Arisen Surtr's Cuirass that solved to exactly 100 % got 51.0, and an Ornate Tarnished King's Crown whose stats allow 182 and 183 got 91.0, so the lower of the two was right.
- A seventh loupe did not confirm the formula: a Superior Carl's Ring with HP 225, Att 81 and Def 41 over base values of 200, 72 and 36 got 56.0, which is quality 112, but 112 % gives HP 224. All three stats fit 112.5 %. Either the game keeps a finer quality than whole percent and the rating rounds it down, or the base values are off. The app shows no quality for such an item until the rating is on the screen.
- Levels 2–9 have not been verified against the game.

## Naming

- Players put quality first. Names seen in a real inventory: "193% Swansong", "190% Angelic Arisen Qatvanga", "129% Icy Swansong". In these names the element prefix stays and the quality word goes. Our standard template leaves the element word out as well, and `{element}` puts it back.
- Fight Tracker copies "name quality%", with a range such as "186–200%" when the quality is not unique, and "Unknown" when it cannot assess.
- Poke Genie has a name generator with presets and a format of your own ([announcement](https://x.com/pokegenieinfo/status/1045346864604880896)). Its exact variables were not found in any public source.
- In posts on r/OrnaRPG the habit reported most often is the quality in per cent in the name, since the quality word is gone after masterforging. Some players add an emoji for the element or for an effect. Amities are named after what they do, as in "40% crit / bb1", so that the search in the inventory finds them. That name is the only one with a separator in a player's own words. The posts are a handful, most of them from 2019 to 2022, read on 2026-12-27 through an archive that refused part of the queries. Discord and names seen only in screenshots were not read.
- No name in those posts had an abbreviation for a forge tier, a mark for PvP, raid, keep or sell, or the level.
- The game's rename field takes 64 characters, and an emoji counts as two or more. Measured in the game on 2026-12-27: 64 letters fitted, and 27 emoji that make 63 units fitted with no room for one more. Emoji are accepted.
- YACO has a button that copies the name followed by the quality, in the same order as Fight Tracker.
- Orna Goggles builds the name from blocks, with a few presets and a live preview. The default template is `{quality}% {base}`.

## Keyboard, surveyed on 2026-12-27

The keyboard has its own plain keys, drawn to follow the system keyboard. Three existing projects were looked at before going further.

- KeyboardKit (github.com/KeyboardKit/KeyboardKit) is the one in use and kept up to date. It renders a native-looking keyboard with input and long-press callouts, haptics and autocomplete, and plugs into a `UIInputViewController`. Its README says "KeyboardKit is closed-source" with a free engine; the 110 and more locales, autocomplete and themes need the paid KeyboardKit Pro. Pricing is on keyboardkit.com and was not read.
- TastyImitationKeyboard (github.com/archagon/tasty-imitation-keyboard and forks) imitates the system keyboard in UIKit, with the joined key-and-callout shape. It dates from iOS 8 and is not maintained. Its code was not read.
- Keymochi BaseKeyboard (github.com/Keymochi/BaseKeyboard) is a small baseline that its author says is not maintained as a framework.

Apple gives no way to reuse the system keyboard's keys in an extension, and developers report on Apple's forums that iOS 26 and later draw a glass container around a custom keyboard that the extension cannot change (threads 800971 and 800838).

Fast typing lost letters at first, and others have met that. TastyImitationKeyboard's `ForwardingView.swift` (read on 2026-12-27; its header says all rights reserved, so the idea is used and no code) lets one view take every touch, look up the nearest key and send the key its events. It keeps a table of which touch holds which key. Our `KeyStack` does the same, and types a held key when a second finger lands so that letters keep their order. A thread on Apple's developer forums (654645) reports keys at the left edge answering a second late because of the system's edge gestures. The fix reported there is to defer those gestures and turn off the delay on the window's gesture recognisers. Apple has not confirmed it. The keyboard does both.

Gaps between keys took no touches at first. LocalFlow's pull request 35 (read on 2026-12-27) reports the same: its keyboard dropped 7.0 characters per 100 against 1.3 for Apple's, the touches counted in the key area equalled the characters typed, and the suspected cause is that iOS does not deliver a touch on a fully transparent point of a keyboard extension. Its fix is a background of grey at 2 % alpha, after which its tester called the dropped taps essentially gone. Ours has the same tint. Apple has not confirmed the cause.

The system keyboard also decides differently which key a touch means, and three sources describe how (all read on 2026-12-27).

- Gunawardana, Paek and Meek, "Usability Guided Key-Target Resizing for Soft Keyboards" (2010), write that the iPhone's keyboard resizes the invisible target of each key by how likely the letter is, so that part of the drawn "y" gives "t" after "habi". They show that resizing without a limit made typing 10 % worse than fixed targets on two of their test sets, and that keeping a central part of each key that always gives that key made it 6 to 17 % better.
- Weir, Rogers, Murray-Smith and Löchtefeld, "A User-Specific Machine Learning Approach for Improving Touch Accuracy on Mobile Devices" (2012), find that the offset between the aimed point and the reported one differs from person to person and across the screen, that a model per person learned from about 200 touches cut errors by 23 % on buttons of 2 mm radius, 14 % on 3 mm and 5 % on 4 mm, and that one person of theirs gained nothing. They cite an earlier study in which one fixed shift cut text-entry errors by 9.1 %.
- "Can Capacitive Touch Images Enhance Mobile Keyboard Decoding?" (arXiv 2410.02264, 2024) measured, without a language model, 5.7 % wrong characters when the key under the reported point is taken, the same with distance to the key centres, and 4.2 % with a model trained on where touches land.

Dictus (issue 949) and Typer (issue 197) plan the same resizing for their iOS keyboards; neither gives figures. Ours takes the nearest key and uses no letter probabilities. The player can set a fixed lift (off by default) and can calibrate an offset for each key by typing a known text in the app. The touches of every round are kept and fitted together. A touch more than three times the median distance from the median of its key, and more than 10 points, is left out. An early debug build recorded where on a key each touch landed during ordinary typing, but never which key. That log gave the first measurement and has been taken out, since the calibration gives the same from a known text.

The keyboard stays our own for now. A closed-source dependency fits badly in an MIT repo that others should be able to build, and what we need is small: letters, a few signs and one key that inserts the name. It has caps lock, long-press letters and signs, the enlarged key, a full stop on two spaces, a delete key that repeats, a return key that names what it does, a slide from the 123 key to a sign, cursor movement on a held space bar, and key clicks. Misspelt words are corrected with the system's own spell checker (`UITextChecker`), which knows the spelling of the chosen language but not which word is likely after the last one. What it lacks compared with the system keyboard is word suggestions, swipe typing, an emoji layer and a layout for landscape.

## The player record

The app reads the Player Record screen and keeps the ranks and statistics over time. The developer did this before with a shortcut and scripts in Scriptable that read a screenshot, took the three numbers after "GLOBAL RANK" in the order they came, and added a line to a file. A number written with a space in it, or a misread "#", moved the values one step. The app pairs each value with the label on the same line. It can import that file.

We found no other tool that reads this screen. Web searches on 2026-12-27 for how the ranks work and for a site with the leaderboards found no such tool or site. The app does not read the leaderboard at the end of the screen, since it lists other players.

How the game decides a regional rank is described in one source that we could read, "The Ultimate Orna User Interface Guide" on Orna Legends (ornalegends.com/home/the-ultimate-orna-ui-guide, by Shabbash, dated 6 September 2020, read on 2026-12-27). It says that the regional board "filters players into a 10 x 10 lat/long grid", that the region of the origin town decides the square, that the origin town can be changed once every seven days, and that each board shows the top 100 and refreshes once a day. A search result quotes a second document as saying "10° x 10° Areas", but the document itself could not be read. The guide does not say where the squares start. The app assumes whole tens of degrees and says so to the player. We have not read what the question mark beside Regional rank says in the game.

The app saves where the phone is. That place differs from the origin town when the player travels. The origin town is not on this screen, so the app cannot read it.

## Kingdom wars, surveyed on 2026-12-27

- We found no tool that reads the Kingdom War page of Orna. Picsew and Scrollie make one long screenshot from a screen recording of any app, which gives a picture of a war and no data.
- Kingdoms keep their own records. The one we have seen is a web page titled Orna War Tracker, a single HTML file that holds its data as one JSON object: the kingdom's members, its wars with date, opponent and result, and one row for each battle with side, row number, member, opponent and status (Win, Loss or No Action).
- The table that the app shares has the columns of those battle rows, so that a war read by the app can be added to such a record. We do not know how the page's keeper enters data.
- The app also takes the spelling of names from that page. Of the names read from two wars, 13 of 15 of the kingdom's own players and 22 of 26 opponents already matched the page exactly.
- We found no public list of kingdoms and their members.

## Joining a scrolled list into one picture, surveyed on 2026-12-27

A kingdom wants a picture of the whole war, and each list is longer than the screen. `tools/stitch_war.swift` makes one picture of each list from a screen recording. It is a prototype on the computer, and nothing of it is in the app.

Three apps on the App Store make long screenshots from scrolling, by their own descriptions. None was tried.

- [Picsew](https://apps.apple.com/us/app/id1208145167) turns scrolling in any app into one picture and joins screenshots by the areas that overlap. The player can adjust each join.
- [Scrollie](https://apps.apple.com/us/app/id6757146579) joins screen recordings or screenshots on the device, and stops by itself when the scrolling ends.
- [Tailor](https://apps.apple.com/us/app/id1494098739) records through the screen recording button in Control Center. The player ends the recording by holding still for three seconds.

Four open projects were found on GitHub. The matching code of the first three was read, and only the README of the fourth.

- [stitch-it](https://github.com/edend10/stitch-it) (Python, last changed in 2019, no licence stated) takes a number of evenly spaced frames from a recording and gives them to OpenCV's panorama stitcher. It does not look for frames that stand still.
- [seamshot](https://github.com/jaeheeMin/seamshot) (Swift, no licence stated) joins screenshots. It looks for the distance that gives the longest unbroken run of matching rows, leaves out rows that stay in place, such as a header, and puts the seam in the middle of the longest part that is the same in both pictures. A picture without a match is skipped and listed.
- [PinTool](https://github.com/jayson-sheyue/PinTool) (Swift, MIT, for the Mac) compares the columns that change down the page. It turns a match down when another distance scores almost as well, because the rows of a list resemble each other.
- [LongImageStitcher](https://github.com/Haibo-Zhou/LongImageStitcher) (Swift, last changed in 2021, no licence stated) turns the pictures on their side and uses OpenCV's stitcher.

Apple's Vision framework has [a request that finds how far one picture is moved from another](https://developer.apple.com/documentation/vision/vntranslationalimageregistrationrequest). We tried it on still frames from four recordings of the page. In 15 pairs of frames that shared at least a quarter of the list area, the distance down the page was right to the pixel. In 10 pairs that shared almost nothing, or that came from different lists, it gave a wrong distance, with a confidence of 1.0 each time. It can measure a distance but does not tell whether two frames belong together.

For the still frames, ffmpeg has [freezedetect](https://ffmpeg.org/ffmpeg-filters.html#freezedetect), which compares the mean difference between frames with a limit and reports each period without a significant change. Its usual limit of 0.001 found 17 of the 36 stops in our four recordings, since the characters on the page keep moving. With 0.003 and at least 0.25 seconds it found all 36, and the page was at rest in every frame taken. `tools/measure_stills.py` repeats the measurement.

We took freezedetect for the still frames. The joining is our own. It puts each seam where the two frames differ least, as seamshot does. Three things made our own joining worth keeping.

- Two frames are joined by the text lines that both hold. A frame with fewer than three lines in common with the others is reported and left out, so a stretch that was scrolled past is noticed and not guessed. The pixels then only correct the distance, by at most two pixels in our recordings.
- The Attack and Defense lists look alike and share the top of the page. The text tells them apart, by the heading under the tabs. The player's own match stands above the tabs and again in the list, with the same lines, so lines above the tabs are only compared with each other. Without that rule one frame ended up 1 889 pixels from its place.
- A phone's notification can cover the top of a frame. Those rows are taken from another frame when there is one.

A recording made in HDR comes out at half the light when macOS converts it to SDR: the game's white became 200 of 255, where a screenshot has 254. The tool corrects this with a fixed factor, measured against screenshots from one phone.

## Capture by stops, surveyed on 2026-12-28

The app is to read the War page at each place where the player stops scrolling, and to tell them that the stop was taken while the game is in front.

**Finding a still screen.** ScreenCaptureKit marks a frame as [idle](https://developer.apple.com/documentation/screencapturekit/scframestatus/idle) when the display did not change, and lists the [redrawn areas](https://developer.apple.com/documentation/screencapturekit/scstreamframeinfo/dirtyrects) of a frame. Neither is enough for this page, where figures move all the time while the list stands still. Comparing shrunken grey frames against a limit, as [freezedetect](https://ffmpeg.org/ffmpeg-filters.html#freezedetect) does, found the stops in our recordings (above).

**Telling the player.** The capture runs in the app itself, not in an extension: the app holds the stream and declares the `screen-capture` background mode. So whatever signals the player is done by an app that is in the background.

- A local notification is the documented route, and the app sends them during capture today. Its [sound](https://developer.apple.com/documentation/usernotifications/unmutablenotificationcontent/sound) has to be set, and the app sets none today, so its notices are silent. Whether the phone then vibrates is the player's sound settings.
- [AudioServicesPlayAlertSound](https://developer.apple.com/documentation/audiotoolbox/audioservicesplayalertsound(_:)) with [kSystemSoundID_Vibrate](https://developer.apple.com/documentation/audiotoolbox/ksystemsoundid_vibrate) vibrates the phone, except under a recording audio session, which the app does not have. The page does not say whether it works from the background. *Unverified*.
- [UIFeedbackGenerator](https://developer.apple.com/documentation/uikit/uifeedbackgenerator) and Core Haptics: neither page read says that haptics play for an app in the background, and Core Haptics [stops its engine](https://developer.apple.com/documentation/corehaptics/chhapticengine/stoppedreason/applicationsuspended) for an app that is suspended. *Unverified*, and not counted on.

Whether the app can vibrate the phone while the game is in front is therefore not established by the documentation. It has to be measured on the phone.

## Diagnostics and sharing a log, surveyed on 2026-12-29

The app's diagnostics are files in its Documents folder: `log.txt` (what the app did), `screen.txt` (every reading of the screen), up to five pictures, `frame-N.jpg`, and the system's reports of crashes and hangs, `report-*.json`. The text and the pictures are written only with the second switch on.

**Unified logging.** Apple's [Logger](https://developer.apple.com/documentation/os/logging) stores messages centrally in memory and on disk, to be read with Console, the `log` tool, Xcode or the OSLog framework. [Debug and info messages are normally not kept on disk, and the others only up to a storage limit](https://developer.apple.com/documentation/os/generating-log-messages-from-your-code), after which old ones are purged. The system [redacts dynamic strings unless they are marked public](https://developer.apple.com/documentation/os/generating-log-messages-from-your-code), but not integers, floating-point numbers or Booleans, and Apple asks that sensitive values be [marked private](https://developer.apple.com/documentation/os/oslogprivacy), with a hash mask where lines have to be matched.

**Reading the log back on the phone.** [OSLogStore](https://developer.apple.com/documentation/oslog/oslogstore) exists on iOS 15 and later. Its [system scope](https://developer.apple.com/documentation/oslog/oslogstore/scope/system) and the [local store](https://developer.apple.com/documentation/oslog/oslogstore/local()) are for macOS only, which leaves an iOS app [its current process identifier](https://developer.apple.com/documentation/oslog/oslogstore/scope/currentprocessidentifier). We take this to mean that a run that crashed or was ended cannot be read by the next one, and that the app cannot read its keyboard's messages. Neither has been tried on a phone (*unverified*).

**Crashes and hangs.** [MetricKit](https://developer.apple.com/documentation/metrickit) hands an app its own diagnostic reports, on the phone and without a server. From iOS 27 this is [MetricManager](https://developer.apple.com/documentation/metrickit/metricmanager), and [MXMetricManager](https://developer.apple.com/documentation/metrickit/mxmetricmanager) and [MXDiagnosticPayload](https://developer.apple.com/documentation/metrickit/mxdiagnosticpayload) are marked deprecated. A [DiagnosticReport](https://developer.apple.com/documentation/metrickit/diagnosticreport) can be encoded as JSON, and not every event gives one. Whether reports reach a build installed from Xcode is *unverified*. Without any code, a user can [send a crash report from the phone](https://developer.apple.com/documentation/xcode/diagnosing-issues-using-crash-reports-and-device-logs), and TestFlight and the App Store collect crash reports for the developer.

**sysdiagnose.** Apple lists [instructions for taking one](https://developer.apple.com/bug-reporting/profiles-and-logs/). The instructions themselves ask for a developer sign-in and were not read. It is a tool for reports to Apple about the whole system, and we do not count on it.

**TestFlight.** A tester can send [a screenshot and up to 4,000 characters of comment](https://testflight.apple.com/), and crash reports come with it. The developer sees [screenshots, comments and crashes](https://developer.apple.com/help/app-store-connect/test-a-beta-version/view-tester-feedback) in App Store Connect. Neither page describes attaching a file.

**Ways to hand over a file.** The share sheet, through [ShareLink](https://developer.apple.com/documentation/swiftui/sharelink) or [UIActivityViewController](https://developer.apple.com/documentation/uikit/uiactivityviewcontroller), sends what the app gives it to the place the user picks, and nothing else is exposed. [UIFileSharingEnabled](https://developer.apple.com/documentation/bundleresources/information-property-list/uifilesharingenabled) shares the whole Documents folder, where this app also keeps its wars and lists, and [a user can add and remove files there](https://developer.apple.com/library/archive/documentation/General/Reference/InfoPlistKeyReference/Articles/iPhoneOSKeys.html). [LSSupportsOpeningDocumentsInPlace](https://developer.apple.com/library/archive/documentation/General/Reference/InfoPlistKeyReference/Articles/LaunchServicesKeys.html) lets an app open originals from file providers. That the two keys together show the folder in the Files app is common knowledge that was not found on the pages read (*unverified*). The [mail composer](https://developer.apple.com/documentation/messageui/mfmailcomposeviewcontroller) needs Mail to be set up, and shows the developer the sender's address. A folder read with [the forUploading option](https://developer.apple.com/documentation/foundation/nsfilecoordinator/readingoptions/foruploading) comes out as a zip, with no dependency.

**Where the file ends up.** A GitHub issue takes [`.txt`, `.log` and other files up to 25 MB](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files), and in a public repository they can be read by anyone, without signing in.

**What other apps do.**

| App | How the log leaves | Warning and redaction |
|---|---|---|
| [Signal](https://github.com/signalapp/Signal-iOS/blob/8bbac7867195482f5f91d51aa5f2d93d323adeda/Signal/Debugging/DebugLogs.swift#L372) (AGPL) | Zips the log folder with `.forUploading`, shows a preview, uploads it and offers the link by mail, copy or share sheet. | Says before sending that the log [will be online for 30 days at an unpublished URL](https://github.com/signalapp/Signal-iOS/blob/8bbac7867195482f5f91d51aa5f2d93d323adeda/Signal/translations/en.lproj/Localizable.strings). Log lines are [scrubbed as they are written](https://github.com/signalapp/Signal-iOS/blob/8bbac7867195482f5f91d51aa5f2d93d323adeda/SignalServiceKit/Debugging/ScrubbingLogFormatter.swift#L9) of phone numbers, identifiers and addresses. |
| [Element X](https://github.com/element-hq/element-x-ios/blob/de931f543aa1b80bf00e5e6ff780af7939d247a0/ElementX/Sources/Services/BugReport/BugReportService.swift#L87) (AGPL) | A report form in the app uploads compressed logs to its own server. | A switch, "Allow logs", [on when the logs can be sent](https://github.com/element-hq/element-x-ios/blob/de931f543aa1b80bf00e5e6ff780af7939d247a0/ElementX/Sources/Screens/BugReportScreen/BugReportScreenViewModel.swift#L38), and a row to view them first. No redaction in the code read. |
| [Pocket Casts](https://github.com/Automattic/pocket-casts-ios/blob/e3d163a1ccf920b16998713aee89c67dbdc8ce58/podcasts/LogsView.swift#L108) (MPL) | Shows the log, writes it to a temporary `.txt` and offers ShareLink or mail. | No warning in that view. No redaction in the code read. |
| [WordPress](https://github.com/wordpress-mobile/WordPress-iOS/blob/4a9153e06d15a307aa272c286c1ff77e0d997e46/Modules/Sources/Support/UI/Application%20Logs/ActivityLogDetailView.swift#L34) (GPL) | A list of log files, each shown with a ShareLink for the file. | No warning in that view. No redaction in the code read. |
| [Pulse](https://github.com/kean/Pulse/blob/37b4702fced8a829d5af29a13f9e48666885ea52/Sources/PulseUI/Views/ShareStoreViewModel.swift#L109) (MIT, a library) | Exports its store, or text, HTML or HAR, to the share sheet, with a choice of sessions and levels. | Its network logger can [redact chosen headers, query items and JSON fields](https://github.com/kean/Pulse/blob/37b4702fced8a829d5af29a13f9e48666885ea52/Sources/Pulse/NetworkLogger/NetworkLogger.swift#L81) when told to. |

**The keyboard.** Without Full Access a keyboard has [no network, and can read but not write the app's shared container](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard), so nothing it writes can reach the app's export. With Full Access it can write there. A keyboard must [work without full access and collect user activity only to improve the keyboard](https://developer.apple.com/app-store/review/guidelines/) (guideline 4.4.1). This keyboard writes no log, and records nothing that is typed.

**Privacy.** `log.txt` is written in the app's own words: times, the build, settings, counts, error codes and the names of items. `screen.txt` and the pictures hold whatever was on the screen: the player's and other players' names, kingdom names, chat in the game, and notices from other apps. The guidelines also ask for [consent and a clear indication when an app records user activity](https://developer.apple.com/app-store/review/guidelines/) (2.5.14), and for the App Store label, [data counts as collected when it leaves the phone and the developer can keep it](https://developer.apple.com/app-store/app-privacy-details/).

**Size.** In our own test runs five pictures took about 1.5 MB, and a `screen.txt` of 850 kB shrank to 64 kB with gzip. Each text file is capped at 10 MB, so a zip of everything stays well under GitHub's limit.

## The look of the game

Measured in screenshots of the player record: a black ground, heading bars in a warm dark brown (`#1a1512`) with grey rules (`#746c65`), and white text. The headings are set in Cinzel Decorative Bold, which the heading RANKINGS matches letter for letter. The text is set in Merriweather Sans Light: "Global Rank" is 224 points wide in that typeface and about 222 in the game at the same size. Both have the SIL Open Font Licence and are bundled with the app. The game uses pixel art in pictures and icons only.

## Open questions

1. Does capture hold over a long session (battery, heat, memory), and what happens when the phone locks?
2. How is the catalog delivered to players, if it is not in the repository: downloaded by the app from YACO, or built into a release?
3. Will the Fight Tracker author grant a licence?
4. Is the app name acceptable to Apple and to Northern Forge?
5. Does the regional rank follow the origin town or the place where the player is, and where do the squares start?

## Build identity

Surveyed on 2026-12-27. The usual way is a build phase that runs `git describe --tags --always --dirty` and writes the answer into the built product. XcodeGen offers [`postBuildScripts` with `outputFiles` and `basedOnDependencyAnalysis`](https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md#build-script). Chosen: a resource file written into the built app, so that no generated file lies in the source tree and the processed Info.plist is not edited. Script sandboxing is switched off for the app target, since the script reads the git directory.

## Localisation

Surveyed on 2026-12-27. Apple's current format is the [String Catalog](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog): one `.xcstrings` file per target and table, with plural variations, and Xcode can extract the strings from the code (`SWIFT_EMIT_LOC_STRINGS`). A catalog named `InfoPlist.xcstrings` translates the usage descriptions.

No XcodeGen documentation on catalogs was found by searching. Tried here with the installed XcodeGen: `.xcstrings` files among a target's sources are picked up, their languages become the project's `knownRegions`, and `developmentLanguage` and `CFBundleLocalizations` can be set in `project.yml`.

Catalogs in Swift packages have had trouble with `swift build` on the command line ([Apple Developer Forums](https://developer.apple.com/forums/thread/739447)), and `GogglesCore` is tested that way. So the package has no catalog. It calls `String(localized:)`, which looks in the main bundle: the app's catalog on the phone, and no catalog under `swift test`, where the English key is returned whatever the Mac's language.

The keyboard extension has its own bundle and therefore its own catalog. Whether a language chosen for the app alone in iOS Settings also reaches its keyboard is *unverified*.

## Wishlists, surveyed on 2026-12-27

[Destiny Item Manager](https://destinyitemmanager.com) reads [wish lists](https://github.com/DestinyItemManager/DIM/wiki/Creating-Wish-Lists) that players write as plain text, one wanted item and its perks on each line with optional notes, loaded from a file or from an address on GitHub. Community lists are shared there, for example in [dim-wish-list-sources](https://github.com/48klocs/dim-wish-list-sources). [One community draft](https://github.com/kj415j45/kj-wishlist-draft) proposes a JSON form with a schema instead.

Build planners for other games, such as [Path of Building](https://github.com/PathOfBuildingCommunity/PathOfBuilding), let players keep whole builds and pass them on, but hold far more than a list of wanted items.

We found no wishlist or build planner for Orna in a short search. The community keeps its builds in spreadsheets, one column for each build and one row for each slot.

We take from this: a small text file that a player can edit and share, matching on an id that does not change, a note on each entry, and lists shared as files in a repository.

## Log coverage, surveyed on 2026-12-27

There is no ready-made rule that requires a log line for each action in SwiftUI. [SwiftLint](https://github.com/realm/SwiftLint) has custom rules written as regular expressions. [Harmonize](https://github.com/perrystreetsoftware/Harmonize) lets architecture rules be written as unit tests, with a baseline for violations that are already known.

`tools/check_log.py` works with a baseline in the same way: it lists the gaps that are known and fails on new ones. It needs no new dependency. It judges each save or hand-over by its innermost function or closure, since a whole SwiftUI `body` is one function and one log line anywhere in it would pass every action in it.

## Notices in the app, surveyed on 2026-12-28

Apple advises that feedback match its weight and that an [alert](https://developer.apple.com/design/human-interface-guidelines/alerts) not be used only to inform, that [nothing be told by colour alone](https://developer.apple.com/design/human-interface-guidelines/accessibility), that views which go away on a timer be avoided, that motion be damped under Reduce Motion, and that [VoiceOver](https://developer.apple.com/design/human-interface-guidelines/voiceover) be told of visible changes, which [`AccessibilityNotification.Announcement`](https://developer.apple.com/documentation/accessibility/accessibilitynotification/announcement) does, with a priority.

We found no toast component in SwiftUI for iOS 27, though that does not prove there is none. Of the open libraries, [SwiftMessages](https://github.com/SwiftKickMobile/SwiftMessages) is the most used and announces to VoiceOver but is built on UIKit, [swiftui-toasts](https://github.com/sunghyun-k/swiftui-toasts) announces with high priority and is archived, [Drops](https://github.com/omaralbeik/Drops) announces and was last released in 2023, and in [PopupView](https://github.com/exyte/PopupView), [AlertToast](https://github.com/elai950/AlertToast), [Popups](https://github.com/Mijick/Popups) and [SimpleToast](https://github.com/sanzaru/SimpleToast) a search of the source found nothing for VoiceOver.

We chose to build our own: it is one view, one value and one announcement, it has the app's look, and the app has no interface dependencies. A success goes away after about five seconds, against Apple's advice on timers; a failure stays until it is closed, and nothing goes away while VoiceOver is on.

The notice lies over the app's root. It shows above a pushed page, and not above a sheet or a full-screen cover; nothing the app tells of is done from one.

## Reading speed, surveyed on 2026-12-28

A reading normally takes under half a second, and single ones take seconds or more than a minute. The capture reads while the game is in front, so the app is in the background. Apple's developer forums could not be opened by the tool that read the other sources; what is said of them comes from search summaries and is marked so.

iOS 27 restricts background access to the Neural Engine, and an app needs the entitlement `com.apple.developer.background-tasks.continued-processing.inference` for it ([release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes), [entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.background-tasks.continued-processing.inference)). Neither page names Vision, and it is not documented whether a restricted request fails, falls back to the processor or waits. The capability is not offered to a free account ([supported capabilities](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)). Core ML work on the GPU is reported refused in the background (forum, search summary only).

On macOS, the first `.accurate` reading compiles its models and caches them under `Library/Caches` (`e5rt`). Measured cold times are 55 to 100 seconds against under a second warm, and `.fast` is not affected ([Snapzy 842](https://github.com/duongductrong/Snapzy/issues/842), [local-operator-ui 2725](https://github.com/damianvtran/local-operator-ui/pull/2725), [iphone-use 550](https://github.com/leeguooooo/iphone-use/pull/550)). The second of these also found a warm-up at utility priority unfinished after four minutes that took under one minute at user-initiated priority. Whether iOS behaves the same is not known.

The compute device of a request is chosen with `setComputeDevice(_:for:)` from `supportedComputeStageDevices` ([documentation](https://developer.apple.com/documentation/vision/vnrequest/setcomputedevice(_:for:))); `usesCPUOnly` is deprecated. Apple presented processor-only recognition as the way to read in the background, at a lower speed on purpose ([WWDC19, session 234](https://developer.apple.com/videos/play/wwdc2019/234/)). `.fast` uses less memory and handles stylised type worse ([documentation](https://developer.apple.com/documentation/vision/recognizing-text-in-images)). Turning language correction off is documented as faster and less accurate. No iPhone timings were found for any of these settings, and no report of this exact case. A comparison of sampled pixels before reading is used by an Android companion app ([Orna-Fight-Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker)); it shortens work that is not the problem here.

What is measured: every reading is timed, in parts, with the phone's state, its processor time and Vision's error, and the line is written to the diagnostics log for a reading over a second, a failed one and the warm-up, or for every reading with "Time every reading" on. A capture ends with the count, median, 90th percentile and longest time of each kind of reading. Three settings for test runs change one thing each: the processor only, user-initiated priority, and the captured frame handed to Vision as it is. What is not known: which of these causes is at work on this phone, if any.
