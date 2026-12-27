import Foundation

/// The latest scan, shared from the app to the keyboard through the App Group container.
/// A plain file, because a keyboard without Full Access can read the container but not write to it.
/// The keyboard works without Full Access, so it must never need to write here.
enum SharedStore {
    static let appGroup = "group.io.github.krissen.ornagoggles"

    /// The keyboard's settings, set in the app and read by the keyboard. One small file each, as for the scan.
    static var haptics: Bool {
        get { setting("haptics") == "on" }
        set { set(newValue ? "on" : "off", for: "haptics") }
    }
    static var layout: String {
        get { setting("layout") ?? KeyboardLayout.all[0].name }
        set { set(newValue, for: "layout") }
    }

    private static func file(_ name: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent(name + ".txt")
    }
    private static func setting(_ name: String) -> String? { file(name).flatMap { try? String(contentsOf: $0, encoding: .utf8) } }
    private static func set(_ value: String, for name: String) { file(name).map { try? value.write(to: $0, atomically: true, encoding: .utf8) } }

    private static var url: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("latest.txt")
    }

    /// Line 1: text to insert. Line 2: status shown in the keyboard.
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

/// The letter rows of the keyboard, per language. Adding a language is adding a line here.
enum KeyboardLayout {
    static let all: [(name: String, rows: [String])] = [
        ("English", ["qwertyuiop", "asdfghjkl", "zxcvbnm"]),
        ("Svenska / Suomi", ["qwertyuiopå", "asdfghjklöä", "zxcvbnm"]),
        ("Norsk", ["qwertyuiopå", "asdfghjkløæ", "zxcvbnm"]),
        ("Dansk", ["qwertyuiopå", "asdfghjklæø", "zxcvbnm"]),
        ("Deutsch", ["qwertzuiopü", "asdfghjklöä", "yxcvbnm"]),
    ]
    static func rows(named name: String) -> [String] { (all.first { $0.name == name } ?? all[0]).rows }
}
