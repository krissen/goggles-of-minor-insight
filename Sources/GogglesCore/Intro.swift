import Foundation

/// The file with the version of the app that was last opened. The introduction is due until there is one. A file of its
/// own and no setting, so that it can be emptied from outside the app to see the introduction again.
public enum IntroFile {
    public static let name = "intro.json"

    /// Nil, which makes the introduction due, for no file, an empty one and one that cannot be read.
    public static func lastOpened(at url: URL) -> String? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }?["version"]
    }

    public static func write(_ version: String, at url: URL) throws {
        try JSONEncoder().encode(["version": version]).write(to: url, options: .atomic)
    }
}
