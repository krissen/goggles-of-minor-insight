import Foundation

/// THIRD-PARTY-NOTICES.md as the app shows it: for each project, who holds the copyright and the licence itself.
/// What the file says about its own source files is left out.
public enum LicenceText {
    public struct Section: Equatable {
        public let title: String
        /// The list items above the licence that name a copyright holder; a licence may hold the notice itself instead.
        public let copyrights: [String]
        /// The licence's paragraphs, each on one line so that it wraps to the phone, without its rules of dashes.
        public let licence: [String]
    }

    public static func sections(_ markdown: String) -> [Section] {
        ("\n" + markdown).components(separatedBy: "\n## ").dropFirst().map { part in
            let blocks = part.components(separatedBy: "```")
            let before = blocks[0].components(separatedBy: "\n")
            let fenced = blocks.count > 1 ? blocks[1].components(separatedBy: "\n").dropFirst() : []
            return Section(title: before[0].trimmingCharacters(in: .whitespaces),
                           copyrights: before.filter { $0.hasPrefix("- ") && $0.contains("Copyright") }.map { String($0.dropFirst(2)) },
                           licence: fenced.map { $0.hasPrefix("---") ? "" : $0.trimmingCharacters(in: .whitespaces) }
                               .split(separator: "").map { $0.joined(separator: " ") })
        }
    }
}
