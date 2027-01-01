import CoreGraphics
import Foundation

/// The latest scan, shared from the app to the keyboard through the App Group container.
/// A plain file, because a keyboard without Full Access can read the container but not write to it
/// (https://developer.apple.com/documentation/uikit/configuring-open-access-for-a-custom-keyboard).
/// The keyboard works without Full Access, so it must never need to write here.
enum SharedStore {
    static let appGroup = "group.io.github.krissen.goggles"

    /// The keyboard's settings, set in the app and read by the keyboard. One small file each, as for the scan.
    static var haptics: Bool {
        get { setting("haptics") == "on" }
        set { set(newValue ? "on" : "off", for: "haptics") }
    }
    /// The app's "Save diagnostics" switch, which the keyboard's log follows.
    static var diagnostics: Bool {
        get { KeyboardLogFile.wanted(stored: setting("diagnostics")) }
        set { set(newValue ? "on" : "off", for: "diagnostics") }
    }
    /// The keyboard's log in the shared container, where it writes with Full Access.
    static var keyboardLogShared: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup).map(KeyboardLogFile.shared)
    }
    /// For the keyboard's log in its own folder, which only the keyboard reaches.
    static func removeUnwantedLog(_ files: [URL]) { KeyboardLogFile.removeUnwanted(files, stored: setting("diagnostics")) }
    /// Only those in the shared container, the second where builds before 2026-12-29 wrote it: the app cannot reach
    /// the extension's own Documents.
    static func removeKeyboardLog() {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup).map { group in
            for file in [KeyboardLogFile.shared(group), group.appendingPathComponent(KeyboardLogFile.name)] { try? FileManager.default.removeItem(at: file) }
        }
    }
    /// Whether a keyboard that hangs on its way out ends its process, a try at the empty keyboard after a screenshot.
    static var exitsOnHang: Bool {
        get { setting("exitsOnHang") == "on" }
        set { set(newValue ? "on" : "off", for: "exitsOnHang") }
    }
    /// The language the app runs in, written by the app; the keyboard's texts follow it.
    static var language: String? {
        get { setting("language") }
        set { newValue.map { set($0, for: "language") } }
    }
    /// Whether a key types when the finger lands or, as on the system keyboard, when it lifts (the default).
    static var typesOnTouch: Bool {
        get { Typing.typesOnTouch(stored: setting("typesOnTouch"), usedBefore: usedBefore) }
        set { set(newValue ? "on" : "off", for: "typesOnTouch") }
    }
    /// How many points above the reported touch the finger is taken to aim. Fingers land below where they aim,
    /// by an amount that differs between people. Off unless set: on the first player's calibration text a lift
    /// of 5 changed nothing (10 wrong keys of 157 with and without), since the misses there went sideways.
    static var touchLift: Int {
        get { setting("touchLift").flatMap { Int($0) } ?? 0 }
        set { set(String(newValue), for: "touchLift") }
    }
    /// Where the player's touches land on each key, from the calibration in the app: one line per key with the
    /// offset in points, and "*" for the keys without touches of their own. Empty when there is no calibration.
    static var calibration: [String: CGPoint] {
        get { Dictionary(points("calibration").map { ($0.aimed, CGPoint(x: $0.x, y: $0.y)) }, uniquingKeysWith: { first, _ in first }) }
        set { setPoints(newValue.map { .init(aimed: $0.key, x: $0.value.x, y: $0.value.y) }.sorted { $0.aimed < $1.aimed }, for: "calibration") }
    }
    /// Every touch the calibration rests on, as its distance from the centre of the aimed key. Only the app reads these.
    static var calibrationTouches: [TouchModel.Touch] {
        get { points("calibrationTouches") }
        set { setPoints(newValue, for: "calibrationTouches") }
    }
    /// How many times the calibration text has been typed into the calibration; 0 for one saved before this was counted.
    static var calibrationRounds: Int {
        get { setting("calibrationRounds").flatMap { Int($0) } ?? 0 }
        set { set(String(newValue), for: "calibrationRounds") }
    }
    /// The layout the calibration was typed on; nil for one saved before this was kept.
    static var calibrationLayout: String? {
        get { setting("calibrationLayout").flatMap { $0.isEmpty ? nil : $0 } }
        set { set(newValue ?? "", for: "calibrationLayout") }
    }
    /// The words of the game's item names, in lower case, written by the app. Autocorrection leaves them alone.
    static var names: Set<String> {
        get { Set((setting("names") ?? "").split(separator: "\n").map(String.init)) }
        set { set(newValue.sorted().joined(separator: "\n"), for: "names") }
    }
    /// Whether a misspelt word is replaced when the word ends. On unless the player turns it off.
    static var autocorrect: Bool {
        get { setting("autocorrect") != "off" }
        set { set(newValue ? "on" : "off", for: "autocorrect") }
    }
    /// Whether the key that inserts the name empties the field first. Off unless turned on.
    static var clearsBeforeInsert: Bool {
        get { setting("clearsBeforeInsert") == "on" }
        set { set(newValue ? "on" : "off", for: "clearsBeforeInsert") }
    }
    /// Whether keys click, where the phone's own Keyboard Clicks setting allows it. Off unless turned on.
    static var sounds: Bool {
        get { setting("sounds") == "on" }
        set { set(newValue ? "on" : "off", for: "sounds") }
    }
    static var layout: String {
        get { KeyboardLayout.named(setting("layout") ?? "").name }
        set { set(newValue, for: "layout") }
    }

    /// The app has run here: it shares the words of the item names at launch, and a scan in a capture. Asked until
    /// the app has saved how the keys type, which the keyboard may be opened before.
    private static var usedBefore: Bool { setting("names") != nil || setting("latest") != nil }

    private static func file(_ name: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent(name + ".txt")
    }
    private static func setting(_ name: String) -> String? { file(name).flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
    private static func set(_ value: String, for name: String) { file(name).map { try? value.write(to: $0, atomically: true, encoding: .utf8) } }

    /// One line per point: the key, then x and y.
    private static func points(_ name: String) -> [TouchModel.Touch] {
        (setting(name) ?? "").split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ")
            guard parts.count == 3, let x = Double(parts[1]), let y = Double(parts[2]) else { return nil }
            return .init(aimed: String(parts[0]), x: x, y: y)
        }
    }
    private static func setPoints(_ points: [TouchModel.Touch], for name: String) {
        set(points.map { "\($0.aimed) \($0.x) \($0.y)" }.joined(separator: "\n"), for: name)
    }

    private static var url: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("latest.txt")
    }

    /// Line 1: text to insert. Line 2: a status line, kept for reading the file by hand; the keyboard does not show it.
    static func write(name: String, status: String) {
        guard let url else { return }
        try? "\(name)\n\(status)".write(to: url, atomically: true, encoding: .utf8)
    }

    static func read() -> (name: String, status: String)? {
        guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let parts = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return (String(parts.first ?? ""), parts.count > 1 ? String(parts[1]) : "")
    }
}

