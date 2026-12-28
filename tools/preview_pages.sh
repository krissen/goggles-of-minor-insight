#!/bin/bash
# Screenshots of the app's pages in the simulator, in both looks: tools/preview_pages.sh [output folder]
# The capture does not build for the simulator, so a stand-in takes its place; everything drawn is the app's own code.
# TEXT_SIZE=extra-extra-extra-large renders with that text size of the phone (see xcrun simctl ui).
# APP_LANGUAGE=sv renders in that language (default en).
# The pictures are named <look>-<page>.png. Needs xcodegen and an iOS simulator runtime.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$root/build/preview}
work=$(mktemp -d)
device=""
trap 'rm -rf "$work"; [ -z "$device" ] || xcrun simctl delete "$device"' EXIT
mkdir -p "$out" "$work/Sources"

cp -R "$root/App/Fonts" "$root/App/Assets.xcassets" "$root"/App/*.xcstrings "$work/Sources/"
# Every page of the app, so that a new file needs no change here. GogglesApp.swift is cut down below.
find "$root/App" -maxdepth 1 -name '*.swift' ! -name GogglesApp.swift -exec cp {} "$work/Sources/" \;
cp "$root"/Shared/*.swift "$root/Keyboard/KeyboardViewController.swift" \
   "$root"/Sources/GogglesCore/{Typing,TouchModel}.swift "$work/Sources/"
# The app's first page and template page, without the capture that follows them in the file.
sed -e '/^import AudioToolbox$/d' -e '/^import Vision$/d' -e '/ScreenCaptureKit$/d' -e 's/^@main$//' -e 's/read(screenshots: chosen)/read(screenshots: chosen as [Any])/' -e '/^final class Capture:/,$d' "$root/App/GogglesApp.swift" |
    sed '$ { /^@MainActor$/d; }' > "$work/Sources/GogglesApp.swift"
cat > "$work/Sources/Stand.swift" <<'SWIFT'
import GogglesCore
import SwiftUI

@MainActor final class Capture: ObservableObject {
    static let noCatalog = ""
    var status = String(localized: "Idle"), lastItem = "–", notifications = "", notificationsAllowed = true, seen = "Dokkalfar Sword | Att: 329 (+316) Mag: 0"
    var lastScan: Scan?
    var isCapturing = false
    var failed = false
    var frames = 42, banners = 0
    @Published var rank = RankStore.update { _ = $0.importCSV("2026-10-01;7000;300;1200\n2026-11-01;5200;210;1100\n2026-12-01;2516;122;1196") }
    // Invented kingdoms and players: the top of a finished war with three pairs of its Attack list, and two of its Defense list.
    @Published var wars = WarStore.update { log in
        guard log.wars.isEmpty else { return }
        log.read([
            (0.24, 0.13, 0.95, "KINGDOM WAR"), (0.52, 0.22, 1, "VS"), (0.27, 0.245, 1, "NORTHREACH"), (0.75, 0.245, 1, "SOUTHMARCH"),
            (0.5, 0.42, 1, "DEFEAT"), (0.28, 0.58, 1, "Attack"), (0.72, 0.58, 1, "Defense"), (0.22, 0.64, 0.95, "NORTHREACH"),
            (0.2, 0.71, 0.24, "Alder"), (0.7, 0.71, 0.85, "Birch the Tall"), (0.4, 0.73, 0.84, "REPLAY"),
            (0.2, 0.79, 0.9, "Cedar"), (0.7, 0.79, 0.9, "Dogwood"), (0.2, 0.87, 0.9, "Elm"), (0.7, 0.87, 0.2, "Fir"),
        ], at: Date(), day: "2026-12-27")
        log.read([
            (0.28, 0.2, 1, "Attack"), (0.72, 0.2, 1, "Defense"), (0.2, 0.26, 0.95, "SOUTHMARCH"),
            (0.2, 0.33, 0.9, "Birch the Tall"), (0.7, 0.33, 0.2, "Alder"), (0.2, 0.41, 0.2, "Dogwood"), (0.7, 0.41, 0.9, "Cedar"),
        ], at: Date(), day: "2026-12-27")
    }
    func start() {}
    func stop() {}
    func requestNotifications() async {}
    func read(screenshots: [Any]) async {}
    var asksDay = false
    var chosenDay: String?
    func finishScreenshots(day: String?) async {}
}

enum FrameSink {
    static let templateKey = "nameTemplate"
    static let diagnosticsKey = "saveDiagnostics"
    static let screenTextKey = "saveScreenText"
    static let stopsKey = "captureByStops"
    static let stopSignalKey = "stopSignal"
    static let stopHoldKey = "stopHold"
    static let stopLimitKey = "stopLimit"
    static func note(_ line: String, evenWhenOff: Bool = false) {}
    static func removeDiagnostics() {}
    static func removeScreenText() {}
}

enum StopSignal: String { case none, silent, sound, vibration }

// An outcome that arrives under a sheet, which closes after longer than the notice lives.
struct SheetPage: View {
    let capture: Capture
    @State private var up = true
    var body: some View {
        StartView(capture: capture).sheet(isPresented: $up) { DayQuestion { _ in } }
            .task {
                try? await Task.sleep(for: .seconds(1))
                Notices.shared.show(Notice("Screenshots read", detail: "2"))
                try? await Task.sleep(for: .seconds(6))
                up = false
            }
    }
}

@main struct Preview: App {
    @StateObject private var capture = Capture()
    init() {
        let file = """
            {"format": 1, "name": "Ember build", "class": "Mage", "purpose": "Raids", "entries": [
                {"slot": "weapon", "item": "ash-wand", "name": "Ash Wand", "rank": 1, "note": "Any element"},
                {"slot": "weapon", "item": "oak-rod", "name": "Oak Rod", "rank": 2},
                {"slot": "head", "item": "moss-hat", "name": "Moss Hat"}]}
            """
        WishlistStore.update { $0.add(Wishlist.read(Data(file.utf8)).map { [$0] } ?? []) }
    }
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                switch UserDefaults.standard.string(forKey: "page") {
                case "wishlists": WishlistsPage()
                // Invented items, one of them in no catalog.
                case "wishlist": WishlistPage(list: WishlistStore.load()[0])
                case "record": RankView(capture: capture)
                case "inventory": InventoryView(capture: capture)
                case "names": TrackerNamesPage(capture: capture)
                case "day": DayQuestion { _ in }
                case "settings": SettingsView(capture: capture)
                case "keyboard": KeyboardSettings()
                case "calibration": Calibration()
                case "diagnostics": DiagnosticsPage(capture: capture)
                case "template": TemplatePage(capture: capture)
                case "war": WarView(capture: capture)
                // The notice over a page and over a sheet, to see where it shows.
                case "notice": StartView(capture: capture).onAppear { Notices.shared.show(Notice("Nothing was found in the screenshots.", failed: true)) }
                case "sheet": SheetPage(capture: capture)
                default: StartView(capture: capture)
                }
            }
            .modifier(NoticeBar())
            .themed()
        }
    }
}
SWIFT
cat > "$work/project.yml" <<YML
name: Preview
options: {deploymentTarget: {iOS: "26.0"}}
packages: {GogglesCore: {path: "$root"}}
targets:
  Preview:
    type: application
    platform: iOS
    sources: [Sources]
    dependencies: [{package: GogglesCore}]
    settings: {base: {PRODUCT_BUNDLE_IDENTIFIER: preview.goggles, SWIFT_VERSION: "5.0"}}
    info: {path: Info.plist, properties: {UILaunchScreen: {}, CFBundleLocalizations: [en, sv], UIAppFonts: [CinzelDecorative-Bold.ttf, MerriweatherSans.ttf]}}
YML
(cd "$work" && xcodegen generate >/dev/null)
xcodebuild -project "$work/Preview.xcodeproj" -scheme Preview -destination 'generic/platform=iOS Simulator' -derivedDataPath "$work/build" build 2>&1 |
    grep -E 'error:|BUILD' | tee "$work/build.log"
grep -q 'BUILD SUCCEEDED' "$work/build.log" || { echo "the preview did not build" >&2; exit 1; }

runtime=$(xcrun simctl list runtimes | grep -o 'com.apple.CoreSimulator.SimRuntime.iOS[0-9-]*' | tail -1)
device=$(xcrun simctl create goggles-preview com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro "$runtime")
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" >/dev/null
[ -z "${TEXT_SIZE:-}" ] || xcrun simctl ui "$device" content_size "$TEXT_SIZE"
xcrun simctl install "$device" "$work/build/Build/Products/Debug-iphonesimulator/Preview.app"
# The first launch on a new simulator can be caught before anything is drawn.
language=(-AppleLanguages "(${APP_LANGUAGE:-en})")
xcrun simctl launch "$device" preview.goggles "${language[@]}" >/dev/null
sleep 10
for look in game system; do
    for page in start inventory wishlists wishlist record war names notice sheet settings keyboard calibration diagnostics template day; do
        xcrun simctl launch --terminate-running-process "$device" preview.goggles -page "$page" -appearance "$look" "${language[@]}" >/dev/null
        sleep 3
        xcrun simctl io "$device" screenshot "$out/$look-$page.png" >/dev/null 2>&1
    done
done
echo "$out"
