// Adornments add to the stats an item screen shows. Their rows are further down the same screen,
// so they are collected from several frames while the player scrolls.

import Foundation

public struct Adornments: Equatable {
    /// The distinct rows seen: "Att: 19 Mag: 19 Def: 13" is one kind, however many adornments share it.
    public private(set) var kinds: Set<[String: Int]> = []
    /// The filled slots, from "Slots 12/12" under DETAILS.
    public private(set) var used: Int?

    /// The part of a frame, from 0 at its top, where a row is whole. The edge of the screen cuts rows
    /// above it, and the close button covers the middle of rows below it: "Att: 14 Mag: 14 Def: 1".
    /// Pass only lines from this band to `add`.
    public static let readable = 0.09...0.85

    public init() {}
    /// An item with no slot filled has no adornments, whatever rows were taken for some.
    public var isEmpty: Bool { kinds.isEmpty || used == 0 }

    /// Takes the adornment rows and the slot count out of one frame's lines.
    public mutating func add(lines: [String]) {
        var inStats = false, inDetails = false
        // The anguished box ends with a text that starts "This item": rows above that text are the box's own,
        // also when the box's header is out of sight or its row is read as two lines.
        var inAnguished = lines.contains { $0.hasPrefix("This item") }
        for (index, line) in lines.enumerated() {
            if line.hasPrefix("Slots ") { used = Int(line.dropFirst(6).prefix(while: \.isNumber)) ?? used }
            if line == "DETAILS" { inDetails = true }
            if line == "STATS" { inStats = true }
            if line.hasPrefix("ANGUIS") { inAnguished = true }
            if line.hasPrefix("This item") || line.hasPrefix("ADORN") || line == "DETAILS" { inAnguished = false }
            if line.hasPrefix("ANGUIS") || line == "ABILITY" || line.hasPrefix("ADORN") { inStats = false }
            // The anguished stats look like a row. They follow their header, and what follows them
            // is the bonus ("+Crit Chance: +8%") or the explanation ("This item receives ...").
            let next = index + 1 < lines.count ? lines[index + 1] : ""
            if inStats || inDetails || inAnguished || (index > 0 && lines[index - 1].hasPrefix("ANGUIS")) || next.hasPrefix("+") || next.hasPrefix("This item") {
                continue
            }
            if let row = Self.row(line) { kinds.insert(row) }
        }
    }

    /// The stats of a line that holds nothing but stats, which is what an adornment's row looks like.
    static func row(_ line: String) -> [String: Int]? {
        var stats: [String: Int] = [:]
        var rest = line
        for match in ItemScreen.statPattern.matches(in: line, range: NSRange(line.startIndex..., in: line)).reversed() {
            guard let whole = Range(match.range, in: line), let label = Range(match.range(at: 1), in: line),
                  let number = Range(match.range(at: 2), in: line), let key = ItemScreen.statKeys[String(line[label])]
            else { return nil }
            stats[key] = Int(line[number].replacingOccurrences(of: " ", with: "")) ?? 0
            rest.removeSubrange(whole)
        }
        return stats.isEmpty || rest.contains(where: { $0 != " " && $0 != "%" }) ? nil : stats
    }

    /// The sums the rows seen can add up to: every way to fill the used slots with at least one adornment
    /// of each kind. Empty until the slot count is read, and when there are more kinds than slots.
    func totals() -> Set<[String: Int]> {
        guard let used else { return [] }
        let kinds = Array(kinds)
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
