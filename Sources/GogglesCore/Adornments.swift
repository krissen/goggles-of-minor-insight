// Adornments add to the stats an item screen shows. Their rows are further down the same screen,
// so they are collected from several frames while the player scrolls.

import Foundation

public struct Adornments: Equatable {
    /// An adornment as the item screen names it, over its row of stats.
    private struct Named: Hashable { var name: String; var quality: String?; var row: [String: Int] }
    /// How often each has been in one frame at once, which is at least how many of it are on.
    private var named: [Named: Int] = [:]

    /// The adornments that are on: each name and quality with its number.
    public struct Worn: Equatable, Codable {
        public var name: String
        /// The game's word in lower case, "ornate". Nil for a name without one.
        public var quality: String?
        public var count: Int
        public init(name: String, quality: String? = nil, count: Int) { (self.name, self.quality, self.count) = (name, quality, count) }
    }
    /// Adornments that are alike in name, quality word and values.
    public struct Piece: Equatable, Codable {
        public var name: String
        public var quality: String?
        /// The quality in per cent that the values give, nil when the catalogue lacks the adornment or they fit none.
        public var percent: ClosedRange<Int>?
        public var count: Int

        public init(name: String, quality: String? = nil, percent: ClosedRange<Int>? = nil, count: Int = 1) {
            (self.name, self.quality, self.percent, self.count) = (name, quality, percent, count)
        }

        /// "Ornate 187%", "2 × 151–200%". The word can be left to the piece before.
        func told(word: Bool = true) -> String {
            let value = percent.map { $0.count == 1 ? "\($0.lowerBound)%" : "\($0.lowerBound)–\($0.upperBound)%" }
            return ((count > 1 ? ["\(count) ×"] : []) + [word ? quality?.capitalized : nil, value].compactMap { $0 }).joined(separator: " ")
        }

        fileprivate var order: (Int, Int) { (percent?.lowerBound ?? .max, Adornments.rank(quality)) }
    }

    public struct Wearing: Equatable, Codable {
        public var worn: [Worn]
        /// The same ones told apart by their values.
        public var pieces: [Piece]
        /// Filled slots that no name accounts for.
        public var unread: Int
        public init(worn: [Worn], pieces: [Piece] = [], unread: Int = 0) { (self.worn, self.pieces, self.unread) = (worn, pieces, unread) }

        /// One line for each name, the lowest quality first: that is what might be taken off.
        public var qualityLines: [String] {
            Dictionary(grouping: pieces.filter { $0.quality != nil || $0.percent != nil }, by: \.name).values
                .map { $0.sorted { $0.order < $1.order } }
                .sorted { ($0[0].order.0, $0[0].order.1, $0[0].name) < ($1[0].order.0, $1[0].order.1, $1[0].name) }
                .map { alike in
                    let told = alike.indices.map { alike[$0].told(word: $0 == 0 || alike[$0].quality != alike[$0 - 1].quality) }
                    return "\(alike[0].name): \(told.joined(separator: ", "))."
                }
        }
    }

    /// The quality that a row's values give, by the catalogue's base for the adornment of this name.
    static func percent(_ name: String, row: [String: Int], catalog: Catalog = .bundled) -> ClosedRange<Int>? {
        guard let item = catalog.matches(name: name).first,
              let result = Assessment.quality(stats: row, baseStats: item.stats, level: 1, bossScaling: false), result.exact
        else { return nil }
        return result.range
    }

    /// The quality words of an adornment, lowest first. A name without one stands between "poor" and "superior".
    static let qualities = ["broken", "poor", "", "superior", "famed", "legendary", "ornate"]
    static func rank(_ quality: String?) -> Int { qualities.firstIndex(of: quality ?? "") ?? 0 }
    private static let names = Dictionary(Catalog.bundled.items.filter { $0.place?.contains("adornment") == true || $0.place?.contains("augment") == true }
        .map { (spelling($0.name), $0.name) }, uniquingKeysWith: { first, _ in first })

