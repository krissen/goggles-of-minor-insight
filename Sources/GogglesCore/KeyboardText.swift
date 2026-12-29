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

/// What the keyboard's bar shows, from the two lines the app last shared (see `SharedStore.write`).
public enum KeyboardBar: Equatable {
    case nothing, random
    case name(String)

    /// What the status line begins with while the item on screen is randomly generated, and so has no name to insert.
    public static let randomMark = "random item"

    public init(name: String?, status: String?) {
        self = name.map { !$0.isEmpty } == true ? .name(name!) : status?.hasPrefix(Self.randomMark) == true ? .random : .nothing
    }
}

/// Where the keyboard's log is written. It holds nothing typed and no name.
public enum KeyboardLogFile {
    public static let name = "keyboard-log.txt"

    /// Under Library: a Mac can fetch nothing at the shared folder's root.
    public static func shared(_ container: URL) -> URL { container.appending(path: "Library/" + name) }

    /// The log is on unless the app's switch is read as off: the keyboard may not be able to read it.
    public static func wanted(stored: String?) -> Bool { stored != "off" }

    /// Adds the text to the first file that takes it. Nil when one did, or else why the last one did not.
    public static func append(_ text: String, to files: [URL]) -> String? {
        var failure = "no folder"
        for file in files {
            var kept = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            // The newer half stays when the file has grown enough.
            if kept.utf8.count > 100_000 { kept = String(kept.suffix(50_000)) }
            do {
                try (kept + text).write(to: file, atomically: true, encoding: .utf8)
                return nil
            } catch {
                failure = "\((error as NSError).domain) \((error as NSError).code)"
            }
        }
        return failure
    }
}
