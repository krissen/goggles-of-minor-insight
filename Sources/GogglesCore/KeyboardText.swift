import Foundation

/// The keyboard's texts, in the language the app runs in, which the app writes down: the extension is otherwise
/// given the phone's language, also when another is chosen for the app.
public enum KeyboardText {
    /// The text for `key` in `language`; the key itself, which is the English, where there is none.
    public static func of(_ key: String, in language: String?, from bundle: Bundle = .main) -> String {
        guard let language, let url = bundle.url(forResource: language, withExtension: "lproj"), let texts = Bundle(url: url) else { return key }
        return texts.localizedString(forKey: key, value: key, table: nil)
    }
}

/// What became of the item last seen, which the keyboard shows as an icon left of its name. The shapes differ, so that
/// colour is not needed to tell them apart.
public enum ItemOutcome: String, CaseIterable {
    case assessed, celestial, scroll, unexplained, random, unlisted, unassessable, unread

    /// An SF Symbol.
    public var symbol: String {
        switch self {
        case .assessed: "checkmark"
        case .celestial: "star"
        case .scroll: "arrow.down"
        case .unexplained: "questionmark"
        case .random: "die.face.5"
        case .unlisted: "book.closed"
        case .unassessable: "minus"
        case .unread: "eye.slash"
        }
    }

    /// What VoiceOver says of the icon: the English text, which is the key of its translation.
    public var spoken: String {
        switch self {
        case .assessed: "Assessed"
        case .celestial: "Celestial, no quality"
        case .scroll: "Scroll down to Slots"
        case .unexplained: "Quality not found"
        case .random: "Randomly generated"
        case .unlisted: "Not in the catalog"
        case .unassessable: "Nothing to assess"
        case .unread: "Item not read"
        }
    }
}

/// What the keyboard's bar shows, from the two lines the app last shared (see `SharedStore.write`): the name a tap
/// inserts, and a status line that begins with the outcome.
public enum KeyboardBar: Equatable {
    case nothing
    /// An item's screen was there and gave no name, so nothing is inserted and the item before is not offered.
    case unread
    case item(String, ItemOutcome?)

    public init(name: String?, status: String?) {
        let outcome = status.flatMap { ItemOutcome(rawValue: String($0.prefix { $0 != "," })) }
        self = if let name, !name.isEmpty { .item(name, outcome) } else if outcome == .unread { .unread } else { .nothing }
    }

    /// The outcome the bar has an icon for.
    public var outcome: ItemOutcome? {
        switch self {
        case let .item(_, outcome): outcome
        case .unread: .unread
        case .nothing: nil
        }
    }

    /// The bar from the left. The icon has a field of its own, so that it is not read as part of the name.
    public enum Part: CaseIterable { case clear, icon, name }

    /// Which parts stand in the bar: no Clear where the name key empties the field itself, no icon without an outcome.
    public static func parts(clearsBeforeInsert: Bool, outcome: ItemOutcome?) -> [Part] {
        Part.allCases.filter { ($0 != .clear || !clearsBeforeInsert) && ($0 != .icon || outcome != nil) }
    }
}

/// A probe against a keyboard area that stays empty after a screenshot. The keyboard is then told that it will hide
/// and never that it has, while its host is in front, and no new one is asked for as long as its process lives.
public struct HangProbe {
    private var active = true, hides = 0
    private var awaiting: Int?

    public init() {}
    public mutating func host(active: Bool) { self.active = active }
    public mutating func hidden() { awaiting = nil }
    public mutating func appeared() { awaiting = nil }

    /// A number to ask about a moment later; nil when out of a window, where no word of having hidden follows.
    public mutating func willHide(inWindow: Bool) -> Int? {
        guard inWindow else { return nil }
        hides += 1
        awaiting = hides
        return hides
    }

    public func hung(_ hide: Int) -> Bool { active && awaiting == hide }
}

/// Where the keyboard's log is written. It holds nothing typed and no name.
public enum KeyboardLogFile {
    public static let name = "keyboard-log.txt"

    /// Under Library: a Mac can fetch nothing at the shared folder's root.
    public static func shared(_ container: URL) -> URL { container.appending(path: "Library/" + name) }

    /// The log is off until the app's switch is read as on, also where the app has not yet been opened to write it.
    public static func wanted(stored: String?) -> Bool { stored == "on" }

    /// Removes the log when the switch is read as off. One that is not read says nothing, and the log stays.
    public static func removeUnwanted(_ files: [URL], stored: String?) {
        guard stored == "off" else { return }
        for file in files { try? FileManager.default.removeItem(at: file) }
    }

    /// Here and not with the diagnostics, as this file is all of them that the keyboard is built with.
    static func excludeFromBackup(_ url: URL) {
        var (url, values) = (url, URLResourceValues())
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    /// Adds the text to the first file that takes it. Nil when one did, or else why the last one did not.
    public static func append(_ text: String, to files: [URL]) -> String? {
        var failure = "no folder"
        for file in files {
            var kept = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            // The newer half stays when the file has grown enough.
            if kept.utf8.count > 100_000 { kept = String(kept.suffix(50_000)) }
            do {
                try (kept + text).write(to: file, atomically: true, encoding: .utf8)
                // Each time: the file written is a new one.
                excludeFromBackup(file)
                return nil
            } catch {
                failure = "\((error as NSError).domain) \((error as NSError).code)"
            }
        }
        return failure
    }
}
