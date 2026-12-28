# Replaying a capture on a Mac

`tools/replay/run.py` plays a scenario to the app's own `FrameSink` and prints, with seconds from the start, what the player would have been told (`TOLD`), what the diagnostics log got (`log`), what was saved (`SAVED`) and what each reading saw (`read`). A scenario states what has to appear and what must not, and the run exits with 1 when it does not hold.

    tools/replay/run.py                          # every scenario in tools/replay/scenarios
    tools/replay/run.py local/replay/war.scn     # one of your own
    tools/replay/run.py --source DIR SCENARIO    # the app and GogglesCore of another checkout, such as an export of an older commit

It needs `Sources/GogglesCore/Resources/items.json` and, for recordings, `ffmpeg`. It takes real time: a scenario of 20 s takes 20 s. The first recognition of a picture on a Mac can take minutes and is done before the clock starts.

## How it is the app's code

The script copies `FrameSink` out of `App/GogglesApp.swift` as it is and builds it with GogglesCore into a command line program under `local/replay/`. Three things are changed in the copy: it does not declare `SCStreamOutput`, a frame is handed to it by `deliver(_:)`, and each log line is printed as it is written. `tools/replay/Shim.swift` stands in for notifications, the stores (held in memory), background time and text recognition. A change to `FrameSink` that the stand-ins do not cover fails the build and says what is missing. The log is written to a temporary home folder, never to your Documents.

## Scenarios

One directive per line, `#` for comments. Times are seconds from the start of the capture.

| Line | Meaning |
|---|---|
| `screen NAME ocr=MS` | A screen written as text; reading it takes MS, as measured on the phone. The rows that follow belong to it. |
| `X Y LIGHT TEXT` | A line of text: its middle from the left and from the top as parts of the picture, and its lightness, 0 to 1. |
| `picture NAME PATH ocr=MS` | A picture, read by Vision on the Mac, answered after MS. |
| `at T NAME` | The system sends one frame of the screen, as it does when a page changes and then stands still. |
| `moving T U NAME` | A frame every half second from T to U: a page on which something moves. |
| `frames T FOLDER FPS ocr=MS` | The pictures of a folder as a recording: `ffmpeg -i rec.mp4 -vf fps=10 -q:v 2 local/replay/name/%04d.jpg` |
| `screenshots T NAME...` | The screens chosen as screenshots. |
| `expect FROM TO TEXT` | A printed line between FROM and TO holds TEXT. TO may be `end`. |
| `never FROM TO TEXT` | No such line does. |
| `end T` | The capture is stopped. |

Committed scenarios are written as text with invented names. Recordings and pictures of the game stay under `local/`.

## What it does not reach

`Capture` (starting and stopping, the picker, the notices about chosen screenshots), the notices shown inside the app and every page are not run. A notice is printed whole, so a banner that cuts it is not seen. Recognition is the Mac's, not the phone's, and a screen written as text has no frame lines. The stop detector sees the drawn or recorded pictures, not the phone's own frames.

## Prior art

Apple's test tooling for this is XCUITest, which drives a simulator or a device and replays interface actions, not a stream of captured frames ([WWDC25, record, replay and review](https://developer.apple.com/videos/play/wwdc2025/344/)). Tools such as [Testa](https://mcpservers.org/servers/valewnrt/testa) drive a simulator with text recognition. A search on 2026-12-28 found nothing that plays recorded frames to an app's own capture code. The usual design is a frame source and a recogniser behind protocols, with the logic in a package that `swift test` reaches; a Swift package cannot import an app target. This tool gets the same reach without moving code, at the price of building from a copy of the source. Snapshot testing of values as text, as in [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing), is what `expect` and `never` do in a smaller form.
