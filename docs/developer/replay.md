# Replaying a capture on a Mac

`tools/replay/run.py` plays a scenario to the app's own `FrameSink` and prints, with seconds from the start, what the player would have been told (`TOLD`), what the diagnostics log got (`log`), what was saved (`SAVED` for wars, `KEPT` for scans on a list, `RANK` for the player record, `RAID` for every raid counted so far), what the rows of Start would say when that changes (`ROW`) and what each reading saw (`read`). A scenario states what has to appear and what must not, and the run exits with 1 when one does not hold.

    tools/replay/run.py                          # every scenario in tools/replay/scenarios
    tools/replay/run.py --list                   # what each scenario guards
    tools/replay/run.py local/replay/war.scn     # one of your own
    tools/replay/run.py --source DIR SCENARIO    # the app and GogglesCore of another checkout, such as an export of an older commit

It needs `Sources/GogglesCore/Resources/items.json` and, for recordings, `ffmpeg`. It takes real time: a scenario of 20 s takes 20 s. A run mostly waits, so `run.py` plays 16 at once (`--jobs N` changes that, `--jobs 1` plays one at a time and prints each line as it comes). The output stands scenario by scenario in the same order whatever N is, and the last line gives the time the scenarios took, what they would have taken one after another and the CPU time. On 2027-01-01, the 86 scenarios then there (3306 s of capture) took 939 s with 4 at once, 497 s with 8, 271 s with 16 and 208 s with 32 on an M2 with 8 cores, with 75 to 88 s of CPU, and all passed at every N. Playing many at once can move what hangs on a margin of 0.1 s, such as whether a stop gets its receipt before or after the first reading ends (seen once at 16 and once at 32); the default is 16. Each run gets a program name of its own, since the app's settings are kept by that name and not under the temporary home folder; runs that share a name read each other's notices. The first recognition of a picture on a Mac can take minutes and is done before the clock starts.

## How it is the app's code

The script copies `FrameSink` out of `App/GogglesApp.swift` as it is and builds it with GogglesCore into a command line program under `local/replay/`. Three things are changed in the copy: it does not declare `SCStreamOutput`, a frame is handed to it by `deliver(_:)`, and each log line is printed as it is written. `tools/replay/Shim.swift` stands in for notifications, the stores (held in memory), background time and text recognition. A change to `FrameSink` that the stand-ins do not cover fails the build and says what is missing. The log is written to a temporary home folder, never to your Documents.

## Scenarios

One directive per line, `#` for comments. Times are seconds from the start of the capture.

| Line | Meaning |
|---|---|
| `screen NAME ocr=MS` | A screen written as text; reading it takes MS, as measured on the phone. The rows that follow belong to it. `height=H` makes it H pixels tall instead of 2622, for a whole page in one picture. |
| `X Y LIGHT TEXT` | A line of text: its middle from the left and from the top as parts of the picture, and its lightness, 0 to 1. |
| `picture NAME PATH ocr=MS` | A picture, read by Vision on the Mac, answered after MS. |
| `at T NAME` | The system sends one frame of the screen, as it does when a page changes and then stands still. |
| `moving T U NAME` | A frame every half second from T to U: a page on which something moves. |
| `frames T FOLDER FPS ocr=MS` | The pictures of a folder as a recording: `ffmpeg -i rec.mp4 -vf fps=10 -q:v 2 local/replay/name/%04d.jpg` |
| `front T on` / `off` | The app itself comes in front, or the game does. A build that does not ask says so and reads on. |
| `freeze T SECONDS` | The app stands still where it reads from T: what was to happen meanwhile happens after. |
| `took T MS MS ...` | The readings that begin after T take so many milliseconds, one after another, whatever their screens say. |
| `line Y` | A frame line of the War page under the screen it follows, from the top: it ends a list. |
| `plain` | The screen is black under its rows. Use it for a page that is scrolled, since the background of the others would stand still. |
| `like NAME` | The screen is drawn on the background of the screen NAME: the same page, as the stop detector sees it. |
| `start Y PART` | A raid's START RAID under the rows of the screen before, with PART of it (0 to 1) filled with orange from the left, as while it is held |
| `button X Y LIGHT` | A filled rectangle under the rows of the screen before, 0.4 of the width: a tab's button, 0.31 when chosen and 0.137 when not |
| `screenshots T NAME...` | The screens chosen as screenshots. |
| `expect FROM TO TEXT` | A printed line between FROM and TO holds TEXT. TO may be `end`. |
| `never FROM TO TEXT` | No such line does. |
| `once FROM TO TEXT` | Exactly one does. |
| `receipts` | No kept stop gets two receipts, and none comes late in a clump. |
| `wishlist JSON` | A list the player has, on one line, as the app's list files are written. |
| `wars PATH` | The wars the player has at the start: a `wars.json` of the app's, such as the one in a folder of diagnostics. |
| `setting KEY VALUE` | A setting of the app, such as `stopSignal vibration`. |
| `day T DATE` | The day given for screenshots that had none, `none` to give none. |
| `end T` | The capture is stopped. |

Committed scenarios are written as text with invented names. Recordings and pictures of the game stay under `local/`.

## A screen recording

