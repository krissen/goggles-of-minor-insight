import Foundation

/// THIRD-PARTY-NOTICES.md as the app shows it.
public enum LicenceText {
    /// Its paragraphs, each on one line so that it wraps to the phone, without the marks of headings and code blocks.
    public static func paragraphs(_ markdown: String) -> [String] {
        markdown.components(separatedBy: "\n")
            .map { $0.hasPrefix("```") ? "" : String($0.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces) }
            .split(separator: "").map { $0.joined(separator: " ") }
    }
}
