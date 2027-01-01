// Which build this is, for the Diagnostics page and the diagnostics log.

import Foundation

enum BuildInfo {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"

    /// The file is written into the built app by tools/build_info.sh.
    static let identity: String = {
        let file = Bundle.main.url(forResource: "BuildInfo", withExtension: "txt")
        let built = file.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "unknown"
        return "version \(version), build \(built.trimmingCharacters(in: .whitespacesAndNewlines))"
    }()
}