/// What the keyboard takes from the language chosen in the app: the letter rows, and the currency signs on the
/// number and symbol layers. Adding a language is adding a line here, and its calibration text in CalibrationText.
struct KeyboardLayout: Equatable {
    let name: String
    let rows: [String]
    /// The currency on the number layer, where the system keyboard has it, and the three on the symbol layer.
    let currency: String
    let currencies: [String]
    /// The language whose spelling the autocorrection follows.
    let language: String

    static let all = [
        KeyboardLayout(name: "English", rows: ["qwertyuiop", "asdfghjkl", "zxcvbnm"], currency: "$", currencies: ["€", "£", "¥"], language: "en"),
        KeyboardLayout(name: "Svenska", rows: ["qwertyuiopå", "asdfghjklöä", "zxcvbnm"], currency: "kr", currencies: ["€", "$", "£"], language: "sv"),
        KeyboardLayout(name: "Suomi", rows: ["qwertyuiopå", "asdfghjklöä", "zxcvbnm"], currency: "€", currencies: ["$", "£", "kr"], language: "fi"),
        KeyboardLayout(name: "Norsk", rows: ["qwertyuiopå", "asdfghjkløæ", "zxcvbnm"], currency: "kr", currencies: ["€", "$", "£"], language: "nb"),
        KeyboardLayout(name: "Dansk", rows: ["qwertyuiopå", "asdfghjklæø", "zxcvbnm"], currency: "kr", currencies: ["€", "$", "£"], language: "da"),
        KeyboardLayout(name: "Deutsch", rows: ["qwertzuiopü", "asdfghjklöä", "yxcvbnm"], currency: "€", currencies: ["$", "£", "¥"], language: "de"),
    ]
    /// Swedish and Finnish were one choice at first; that choice now means Swedish, whose spelling it followed.
    static func named(_ name: String) -> KeyboardLayout { all.first { $0.name == (name == "Svenska / Suomi" ? "Svenska" : name) } ?? all[0] }
}
