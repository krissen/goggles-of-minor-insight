# Contributing

Changes are welcome, whether they fix a wrong assessment, add a language to the keyboard or improve the reading of the screen. This page says how the repository is organized and what a pull request needs.

## Branches

- `dev` is where development happens. Branch from it, and open your pull request against it. It is the default branch on GitHub.
- `main` holds the releases. The maintainer merges `dev` into it when a release is cut, and nothing else goes there.

Name your branch after what it does, for example `fix/ring-without-slots` or `feat/keyboard-french`.

## Setting up

The README lists the [requirements](README.md#requirements), and [docs/developer/building.md](docs/developer/building.md) describes the build step by step. In short you need a Mac with Xcode 27 and XcodeGen. You also need an iPhone on iOS 27, because the screen capture does not build for the simulator.

The parts that do not touch the screen live in the Swift package `GogglesCore` and can be worked on without a phone:

```sh
swift test
```

The item catalog is not in the repository. Without it the package builds and the tests that need it are skipped, so fetch it as `docs/developer/building.md` describes before you change anything in the assessment.

A workflow on GitHub runs `swift test` on every pull request. It has no catalog, so the tests in `OwnCatalogTests.swift` check the assessment there on invented items.

## What goes where

- `Sources/GogglesCore` holds the assessment: reading an item screen from recognized text, the formulas, the name template and the touch model. Everything here has tests, and a change here should come with one.
- `App` is the iOS app: the screen capture, the notifications and the settings.
- `Keyboard` is the keyboard extension. The app also builds the keyboard's view controller, which the calibration uses, so a change there reaches both. `Shared` holds what the app and the keyboard both read, such as the settings.
- `tools` holds the scripts that build the catalog, the reference table and the icon, and one that reads text from a screenshot as the app does. A script made to measure or generate something belongs here and has a line at its top on how to run it. Every tool answers `-h` and `--help` and refuses an option it does not know, which `tools/test_help.sh` checks; a new tool does both. `ruff check tools` runs in CI with the version named in `.github/workflows/test.yml`. `python3 -I tools/check_links.py` checks that the relative links in the Markdown files resolve; run it after moving a page or a heading. `tools/post_merge_cleanup.sh` and `tools/cleanup_sweep.sh` clean up after a merge (see `docs/developer/building.md`). `tools/upload_testflight.sh` uploads the release archive to TestFlight (see the same page). `tools/stitch_war.swift` joins a screen recording of the war page into one picture of each list; `tools/measure_stills.py` and `tools/measure_frames.swift` measure what its limits and choices rest on. `tools/measure_raid.swift` says frame by frame what a recording of a kingdom raid being started shows, and `tools/raid_states.py` folds its rows into the states of the screen. `tools/raid_rules.py` tries rules for counting a start on them, and `tools/raid_fixtures.py` cuts the test fixtures of the rule from them. `tools/raid_mock.swift` draws the variants of the page and the notice of the raid count in one picture, to choose from before they are built.
- The texts the player reads are in `App/Localizable.xcstrings` and `Keyboard/Localizable.xcstrings`, with English in the code as the key. A text in the keyboard's file needs an entry in both, since the app builds that file too. The texts of notifications are made in `GogglesCore` and looked up in the app's catalog. After adding or changing a text, run `python3 -I tools/check_strings.py`: it lists literals with no entry and entries without Swedish.
- How a page is put together, and which role a button has, is in `docs/developer/style.md`. `tools/check_style.sh` fails when a page styles a button itself.
- Every new action writes a line to the diagnostics log, so that a test on a phone can be confirmed from the log. `python3 -I tools/check_log.py` checks this wherever the app saves, removes, shares, starts or stops something, or catches an error. The comment at the head of the tool says what the check cannot see.
- `docs/developer/prior-art.md` records what was looked at before something was built, and why it was built the way it was. Add to it when you bring in an idea from another project or a paper.

## What must stay out

- The catalog and the reference table are third-party data. They are generated on your own machine and are ignored by git. Do not commit them. A test may quote the few lines of screen text and the base values it needs, and nothing more.
- Screenshots, recordings and logs from the game hold game art and stay in `local/`, which is ignored by git. The icon is our own drawing. If a bug report needs a picture, crop it to the text.
- The app reads the screen and types a name when the player taps a key. It does not tap, swipe or act in the game, and changes that would make it play the game are not accepted.
- The keyboard sends nothing over the network, and it works without Full Access. A feature that needs Full Access must be off unless the player turns it on.

## Commits and pull requests

Commit messages are in English and follow [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) with a scope: `fix(catalog): accept a rating inside the range`. One commit holds one change.

A pull request should say what it changes and why, how you tested it, and what you could not test. Changes to the assessment need a test that fails without the change. Changes to the keyboard or the capture can only be tried on a phone, so say which phone and iOS version you used.

The most useful report of a wrong assessment holds the item's name, its level, the stats on screen and the quality you expected. Say also where the expected quality comes from, for example the game's own rating.

## Settings

Players differ, so a new behaviour that not everyone will want gets a setting whose default suits most players. Keyboard settings go on the keyboard's own page in the app.

## Licence

The project is under the MIT licence. By contributing you agree that your contribution is under the same licence.
