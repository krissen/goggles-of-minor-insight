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
