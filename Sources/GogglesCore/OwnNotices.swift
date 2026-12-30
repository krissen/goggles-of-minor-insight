import Foundation

/// The app's own notices as they were sent, whatever they were about, and how far down a screen one of them reaches.
/// iOS lays a notice over the top of the game, and what a capture reads there is the notice's words and what shines
/// through it. Every reader gets the screen without it: what lay under a notice has not been read, and is not missing.
public struct OwnNotices: Codable, Equatable {
    struct Sent: Codable, Equatable { var title, body: String }
    /// The last ones, each text once. More than one can be on a picture chosen later.
    private var sent: [Sent] = []
    private static let kept = 40
    /// A title stands 0.08 to 0.10 down in the phone's pictures of 2026-12-30, and 0.02 less while the notice slides in.
    private static let lowest = 0.15
    /// Two lines of a notice are 0.026 apart, and its edge is 0.026 under the last one: the same on every picture,
    /// with one line of text or two. A little more, for a line whose middle is just under the edge.
    private static let line = 0.035, edge = 0.03

    public init() {}

    public mutating func add(title: String, body: String) {
        let new = Sent(title: title, body: body)
        sent = Array((sent.filter { $0 != new } + [new]).suffix(Self.kept))
    }

    /// How far down a screen the notice on it reaches, 0 to 1 from the top. Nil when none of those sent is there. The
    /// title alone is no proof, since a renamed item has the words of its notice for a name: the text has to follow it.
    public func reach(_ rows: [(y: Double, text: String)]) -> Double? {
        let top = rows.filter { $0.y < 0.3 }.sorted { $0.y < $1.y }.map { (y: $0.y, letters: Self.letters($0.text), cut: $0.text.hasSuffix("…") || $0.text.hasSuffix("...")) }
        for (at, row) in top.enumerated() where row.y < Self.lowest && !row.letters.isEmpty {
            for notice in sent {
                let title = Self.letters(notice.title), body = Self.letters(notice.body)
                // The time beside the title and what shines through can be read as parts of it, and a long title is cut off.
                guard Self.alike(row.letters, title) || Self.run(row.letters, title) == title.count && (title.count >= 8 || row.letters.starts(with: title))
                        || row.cut && row.letters.count >= 6 && title.starts(with: row.letters) else { continue }
                if body.isEmpty { return row.y + Self.edge }
                var last = row.y
                for next in top[(at + 1)...] {
                    guard next.y - last < Self.line else { break }
                    // A line is the notice's by a few letters in a row: "Scroll on.ter Dorado", and one read wrong in the middle.
                    if Self.run(next.letters, body) >= min(6, body.count, max(next.letters.count, 4)) { last = next.y }
                }
                if last > row.y { return last + Self.edge }
            }
        }
        return nil
    }

    private static func letters(_ text: String) -> [Character] { Array(War.letters(text)) }
    /// The most letters in a row that both have.
    private static func run(_ a: [Character], _ b: [Character]) -> Int {
        var most = 0, row = [Int](repeating: 0, count: b.count + 1)
        for letter in a {
            for at in stride(from: b.count, to: 0, by: -1) {
                row[at] = letter == b[at - 1] ? row[at - 1] + 1 : 0
                most = max(most, row[at])
            }
        }
        return most
    }
    /// One letter in six misread.
    private static func alike(_ a: [Character], _ b: [Character]) -> Bool {
        a.count == b.count && a.count >= 6 && zip(a, b).filter { $0 != $1 }.count <= a.count / 6
    }
}
