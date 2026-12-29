#!/bin/sh
# Prints what the share sheet offers for each way of handing a thing to a ShareLink, and whether a tap gesture
# beside one leaves the sheet as it was. Run from anywhere: tools/share_probe.sh. Needs XcodeGen and a simulator
# runtime; makes a simulator of its own and deletes it afterwards. A simulator older than the phone's iOS may
# offer other things than the phone does: on iOS 26.2 a FileRepresentation offered Save Image, on a phone with
# iOS 27 it did not. To try another way of sharing, add a case to Page and its name to the test.
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -e
dir=$(mktemp -d)
id=$(xcrun simctl create share-probe "iPhone 17")
trap 'xcrun simctl delete "$id"; rm -rf "$dir"' EXIT
mkdir "$dir/App" "$dir/UITests"
cat > "$dir/project.yml" <<'EOF'
name: ShareProbe
options:
  bundleIdPrefix: probe.local
  deploymentTarget: {iOS: "26.0"}
targets:
  ShareProbe:
    type: application
    platform: iOS
    sources: [App]
    info:
      path: Info.plist
      properties:
        UILaunchScreen: {}
        NSPhotoLibraryAddUsageDescription: probe
    settings: {base: {SWIFT_VERSION: "5.0"}}
  UITests:
    type: bundle.ui-testing
    platform: iOS
    sources: [UITests]
    dependencies: [{target: ShareProbe}]
    settings: {base: {GENERATE_INFOPLIST_FILE: YES, SWIFT_VERSION: "5.0"}}
schemes:
  ShareProbe:
    build: {targets: {ShareProbe: all, UITests: [test]}}
    test: {targets: [UITests]}
EOF
cat > "$dir/App/Probe.swift" <<'EOF'
import SwiftUI
import UniformTypeIdentifiers

/// One ShareLink for each way of handing the thing over, chosen by the launch argument.
@main
struct ShareProbe: App {
    var body: some Scene { WindowGroup { Page() } }
}

struct AsFile: Transferable {
    let file: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { SentTransferredFile($0.file) }
    }
}
struct AsURL: Transferable {
    let file: URL
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { (shared: AsURL) -> URL in shared.file }
    }
}
struct AsData: Transferable {
    let file: URL
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try Data(contentsOf: $0.file) }
            .suggestedFileName { $0.file.lastPathComponent }
    }
}
struct AsText: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { (shared: AsText) -> String in shared.text }
    }
}

struct Page: View {
    let file: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("War 2026-12-28 Foe.png")
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 440, height: 600)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 440, height: 600))
        }
        try! picture.pngData()!.write(to: url)
        return url
    }()
    let table = "\"date\",\"kingdom\"\n\"2026-12-28\",\"Foe\"\n"
    func note(_ line: String) {
        let log = URL.documentsDirectory.appendingPathComponent("taps.txt")
        let old = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        try? (old + line + "\n").write(to: log, atomically: true, encoding: .utf8)
    }
    var preview: SharePreview<Image, Never> { SharePreview("A – B", image: Image(uiImage: UIImage(contentsOfFile: file.path)!)) }

    var body: some View {
        switch ProcessInfo.processInfo.environment["CASE"] ?? "" {
        case "file": ShareLink(item: AsFile(file: file), preview: preview) { Text("share") }
        case "proxy": ShareLink(item: AsURL(file: file), preview: preview) { Text("share") }
        case "data": ShareLink(item: AsData(file: file), preview: preview) { Text("share") }
        case "text": ShareLink(item: table) { Text("share") }
        case "textproxy": ShareLink(item: AsText(text: table), preview: SharePreview("A – B")) { Text("share") }
        // As on the War page: a row of a list, a styled button, and a gesture that notes the tap.
        case "tap": List { ShareLink(item: file, preview: preview) { Text("share") }.buttonStyle(.borderedProminent).simultaneousGesture(TapGesture().onEnded { note("picture") }) }
        case "texttap": List { ShareLink(item: table) { Text("share") }.buttonStyle(.bordered).simultaneousGesture(TapGesture().onEnded { note("table") }) }
        default: ShareLink(item: file, preview: preview) { Text("share") }
        }
    }
}
EOF
cat > "$dir/UITests/ProbeTests.swift" <<'EOF'
import XCTest

/// Opens the share sheet of each case and prints what it offers.
final class ProbeTests: XCTestCase {
    @MainActor func testSheets() {
        for name in ["url", "file", "proxy", "data", "text", "textproxy", "tap", "texttap"] {
            let app = XCUIApplication()
            app.launchEnvironment["CASE"] = name
            app.launch()
            app.buttons["share"].tap()
            _ = app.otherElements["ActivityListView"].waitForExistence(timeout: 20)
            sleep(3)
            for _ in 0..<2 { app.otherElements["ActivityListView"].swipeUp(); sleep(2) }
            let sheet = app.otherElements["ActivityListView"]
            var offered: [String] = []
            for query in [sheet.cells, sheet.buttons, sheet.staticTexts] {
                offered += query.allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }
            }
            print("PROBE \(name): \(sheet.exists ? Array(Set(offered)).sorted().joined(separator: " | ") : "no sheet")")
            app.terminate()
        }
    }
}
EOF
cd "$dir"
xcodegen generate >/dev/null
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b >/dev/null
xcodebuild test -project ShareProbe.xcodeproj -scheme ShareProbe -destination "platform=iOS Simulator,id=$id" \
    -derivedDataPath "$dir/dd" >test.log 2>&1 || { tail -30 test.log; exit 1; }
grep PROBE test.log
echo "Lines from the tap gestures:"
cat "$(xcrun simctl get_app_container "$id" probe.local.ShareProbe data)/Documents/taps.txt"
