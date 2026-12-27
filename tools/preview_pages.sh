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
sed -e '/^import Vision$/d' -e '/ScreenCaptureKit$/d' -e 's/^@main$//' -e 's/read(screenshots: chosen)/read(screenshots: chosen as [Any])/' -e '/^final class Capture:/,$d' "$root/App/GogglesApp.swift" |
    sed '$ { /^@MainActor$/d; }' > "$work/Sources/GogglesApp.swift"
cat > "$work/Sources/Stand.swift" <<'SWIFT'
import GogglesCore
import SwiftUI

@MainActor final class Capture: ObservableObject {
    var status = String(localized: "Idle"), lastItem = "–", notifications = "", notificationsAllowed = true, seen = "Dokkalfar Sword | Att: 329 (+316) Mag: 0"
    var lastScan: Scan?
    var isCapturing = false
    var failed = false
    var frames = 42, banners = 0
    var screenshotResult: String?
    @Published var rank = RankStore.update { _ = $0.importCSV("2026-10-01;7000;300;1200\n2026-11-01;5200;210;1100\n2026-12-01;2516;122;1196") }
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
}

@main struct Preview: App {
    @StateObject private var capture = Capture()
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                switch UserDefaults.standard.string(forKey: "page") {
                case "record": RankView(capture: capture)
                case "day": DayQuestion { _ in }
                case "settings": SettingsView(capture: capture)
                case "keyboard": KeyboardSettings()
                case "calibration": Calibration()
                case "diagnostics": DiagnosticsPage(capture: capture)
                case "template": TemplatePage(capture: capture)
                default: AssessView(capture: capture)
                }
            }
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
    for page in assess record settings keyboard calibration diagnostics template day; do
        xcrun simctl launch --terminate-running-process "$device" preview.goggles -page "$page" -appearance "$look" "${language[@]}" >/dev/null
        sleep 3
        xcrun simctl io "$device" screenshot "$out/$look-$page.png" >/dev/null 2>&1
    done
done
echo "$out"
