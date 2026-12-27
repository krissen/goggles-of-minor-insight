// Adornments add to the stats an item screen shows. Their rows are further down the same screen,
// so they are collected from several frames while the player scrolls.

import Foundation

public struct Adornments: Equatable {
    /// The distinct rows seen: "Att: 19 Mag: 19 Def: 13" is one kind, however many adornments share it.
    public private(set) var kinds: Set<[String: Int]> = []
    /// The filled slots, from "Slots 12/12" under DETAILS.
    public private(set) var used: Int?
    /// True when rows may have passed unread: a frame's rows followed on nothing seen before it.
    /// A kind that was never read would otherwise be made up for with more of the kinds that were.
    public private(set) var gap = false

    /// The part of a frame, from 0 at its top, where a row is whole. The edge of the screen cuts rows
    /// above it, and the close button covers the middle of rows below it: "Att: 14 Mag: 14 Def: 1".
    /// Pass only lines from this band to `add`.
    public static let readable = 0.09...0.85

    public init() {}
    /// An item with no slot filled has no adornments, whatever rows were taken for some.
    public var isEmpty: Bool { kinds.isEmpty || used == 0 }
    /// True when slots are filled but no row has been read: the stats shown are then not the item's own.
    public var unread: Bool { kinds.isEmpty && (used ?? 0) > 0 }

    /// Takes the adornment rows and the slot count out of one frame's lines. `header` says whether the
    /// ADORNMENTS header is anywhere in the frame: the rows under it are then the first ones.
    public mutating func add(lines: [String], header: Bool? = nil) {
        let known = kinds, slotsUnread = used == nil
        var rows: [[String: Int]] = []
        defer {
            // The frame continues what was read when it shows a row already seen, or starts at the header.
            // shortcut: a kind skipped inside a run of identical rows is not noticed, stitch frames by position if that shows up
            let starts = header ?? lines.contains { $0.hasPrefix("ADORN") }
            if !rows.isEmpty, !starts, !rows.contains(where: known.contains) { gap = true }
            // The slot count comes into view under the last rows. Read with no row above it, the last rows went unread.
            if slotsUnread, (used ?? 0) > 0, rows.isEmpty { gap = true }
        }
        var inStats = false, inDetails = false
        // The anguished box ends with a text that starts "This item": rows above that text are the box's own,
        // also when the box's header is out of sight or its row is read as two lines.
        var inAnguished = lines.contains { $0.hasPrefix("This item") }
        // Rows above the ABILITY or ADORNMENTS header are the item's own stats, also when the STATS header
        // has scrolled out of sight.
        let firstHeader = lines.firstIndex { $0 == "ABILITY" || $0.hasPrefix("ADORN") } ?? 0
        for (index, line) in lines.enumerated() {
            if line.hasPrefix("Slots ") { used = Self.slots(line) ?? used }
            if index < firstHeader { continue }
            if line == "DETAILS" { inDetails = true }
            if line.hasPrefix("STATS") { inStats = true }
            if line.hasPrefix("ANGUIS") { inAnguished = true }
            if line.hasPrefix("This item") || line.hasPrefix("ADORN") || line == "DETAILS" { inAnguished = false }
            if line.hasPrefix("ANGUIS") || line == "ABILITY" || line.hasPrefix("ADORN") { inStats = false }
            // The anguished stats look like a row. They follow their header, and what follows them
            // is the bonus ("+Crit Chance: +8%") or the explanation ("This item receives ...").
            let next = index + 1 < lines.count ? lines[index + 1] : ""
            if inStats || inDetails || inAnguished || (index > 0 && lines[index - 1].hasPrefix("ANGUIS")) || next.hasPrefix("+") || next.hasPrefix("This item") {
                continue
            }
            // A long row wraps: "HP: 9 Mana: 9 ... Dex: 2" and then "Ward: 2%" are one adornment.
            // The next adornment's row would repeat a stat; the rest of a wrapped row does not.
            func continues(_ first: String, _ second: String) -> [String: Int]? {
                guard let head = Self.row(first), let tail = Self.row(second), Set(head.keys).isDisjoint(with: tail.keys)
                else { return nil }
                return head.merging(tail) { first, _ in first }
            }
            if index > 0, continues(lines[index - 1], line) != nil { continue }
            if let row = continues(line, next) ?? Self.row(line) { kinds.insert(row); rows.append(row) }
        }
    }

    /// The filled slots of "Slots 5/8". A line that is not "filled/all" with a believable number of slots is
    /// a misread: with the slash read as a digit, the count would run to thousands.
    static func slots(_ line: String) -> Int? {
        let parts = line.dropFirst(6).split(separator: "/", maxSplits: 1).map { part in
            Int(part.drop { $0 == " " }.prefix(while: \.isNumber))
        }
        guard parts.count == 2, let filled = parts[0], let all = parts[1], filled <= all, all <= 30 else { return nil }
        return filled
    }

    /// The stats of a line that holds nothing but stats, which is what an adornment's row looks like.
    static func row(_ line: String) -> [String: Int]? {
        var stats: [String: Int] = [:]
        var rest = line
        for match in ItemScreen.statPattern.matches(in: line, range: NSRange(line.startIndex..., in: line)).reversed() {
            guard let whole = Range(match.range, in: line), let label = Range(match.range(at: 1), in: line),
                  let number = Range(match.range(at: 2), in: line), let key = ItemScreen.statKeys[String(line[label])]
            else { return nil }
            let value = Int(line[number].replacingOccurrences(of: " ", with: "")) ?? 0
            // A number this long is a misread, and would overflow when multiplied by the slots.
            guard abs(value) < 100_000 else { return nil }
            stats[key] = value
            rest.removeSubrange(whole)
        }
        return stats.isEmpty || rest.contains(where: { $0 != " " && $0 != "%" }) ? nil : stats
    }

    /// The sums the rows seen can add up to: every way to fill the used slots with at least one adornment
    /// of each kind. Empty until the slot count is read, and when there are more kinds than slots.
    func totals() -> Set<[String: Int]> {
        guard let used, !gap else { return [] }
        // A row cut off by the screen's edge or read in two pieces leaves a part of itself: "Def: 26" beside
        // "Def: 26 Res: 26 Ward: 2%".
        // shortcut: a real adornment whose whole row is part of another's is dropped too and leaves the item at "?", count them apart if that shows up
        let kinds = Array(kinds.filter { kind in
            !self.kinds.contains { other in other != kind && kind.allSatisfy { other[$0.key] == $0.value } }
        })
        var totals: Set<[String: Int]> = []
        func fill(_ index: Int, _ left: Int, _ sum: [String: Int]) {
            guard index < kinds.count else {
                if left == 0 { totals.insert(sum) }
                return
            }
            for count in stride(from: 1, through: left - (kinds.count - index - 1), by: 1) {
                fill(index + 1, left - count, sum.merging(kinds[index].mapValues { $0 * count }, uniquingKeysWith: +))
            }
        }
        fill(0, used, [:])
        return totals
    }
}