`tools/replay/record.py REC.mp4 ...` plays a recording as it stands: `ffmpeg` cuts it into 10 frames a second (the rate the app looks for stops at), in the colours of SDR also when the recording is HDR, the app's own stop detector picks the stills, and every frame is read once by Vision on the Mac before the clock starts, so that a second run reads nothing and no reading stalls in the run. Each reading is then answered after `--ocr` milliseconds, 400 by default. It prints what was told, what was kept and saved (with the number of pairs in each list) and the log lines about stops and the war; the whole output is in `local/replay/rec/NAME-10fps-400ms.out`. `--again FROM-TO` then looks once more at those seconds, after 30 s without frames, which is long enough for the app to call the look before over: `--again 0-11` after a war is read shows what a player is told who looks at one list only. Several recordings that have all their readings are played at once (4 unless `--jobs` says otherwise), and the others one at a time before them. Which frames the stop detector picks depends on when they arrive, so two runs of one recording can differ in a misread letter or in a line of `SAVED`, also with `--jobs 1`. Everything it makes stays under `local/replay/`, since recordings show other players' names. `--wars local/diag-DATE-NAME/wars.json` starts it with the wars a player had; a war against the same kingdom is taken for the same one within three days of its last reading, so an older file begins a new war. A run takes the recording's length and 30 s for each look.

A file `REC.NAME.scn` beside `REC.mp4` has lines to add to its scenario: what to expect, `wars` for the wars saved before, screens that came after the recording. Each such file is a run of its own, and `record.py` without recordings plays all that have one. They name real players, so they stay in `local/`. `local/war/war-2027-01-01-1439.mov` has three: `empty` with no war saved, `before` with the war as it was read earlier that day, and `phone` with the times that the phone's readings took.

## From a phone log to a scenario

The rule, for whoever fixes it: a fault the owner finds becomes a scenario that fails before it is fixed.

1. Put the diagnostics in `local/diag-DATE-NAME/`, from the zip of **Share the debug log** on the Diagnostics page or over a cable with `xcrun devicectl device copy from` (the folder `Documents/diagnostics`): `log.txt` says what the app did and when, `screen.txt` what each reading saw and how long it took (both need diagnostics and saved screen text on).
2. Find the fault's time in `log.txt`, and the readings around it in `screen.txt`. Note for each screen the `ocr N ms` and whether it was a stop.
3. Write one `screen` per page that matters, with `ocr=` from the log. Take the words from `screen.txt`, and replace every player and kingdom name with an invented one. `screen.txt` has no positions: take them from a saved `frame-N.jpg` or a recording (middle of each text as parts of width and height), or from a scenario of the same page. A War page needs two "VS" or its heading, names left of 0.4 and right of 0.6, and `line` where a list ends. For an item screen, `tools/replay/from_log.py local/diag-DATE-NAME/screen.txt HH:MM:SS HH:MM:SS` writes the screens and their times of that span; add `end` and the expectations.
4. Put the screens on the clock with `at`, `moving` (the page animates) or `front`. A still page sends one frame.
5. Say what the player should have got with `expect`, `once`, `never` or `receipts`. Make the first line of the file one sentence on what it guards.
6. Run it against the build that had the fault: it has to fail for the reason the owner saw, not for another. Read the transcript, not only the verdict. Then fix, and run it again.

Where the words alone do not show the fault (lightness, a banner's place, a frame line), use the pictures themselves with `picture` or `frames` in a scenario kept under `local/replay/`, and commit a text one once the cause is known.

## What it does not reach

`Capture` (starting and stopping, the picker, the notices about chosen screenshots), the notices shown inside the app and every page are not run. A notification is printed whole, so a banner that cuts it is not seen. Recognition is the Mac's, not the phone's, and a screen written as text has no frame lines. The stop detector sees the drawn or recorded pictures, not the phone's own frames.

## Prior art

Apple's test tooling for this is XCUITest, which drives a simulator or a device and replays interface actions, not a stream of captured frames ([WWDC25, record, replay and review](https://developer.apple.com/videos/play/wwdc2025/344/)). Tools such as [Testa](https://mcpservers.org/servers/valewnrt/testa) drive a simulator with text recognition. A search on 2026-12-28 found nothing that plays recorded frames to an app's own capture code. The usual design is a frame source and a recogniser behind protocols, with the logic in a package that `swift test` reaches; a Swift package cannot import an app target. This tool gets the same reach without moving code, at the price of building from a copy of the source. Snapshot testing of values as text, as in [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing), is what `expect` and `never` do in a smaller form.

## What recognition costs, and what the top of a frame tells

`tools/measure_top.swift` times Vision on whole frames against their top third and fifth at both levels; how to run it is at the head of the file. `tools/classify_screens.py SCREEN.TXT ...` takes the app's saved screen texts and says how many screens of each kind the top lines still tell. On the Mac (M2, 2026-12-28) an accurate reading of a whole frame took about 110 ms, of its top third 75 to 90 ms; the phone's live readings had a median of about 400 ms. A scrolled item screen has no heading, so a gate on the top of the frame must not apply while an item is being followed.

Before `RaidReader` is made stricter, `tools/raid_variants.py` measures what it costs: it patches a copy of the package per variant, reads the recordings' texts at 0.5, 2.5, 4 and 8 s a reading over twenty phases, and prints the recorded starts still found beside the two made-up cases that go wrong at a slow pace.