    /// The adornments whose stats are none of the item's, such as a follower's: no row of stats shows under their name.
    private static let rowless = Set(Catalog.bundled.items.filter { $0.place?.contains("adornment") == true && $0.stats.isEmpty }.map(\.name))

    /// A name without what differs between two writings of it: case, brackets, apostrophes, a plural.
    static func spelling(_ name: String) -> String {
        name.lowercased().replacing(#/\([^)]*\)/#, with: "").split { !$0.isLetter && $0 != "'" && $0 != "’" }
            .map { word in
                var word = word.filter(\.isLetter)
                if word.count > 3, word.hasSuffix("s") { word.removeLast() }
                return word
            }.joined(separator: " ")
    }

    /// The quality word of a line that names an adornment, and the rest of it.
    private static func parted(_ line: String) -> (name: String, quality: String?) {
        var words = line.drop { !$0.isLetter }.split(separator: " ")
        // The bullet before a name is also read as a letter or two: "i Famed Mammon's Teardrop".
        if words.count > 1, words[0].count <= 2, qualities.contains(words[1].lowercased()) { words.removeFirst() }
        let quality = words.first.map { $0.lowercased() }.flatMap { qualities.contains($0) ? $0 : nil }
        if quality != nil { words.removeFirst() }
        return (words.joined(separator: " "), quality)
    }

    /// The name and quality of a line that is nothing but an adornment of the catalog.
    static func name(_ line: String) -> (name: String, quality: String?)? {
        let found = parted(line)
        return names[spelling(found.name)].map { ($0, found.quality) }
    }

    /// The same for the line right over a row of stats, where an adornment the catalog lacks has its name:
    /// a few words that start with a capital and end no sentence.
    private static func title(_ line: String) -> (name: String, quality: String?)? {
        let found = parted(line)
        guard found.name.first?.isUppercase == true, found.name.contains(where: \.isLowercase), !found.name.contains(":"), !found.name.hasSuffix("."),
              found.name.split(separator: " ").count <= 5, row(line) == nil else { return nil }
        return found
    }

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

    /// The band for a picture of this size. No phone screen is over 2.2 times as tall as it is wide, and a whole
    /// page in one picture is over 3 times: that one has no screen edge or close button to cut rows at.
    public static func readable(width: Double, height: Double) -> ClosedRange<Double> {
        height > 2.5 * width ? 0...1 : readable
    }

    public init() {}
    /// An item with no slot filled has no adornments, whatever rows were taken for some.
    public var isEmpty: Bool { kinds.isEmpty || used == 0 }
    /// True when slots are filled but no row has been read: the stats shown are then not the item's own.
    public var unread: Bool { kinds.isEmpty && (used ?? 0) > 0 }

    /// Whether a frame has an adornment's row or the slot count in it.
    static func shown(in lines: [String]) -> Bool {
        var frame = Adornments()
        frame.add(lines: lines, header: false)
        return !frame.kinds.isEmpty || frame.used != nil
    }

    /// Takes the adornment rows and the slot count out of one frame's lines. `header` says whether the
    /// ADORNMENTS header is anywhere in the frame: the rows under it are then the first ones.
    public mutating func add(lines: [String], header: Bool? = nil) {
        let lines = ItemScreen.inOrder(lines)
        let known = kinds, slotsUnread = used == nil
        var rows: [[String: Int]] = []
        var pending: (name: String, quality: String?)?
        var here: [Named: Int] = [:]
        var bare: [Named: Int] = [:]
        defer {
            // Counted only beside rows: a list of adornments by name has none.
            if !rows.isEmpty { here.merge(bare, uniquingKeysWith: +) }
            named.merge(here, uniquingKeysWith: max)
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
            if let found = Self.name(line) {
                pending = found
                if Self.rowless.contains(found.name) {
                    bare[Named(name: found.name, quality: found.quality, row: [:]), default: 0] += 1
                    pending = nil
                }
            }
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
            if let row = continues(line, next) ?? Self.row(line) {
                kinds.insert(row)
                rows.append(row)
                if let found = pending ?? (index > 0 ? Self.title(lines[index - 1]) : nil) {
                    here[Named(name: found.name, quality: found.quality, row: row), default: 0] += 1
                }
                pending = nil
            }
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
            let value = ItemScreen.statNumber(line[number])
            // A number this long is a misread, and would overflow when multiplied by the slots.
            guard abs(value) < 100_000 else { return nil }
            stats[key] = value
            rest.removeSubrange(whole)
        }
        return stats.isEmpty || rest.contains(where: { $0 != " " && $0 != "%" }) ? nil : stats
    }

    /// The ways to fill the used slots with at least one adornment of each kind, and what each adds up to.
    /// None until the slot count is read, and when there are more kinds than slots.
    private func fills() -> [(counts: [[String: Int]: Int], sum: [String: Int])] {
        guard let used, !gap else { return [] }
        // A row cut off by the screen's edge or read in two pieces leaves a part of itself: "Def: 26" beside
        // "Def: 26 Res: 26 Ward: 2%".
        // shortcut: a real adornment whose whole row is part of another's is dropped too and leaves the item at "?", count them apart if that shows up
        let kinds = Array(kinds.filter { kind in !self.kinds.contains { Self.part(kind, of: $0) } })
        var fills: [(counts: [[String: Int]: Int], sum: [String: Int])] = []
        func fill(_ index: Int, _ left: Int, _ counts: [[String: Int]: Int], _ sum: [String: Int]) {
            guard index < kinds.count else {
                if left == 0 { fills.append((counts, sum)) }
                return
            }
            for count in stride(from: 1, through: left - (kinds.count - index - 1), by: 1) {
                var counts = counts
                counts[kinds[index]] = count
                fill(index + 1, left - count, counts, sum.merging(kinds[index].mapValues { $0 * count }, uniquingKeysWith: +))
            }
        }
        fill(0, used, [:], [:])
        return fills
    }

    private static func part(_ row: [String: Int], of other: [String: Int]) -> Bool {
        other != row && row.allSatisfy { other[$0.key] == $0.value }
    }

    /// The sums the rows seen can add up to.
    func totals() -> Set<[String: Int]> { Set(fills().map(\.sum)) }

    /// What is on the item, or nil while the slot count is unread. A frame shows only some of many alike:
    /// `sum`, what the adornments add by the item's stats, tells how many there are when one filling gives it.
    func wearing(sum: [String: Int]?) -> Wearing? {
        guard let used else { return nil }
        guard used > 0 else { return Wearing(worn: []) }
        var named = named.filter { entry in
            !self.named.keys.contains { $0.name == entry.key.name && $0.quality == entry.key.quality && Self.part(entry.key.row, of: $0.row) }
        }
        let perRow = Dictionary(grouping: named.keys.filter { !$0.row.isEmpty }, by: \.row)
        let fitting = fills().filter { fill in
            fill.sum == sum && perRow.allSatisfy { row, names in fill.counts[row, default: 0] >= names.reduce(0) { $0 + named[$1]! } }
        }
        if fitting.count == 1 {
            // Two names over the same stats cannot be told apart by them, and keep the numbers seen.
            for (row, names) in perRow where names.count == 1 { named[names[0]] = fitting[0].counts[row] ?? named[names[0]] }
        }
        let worn = Dictionary(grouping: named) { [$0.key.name, $0.key.quality ?? ""] }.values
            .map { alike in Worn(name: alike[0].key.name, quality: alike[0].key.quality, count: alike.reduce(0) { $0 + $1.value }) }
            .sorted { ($0.name, $0.quality ?? "") < ($1.name, $1.quality ?? "") }
        let pieces = named.map { Piece(name: $0.key.name, quality: $0.key.quality, percent: Self.percent($0.key.name, row: $0.key.row), count: $0.value) }
            .sorted { ($0.name, $0.order.0, $0.order.1) < ($1.name, $1.order.0, $1.order.1) }
        return Wearing(worn: worn, pieces: pieces, unread: max(used - worn.reduce(0) { $0 + $1.count }, 0))
    }
}
