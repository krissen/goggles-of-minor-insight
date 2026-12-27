import Foundation

/// The latest scan, shared from the app to the keyboard through the App Group container.
/// A plain file, because a keyboard without Full Access can read the container but not write to it.
/// The keyboard works without Full Access, so it must never need to write here.
enum SharedStore {
    static let appGroup = "group.io.github.krissen.ornagoggles"

    /// Whether the keyboard's keys give a tap to the finger. Set in the app, read by the keyboard.
    static let hapticsKey = "keyboardHaptics"
    static let defaults = UserDefaults(suiteName: appGroup)
    static var haptics: Bool { defaults?.object(forKey: hapticsKey) as? Bool ?? false }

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
