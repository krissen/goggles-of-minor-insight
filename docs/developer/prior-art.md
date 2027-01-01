# Prior art

This page lists the projects and documentation we have looked at, what we took from them and the reasons for our choices. *Unverified* marks a claim that has not been tested on a device or read in the primary source.

## Orna projects

| Project | Description | Licence | Our use |
|---|---|---|---|
| [Pokrzywnik/Orna-Fight-Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) | Android companion app (Kotlin) with live item assessment through screen capture and OCR. | None stated | Read for how it parses the item screen. No code is copied. Our list of element words comes from its `ItemMatcher.kt`, and the words are the game's own. |
| [67au/OrnaCodex](https://github.com/67au/OrnaCodex) (YACO) | Web codex with an assess view. | MIT | Assessment formula and types (`src/utils/assess.ts`, `src/types/assess.ts`). |
| [67au/OrnaCodexCrawler](https://github.com/67au/OrnaCodexCrawler), [OrnaCodexEntries](https://github.com/67au/OrnaCodexEntries) | Crawler and build scripts for the codex data. | None / MIT | Shows how YACO gets the base stats. |
| [mauromaiodev/orna-item-quality](https://github.com/mauromaiodev/orna-item-quality) | Web app that reads a screenshot with Gemini. | None stated | States the formula compactly and tests it. We avoid a cloud LLM. |
| [Ethiraric/ornaguide-rs](https://github.com/Ethiraric/ornaguide-rs) | Rust client for the orna.guide API. | MIT | A reference if the app should ever call orna.guide. |

The release notes of [Orna Fight Tracker](https://github.com/Pokrzywnik/Orna-Fight-Tracker) 3.0 mention tracking of proofs and keys, undo of the last scan, and start and stop from the overlay. Its live assessment is in English only. The source states no licence, so we take ideas only.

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
- Our base stats come from YACO's data, and the app credits YACO. The MIT licence in OrnaCodex covers its code. We found no licence stated for the data.
- YACO has language files for English and for Chinese in two scripts. They hold the item names and a part of the labels on the item page. They do not have the words that the app recognizes a page by.
- Arisen variants are separate items and element prefixes are not, so the lookup drops element words in front of a name and no other word. The 55 words are those in Fight Tracker's `ItemMatcher.kt`.
- The catalogue and reference table are kept out of git and built by `tools/import_yaco.py` and `tools/yaco_reference.mjs`. Tests quote only single base values and lines of screen text.

## Capture and platform

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) is available from iOS 27.0. It "replaces ReplayKit for screen streaming and mirroring", and "a broadcast extension is no longer necessary".
- Apple documents [capture in the background](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios), and its sample also keeps an audio session. One project reports suspension despite the background mode ([LensLink #161](https://github.com/MyNamesEMurray/LensLink/pull/161)).
- The app declares only the `screen-capture` background mode and keeps no audio session, and capture keeps running while Orna is in front. It does without the sample's `com.apple.developer.screen-recording` entitlement, which a free Personal Team cannot provision.
- The person starts capture through the system picker, and there is no silent start. Frames arrive in a callback, so no recording file is needed. `minimumFrameInterval` is unavailable on iOS, so the app drops frames itself.
- Capture needs a physical device. A beta-era note says the framework does not build for the simulator ([Kavsoft](https://x.com/_Kavsoft/status/2070998684192677965)).
- How capture holds over a long session, and what happens when the phone locks, are untested.
- Poke Genie works in the same way for another game. It has a keyboard, and scans screenshots and recordings ([listing](https://apps.apple.com/se/app/poke-genie/id1143920524)).

The capture also sees notifications, the rename dialog and the keyboard. So the item name is taken from the body of the screen, the last valid scan is kept, and only a frame that parses as an item screen, with the name repeated under the picture, updates the result. Recordings and logs are replayed through the same code as the app (`Tracker`), and past misreadings are kept as tests.

## Capture by stops

The app reads the War page at each place where the player stops scrolling. Frames marked [idle](https://developer.apple.com/documentation/screencapturekit/scframestatus/idle) and [redrawn areas](https://developer.apple.com/documentation/screencapturekit/scstreamframeinfo/dirtyrects) are not enough to find a stop, since figures move while the list stands still. The app compares shrunken grey frames against a limit, as freezedetect does.

The signal to the player comes from an app in the background. A local notification is the documented route, with a [sound](https://developer.apple.com/documentation/usernotifications/unmutablenotificationcontent/sound) only if one is set. [AudioServicesPlayAlertSound](https://developer.apple.com/documentation/audiotoolbox/audioservicesplayalertsound(_:)) with [kSystemSoundID_Vibrate](https://developer.apple.com/documentation/audiotoolbox/ksystemsoundid_vibrate) vibrates the phone. Haptics are not counted on, since nothing documents them for a background app ([UIFeedbackGenerator](https://developer.apple.com/documentation/uikit/uifeedbackgenerator), [Core Haptics](https://developer.apple.com/documentation/corehaptics/chhapticengine/stoppedreason/applicationsuspended)). Tried on the phone on 2026-12-30, with a capture running and the game in front: `kSystemSoundID_Vibrate` was not felt and Core Haptics was refused, while the system sounds 1519, 1520 and 1521 were felt, 1521 the most. Those three numbers are not documented.

## Reading speed

A reading normally takes under half a second, and single ones take seconds or more than a minute.

- iOS 27 restricts background access to the Neural Engine behind an entitlement ([release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes), [entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.background-tasks.continued-processing.inference)) that is [not offered to a free account](https://developer.apple.com/help/account/reference/supported-capabilities-ios/). How a restricted Vision request behaves is not documented.
- On macOS the first `.accurate` reading compiles its models, which takes up to 100 seconds ([Snapzy 842](https://github.com/duongductrong/Snapzy/issues/842), [local-operator-ui 2725](https://github.com/damianvtran/local-operator-ui/pull/2725), [iphone-use 550](https://github.com/leeguooooo/iphone-use/pull/550)). Whether iOS does the same is not known.
- The processor can be chosen with [`setComputeDevice(_:for:)`](https://developer.apple.com/documentation/vision/vnrequest/setcomputedevice(_:for:)), Apple's way to [read in the background](https://developer.apple.com/videos/play/wwdc2019/234/). `.fast` [handles stylized type worse](https://developer.apple.com/documentation/vision/recognizing-text-in-images).

The app times its readings in the diagnostics log, and test settings change the processor, the priority and the frame handed to Vision. Which of these causes is at work on a given phone is not known.

## Diagnostics and sharing a log

The diagnostics are files in the folder `diagnostics` in the app's Documents, left out of backups, namely `log.txt`, `screen.txt`, pictures `frame-N.jpg` and crash and hang reports `report-*.json`. The keyboard keeps `keyboard-log.txt` in the shared folder, or in its own without Full Access. The text of the screen and the pictures are saved only when “Also save the text of the screen” is on.

Files are used because system logging does not give the app its log back. [Logger](https://developer.apple.com/documentation/os/logging) [keeps messages only in part](https://developer.apple.com/documentation/os/generating-log-messages-from-your-code) and [redacts strings](https://developer.apple.com/documentation/os/oslogprivacy), and on iOS [OSLogStore](https://developer.apple.com/documentation/oslog/oslogstore) reads only [the current process](https://developer.apple.com/documentation/oslog/oslogstore/scope/currentprocessidentifier). Whether a crashed run's messages and the keyboard's can be read back is not known.

Crash and hang reports come from [MetricKit](https://developer.apple.com/documentation/metrickit), from iOS 27 through [MetricManager](https://developer.apple.com/documentation/metrickit/metricmanager) as [DiagnosticReport](https://developer.apple.com/documentation/metrickit/diagnosticreport). Whether they reach a build installed from Xcode is not known. A user can also [send a crash report from the phone](https://developer.apple.com/documentation/xcode/diagnosing-issues-using-crash-reports-and-device-logs).

Ways to hand over a file:

- The share sheet ([ShareLink](https://developer.apple.com/documentation/swiftui/sharelink)) sends only what the app gives it, and a folder read [for uploading](https://developer.apple.com/documentation/foundation/nsfilecoordinator/readingoptions/foruploading) comes out as a zip.
- [UIFileSharingEnabled](https://developer.apple.com/documentation/bundleresources/information-property-list/uifilesharingenabled) shares the whole Documents folder, where the wars and lists also are.
- The [mail composer](https://developer.apple.com/documentation/messageui/mfmailcomposeviewcontroller) shows the developer the sender's address.
- [TestFlight](https://testflight.apple.com/) feedback takes [screenshots and comments](https://developer.apple.com/help/app-store-connect/test-a-beta-version/view-tester-feedback).
- A GitHub issue takes [text files up to 25 MB](https://docs.github.com/en/get-started/writing-on-github/working-with-advanced-formatting/attaching-files), readable by anyone in a public repository.

Other apps: [Signal](https://github.com/signalapp/Signal-iOS/blob/8bbac7867195482f5f91d51aa5f2d93d323adeda/Signal/Debugging/DebugLogs.swift#L372) (AGPL) zips its logs, warns that the upload [stays online for 30 days](https://github.com/signalapp/Signal-iOS/blob/8bbac7867195482f5f91d51aa5f2d93d323adeda/Signal/translations/en.lproj/Localizable.strings) and [scrubs lines as they are written](https://github.com/signalapp/Signal-iOS/blob/8bbac7867195482f5f91d51aa5f2d93d323adeda/SignalServiceKit/Debugging/ScrubbingLogFormatter.swift#L9). [Element X](https://github.com/element-hq/element-x-ios/blob/de931f543aa1b80bf00e5e6ff780af7939d247a0/ElementX/Sources/Services/BugReport/BugReportService.swift#L87) (AGPL) uploads from a report form with an ["Allow logs" switch](https://github.com/element-hq/element-x-ios/blob/de931f543aa1b80bf00e5e6ff780af7939d247a0/ElementX/Sources/Screens/BugReportScreen/BugReportScreenViewModel.swift#L38). [Pocket Casts](https://github.com/Automattic/pocket-casts-ios/blob/e3d163a1ccf920b16998713aee89c67dbdc8ce58/podcasts/LogsView.swift#L108) (MPL) and [WordPress](https://github.com/wordpress-mobile/WordPress-iOS/blob/4a9153e06d15a307aa272c286c1ff77e0d997e46/Modules/Sources/Support/UI/Application%20Logs/ActivityLogDetailView.swift#L34) (GPL) offer the file with ShareLink. [Pulse](https://github.com/kean/Pulse/blob/37b4702fced8a829d5af29a13f9e48666885ea52/Sources/PulseUI/Views/ShareStoreViewModel.swift#L109) (MIT, a library) exports to the share sheet and can [redact chosen fields](https://github.com/kean/Pulse/blob/37b4702fced8a829d5af29a13f9e48666885ea52/Sources/Pulse/NetworkLogger/NetworkLogger.swift#L81).

A keyboard must [work without full access and collect user activity only to improve the keyboard](https://developer.apple.com/app-store/review/guidelines/) (guideline 4.4.1). Ours logs when it is shown and what kind of text its bar shows. It records nothing that is typed, and no names. `screen.txt` and the pictures can hold other players' names, chat and notifications from other apps. The guidelines ask for consent when an app records user activity (2.5.14), and for the App Store label [data counts as collected when it leaves the phone and the developer can keep it](https://developer.apple.com/app-store/app-privacy-details/).

## Notices in the app

Apple advises against [alerts that only inform](https://developer.apple.com/design/human-interface-guidelines/alerts), against [telling by colour alone](https://developer.apple.com/design/human-interface-guidelines/accessibility) and against views that go away on a timer, and asks that [VoiceOver](https://developer.apple.com/design/human-interface-guidelines/voiceover) be [told of visible changes](https://developer.apple.com/documentation/accessibility/accessibilitynotification/announcement). Open libraries include [SwiftMessages](https://github.com/SwiftKickMobile/SwiftMessages), [swiftui-toasts](https://github.com/sunghyun-k/swiftui-toasts), [Drops](https://github.com/omaralbeik/Drops), [PopupView](https://github.com/exyte/PopupView), [AlertToast](https://github.com/elai950/AlertToast), [Popups](https://github.com/Mijick/Popups) and [SimpleToast](https://github.com/sanzaru/SimpleToast). We built our own, since it is one view and the app has no interface dependencies. A success goes away after about five seconds, against Apple's advice. A failure stays until closed, and nothing goes away while VoiceOver is on.

## Northern Forge's terms

From [the terms](https://playorna.com/terms) (read 2026-12-26).

- Section 7 allows refusing service for "Using third-party software to interface with the product for the purpose of automation" and for "Contributing to or performing the development of tools made to automate use of the Service". The app reads the screen and inserts a name when the person taps a key. We do not consider that automation, but the call is Northern Forge's.
- Section 13 (i) prohibits using the site "to spam, phish, pharm, pretext, spider, crawl, or scrape". So we do not crawl the codex on playorna.com. The community datasets were built by crawlers.
- Section 13 (d) prohibits infringing their intellectual property, which covers game art and the name.

## App Store name

Guideline 5.2.1 covers third-party trademarks in names, and forum threads report rejections of "X for [game]" titles ([thread 84709](https://developer.apple.com/forums/thread/84709)). Northern Forge publishes its own "The Codex: Official Orna Guide". The app was first called "Orna Goggles" and is now "Goggles of Minor Insight", with "Goggles" under its icon.

## Naming items

- Players put quality first, as in "193% Swansong" or "129% Icy Swansong". Fight Tracker copies "name quality%", as does a button in YACO. Poke Genie has presets, and players can write their own format ([announcement](https://x.com/pokegenieinfo/status/1045346864604880896)).
- In a handful of r/OrnaRPG posts, mostly from 2019 to 2022, most players put the quality in per cent in the name. Some add an emoji, and amities are named after what they do, as in "40% crit / bb1".
- The rename field takes 64 characters, and an emoji counts as two or more.
- We build the name from blocks, with presets and a live preview. The default template is `{quality}% {base}`, and `{element}` puts the element word back.

Where the stats allow a range of qualities, the player chooses what `{quality}` writes. Searched on 2026-12-30: Calcy IV's [listing](https://apps.apple.com/app/id1526882812) names blocks for IV and says nothing about choosing a value from a range, and we found no documentation of such a choice for it or for Poke Genie. *Unverified*, since neither app was tried. The default is the lowest value.

## Keyboard

The keyboard is our own. Orna accepts a third-party keyboard in its rename dialog. Without Full Access a keyboard has [no network and only reads the app's shared container](https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard), so it can show the latest scan and cannot write anything back. Ours records nothing that is typed; its own log holds no name.

Candidates were [KeyboardKit](https://github.com/KeyboardKit/KeyboardKit) (maintained, but closed source with paid features), [TastyImitationKeyboard](https://github.com/archagon/tasty-imitation-keyboard) (from iOS 8, unmaintained) and [Keymochi BaseKeyboard](https://github.com/Keymochi/BaseKeyboard) (not maintained as a framework). A closed-source dependency fits badly in an MIT repository that others should be able to build, and what we need is small. Apple gives no way to reuse the system keyboard's keys, and developers report a glass container around custom keyboards on iOS 26 and later (Apple's forums, threads 800971 and 800838).

It lacks word suggestions, swipe typing, an emoji layer and a landscape layout. Spelling is corrected with `UITextChecker`, which does not know which word is likely next.

### Touches

- One view takes every touch and looks up the nearest key, and types a held key when a second finger lands. The idea is from TastyImitationKeyboard's `ForwardingView.swift`, whose header says all rights reserved, so no code is used.
- System edge gestures can delay keys at the left edge (Apple's forums, thread 654645). The keyboard defers them, a fix Apple has not confirmed.
- Gaps between keys took no touches until the key area got a grey tint at 2 % alpha. LocalFlow's pull request 35 reports the same, and Apple has not confirmed the cause.
- The iPhone's keyboard resizes each key's target by how likely the letter is (Gunawardana, Paek and Meek, "Usability Guided Key-Target Resizing for Soft Keyboards", 2010). Unlimited resizing was worse than fixed targets on some of their test sets.
- The offset between aimed and reported point differs between people, and a model per person cuts errors (Weir et al., "A User-Specific Machine Learning Approach for Improving Touch Accuracy on Mobile Devices", 2012, and arXiv 2410.02264, 2024).

We therefore take the nearest key, use no letter probabilities and let the player calibrate an offset for each key by typing a known text, or set a fixed lift. Touches far from their key's median are left out.

### An empty keyboard after a screenshot

On iOS 27.3 the keyboard's area can stay empty when the field is tapped after a screenshot, and be whole again after the next one. The system's own keyboard does not do it. Testers of another keyboard, [EFKey](https://feedback.efkey.app/r/B1554), report the same on iOS 27.3, one of them also [with SwiftKey](https://feedback.efkey.app/r/B1193), and its developer's answer is that a keyboard cannot fix it. We found no published workaround and nothing in Apple's release notes up to the iOS 27.4 beta.

Our logs and the system's show the keyboard's process alive and its view whole and in a window. At the tap after the screenshot the host releases the controller it still holds and asks for no new one. We infer from two occurrences that this leaves the area empty.

We first tried to close the keyboard with [`dismissKeyboard()`](https://developer.apple.com/documentation/uikit/uiinputviewcontroller/dismisskeyboard()) when its host came back. It did not help and was taken out. Now “Restart a stuck keyboard (test)” under Diagnostics, off by default, lets a keyboard that has begun to close and is not done after 1.5 seconds end its own process, so that a new one can start. Whether that helps is not known. Closing the keyboard and tapping the field again brings it back.

## Player record

The app pairs each value with the label on the same line. An earlier Scriptable shortcut took the numbers in reading order, which shifts the values when one is misread. The app can import that shortcut's file. The leaderboard lists other players and is not read.

[The Ultimate Orna User Interface Guide](https://ornalegends.com/home/the-ultimate-orna-ui-guide) (Shabbash, 6 September 2020) says that the regional board "filters players into a 10 x 10 lat/long grid" by the region of the origin town, which can be changed once every seven days. The app assumes that the squares start at whole tens of degrees and tells the player so. It saves where the phone is, which differs from the origin town when the player travels, since the origin town is not on this screen.

## Kingdom wars

[Picsew](https://apps.apple.com/us/app/id1208145167) and [Scrollie](https://apps.apple.com/us/app/id6757146579) make one long screenshot from a recording of any app, which gives a picture of a war and no data. Kingdoms keep their own records, for instance a web page titled “Orna War Tracker” that holds one JSON object with members, wars and one row for each battle. The table the app shares has the columns of those rows, and the app takes the spelling of names from that page.

### Joining a scrolled list into one picture

`tools/stitch_war.swift` makes one picture of each war list from a recording. It runs on a computer and is not part of the app.

Besides Picsew and Scrollie, [Tailor](https://apps.apple.com/us/app/id1494098739) makes long screenshots on the phone. Open projects are [stitch-it](https://github.com/edend10/stitch-it) (no licence stated) and [LongImageStitcher](https://github.com/Haibo-Zhou/LongImageStitcher) (no licence stated), which use OpenCV's stitcher, [seamshot](https://github.com/jaeheeMin/seamshot) (no licence stated), which matches rows, and [PinTool](https://github.com/jayson-sheyue/PinTool) (MIT), which compares the columns that change.

Apple's [image registration request](https://developer.apple.com/documentation/vision/vntranslationalimageregistrationrequest) gives a wrong distance with full confidence for frames that hardly overlap, so the joining is our own.

- Still frames are picked with ffmpeg's [freezedetect](https://ffmpeg.org/ffmpeg-filters.html#freezedetect) at 0.003 and 0.25 seconds, since the moving characters make its usual limit miss stops. `tools/measure_stills.py` repeats the measurement.
- Frames are joined by the text lines that both hold, so the tool notices when a stretch of the list is missing and does not guess. The pixels only correct the distance, and the seam goes where the frames differ least, as in seamshot.
- The Attack and Defense lists look alike and are told apart by their heading. Lines above the tabs are compared only with each other.
- A recording made in HDR converts to half the light, which a fixed factor measured on one phone corrects.

## Kingdom raid count

We found no tool that counts what a player spends on kingdom raids. [orna-raid-resource-bot](https://github.com/jkerry/orna-raid-resource-bot) plans a kingdom's budget, which is something else. A [kingdom summons a raid by spending kingdom orns](https://ornarpg.fandom.com/wiki/Raids).

The rule rests on sixteen starts of the player's own, one start by another player and 23 holds that were let go, in sixteen recordings. In two of them no raid is started:

- The cost page is headed "Kingdom Raid" and shows the name, the cost before "orns" and START RAID.
- A start is the same raid's page with "Started:" or HOLD TO BATTLE, read within 10 s of the cost page.
- The pages alone do not tell who started the raid, so START RAID must also have been seen orange ([#140](https://github.com/krissen/goggles-of-minor-insight/issues/140)). The one recorded start by another player, while the raid's page was open, had no orange in any look, in the recording or on the phone. The colour of the whole button does not tell a hold, since a berserk raid's button is red, but orange that fills it from the left does.
- START RAID fills with orange from the left while it is held. All sixteen of the player's own starts had it, the berserk one too. The orange lasted about 0.8 s without a break, came back more weakly after the page's jump, began at most 5 s before the started page and was gone at least 1.1 s before it. So the orange counts from 6 s before the cost page was last read.
- Holds that were let go reached 0.36 to 0.95 of the button, too near a full one to tell them apart, so the app goes by orange seen and not by how far. A raid that another player starts within a few seconds after such a hold is therefore counted. At rest the button's orange edge measures up to 0.18, and 0.2 counts as orange. HOLD TO BATTLE fills too, but is wider.
- A hold can be over before the page is read: with readings of 2.5 s, about four of the first eleven starts would have been missed by looks that begin when the page has been read. So the app looks at every new frame, ten times a second at most, and asks afterwards.
- The button moves when the raid's options are opened, so the orange counts wherever in the lower part of the screen the button stands. When only the places where START RAID had been read counted, no start was lost with readings up to 2.5 s, 2 of 201 were with 4 s and 14 of 98 with 8 s. Outside the raid pages, some fights and the Control Centre had such orange, and eighteen recordings of wars and items had none.
- A raid is counted without orange when the app did not look for 0.7 s or more, since a whole hold fits in that time, and the log says so. The game's pages send new frames all the time: the recordings never go longer than 0.1 s without one.
- The page also jumps when the hold is complete. It looks like a fault in the game, and nothing rests on it.
- Names are compared without "(BERSERK)", which can differ between the two pages.
- The cost is the grouped digits that most reads give. The coin in front reads as a sign, as a digit or not at all. On a phone it read as a 9 in most looks at a page that cost 650 orns, so 9 650 is left out when a read with a sign for the coin gave 650. A digit cannot simply be dropped: many reads of prices from 1 000 up have no coin in their text. So the phone first asks Vision for [the box of the word](https://developer.apple.com/documentation/vision/vnrecognizedtext/boundingbox(for:)): a lone digit that stands where the coin does, right after "Costs:", is the coin (`CostLine`, measured with `tools/measure_cost.swift`). A counted cost of four digits with no sign in any look is noted in the log.
- A cost page is not followed past the list of raids: a started page seen after the list is not counted for it. One seen before the list counts also when it is read after it (a kept stop). A scrolled list cannot be recognised.
- The started page can last only 1.4 s, so the app must read faster while a start is awaited.
- A lobby counts nothing. The game does not show whether two players share the cost.
- In every recorded start the top of the page vanished for about a second. Starts without that are reported but not recorded, so nothing rests on it.

The rule is `RaidReader` in `Sources/GogglesCore`, and the orange is measured by `RaidHold`. `tools/measure_raid.swift` (with `--holds` for the orange in each look) and `tools/raid_rules.py` give the figures, `testOnlyAStartWithAHoldCounts` tries the rule on them at several paces of reading and looking, and `tools/replay/record.py RECORDING` plays a new recording to the app and prints what the log says of each start.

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
