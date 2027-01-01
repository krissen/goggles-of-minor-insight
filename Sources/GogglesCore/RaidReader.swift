import Foundation

/// Tells from the game's texts that the player started a kingdom raid: the raid's page with its cost, then within
/// `limit` seconds the same raid's page as started, with START RAID seen held before it if it was looked at. docs/developer/prior-art.md says how this was measured.
public struct RaidReader {
    public struct Start: Equatable {
        public let raid: String
        public let cost: Int
        public let time: Date
        public let berserk: Bool
    }

    /// From the last read of the cost page to the first of the started page.
    public static let limit: TimeInterval = 10

    /// The reads of cost pages, the lists of raids and the started pages settled (counted, or another player's), each at the time the screen was seen.
    /// A kept stop is read after newer frames, so what a started page follows is found by those times, not by which was
    /// read first.
    private var costs: [(raid: String, cost: Int, signed: Bool, seen: Date)] = []
    private var lists: [Date] = []
    private var settled: [Date] = []
    /// shortcut: what is this much older than the newest read is forgotten; longer only if stops are ever read later.
    private static let kept: TimeInterval = 600
    /// What was last said of a cost page, and the started page on the screen, so that neither is said at every read.
    private var saidCost: (raid: String, cost: Int)?
    private var showing: String?
    /// The name last said to have been corrected, as it was read.
    private var renamed: String?
    /// The raids' names, by their letters.
    private let names: [String: String]

    public init(names: [String] = []) {
        self.names = Dictionary(names.map { (War.letters($0), $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Until when the newest cost page can still be followed by its start: not after the list or a settled start.
    public var startBy: Date? {
        guard let last = costs.map(\.seen).max(), !(lists + settled).contains(where: { $0 >= last }) else { return nil }
        return last + Self.limit
    }

    /// True while a read cost page can still be followed by its start: the time to read fast.
    public func awaitsStart(at time: Date) -> Bool {
        startBy.map { time <= $0 } ?? false
    }

    /// What one read of the screen's lines, in reading order, changes. At most one `started` for one start. `time` is
    /// when the screen was seen: a kept stop can be read after newer frames. `hold` is what was
    /// seen of START RAID while the screen was looked at; without it every start counts.
    public mutating func read(_ lines: [String], at time: Date, hold: RaidHold? = nil) -> [Event] {
        forget(before: time - Self.kept)
        if lines.contains(where: { $0.contains("KINGDOM RAIDS") }) {
            lists.append(time)
            renamed = nil
            if !costs.contains(where: { $0.seen > time }) { (saidCost, showing) = (nil, nil) }
            return []
        }
        guard let heading = lines.firstIndex(of: "Kingdom Raid"), heading + 1 < lines.count else {
            showing = nil
            return []
        }
        // A cost page can say "(BERSERK)" and its started page not, and the other way round. The started page is right.
        let title = lines[heading + 1], read = title.replacingOccurrences(of: " (BERSERK)", with: "")
        let raid = listed(read) ?? read
        // Said when more than the capitals differ, and once for as long as it is read the same.
        var said: [Event] = []
        if raid.uppercased() != read.uppercased(), renamed != read { (said, renamed) = ([.renamed(read: read, raid: raid)], read) }
        if lines.contains(where: { $0.contains("Started:") || $0.contains("HOLD TO BATTLE") }) {
            return said + started(raid, berserk: read != title, at: time, hold: hold)
        }
        showing = nil
        guard lines.contains(where: { $0.contains("START RAID") }), let (cost, signed) = lines.lazy.compactMap(Self.cost).first else { return said }
        costs.append((raid, cost, signed, time))
        // Only the newest cost page is said.
        guard !costs.contains(where: { $0.seen > time }), let page = page(at: time), saidCost.map({ !same($0.raid, page.raid) || $0.cost != page.cost }) ?? true
        else { return said }
        saidCost = (page.raid, page.cost)
        return said + [.costPage(raid: page.raid, cost: page.cost)]
    }

    /// The cost page a screen seen at `time` follows: the reads of the last one's raid, from after the list or the settled
    /// start before it and at most `limit` seconds apart.
    private func page(at time: Date) -> (raid: String, cost: Int, unsure: Bool, seen: Date)? {
        let before = costs.filter { $0.seen <= time }.sorted { $0.seen < $1.seen }
        guard let last = before.last else { return nil }
        var (first, votes, from) = (last.raid, [last.cost: 1], last.seen)
        var signed: Set<Int> = last.signed ? [last.cost] : []
        for read in before.dropLast().reversed() {
            guard same(read.raid, last.raid), from.timeIntervalSince(read.seen) <= Self.limit,
                  !(lists + settled).contains(where: { $0 > read.seen && $0 < from }) else { break }
            (first, from) = (read.raid, read.seen)
            votes[read.cost, default: 0] += 1
            if read.signed { signed.insert(read.cost) }
        }
        let cost = Self.most(votes, signed: signed)
        return (first, cost, signed.isEmpty && 1_000..<10_000 ~= cost, last.seen)
    }

    private mutating func started(_ raid: String, berserk: Bool, at time: Date, hold: RaidHold?) -> [Event] {
        let new = showing.map { !same($0, raid) } ?? true
        showing = raid
        var events: [Event] = new ? [.startedPage(raid: raid)] : []
        func not(_ reason: Reason) -> [Event] { new ? events + [.notCounted(raid: raid, reason)] : events }
        guard let page = page(at: time) else {
            // A kept stop can be read late, and show what was on the screen before the cost page.
            return costs.isEmpty ? not(.noCostPage) : events
        }
        // The same start as one settled, unless a cost page was seen between the two.
        let again = settled.contains { other in !costs.contains { $0.seen > min(other, time) && $0.seen <= max(other, time) } }
        guard !again, !lists.contains(where: { $0 > page.seen && $0 < time }) else { return not(.noCostPage) }
        guard same(page.raid, raid) else { return not(.otherName(page.raid)) }
        // A hold can be over before its page is read.
        let since = (lists + settled).filter { $0 < time }.max() ?? .distantPast
        let held = hold?.seen(since: max(since, page.seen - RaidHold.window), to: time)
        if new, let held { events.append(.held(raid: page.raid, held)) }
        guard time.timeIntervalSince(page.seen) <= Self.limit else { return not(.limitPassed) }
        // Settled also when it is not counted, or the looks at the pages that follow would be asked next.
        settled.append(time)
        if let held, held.unheld { return not(.noHold) }
        saidCost = nil
        events.append(.started(Start(raid: page.raid, cost: page.cost, time: time, berserk: berserk)))
        return page.unsure ? events + [.noCoinRead(raid: page.raid, cost: page.cost)] : events
    }

    private mutating func forget(before time: Date) {
        costs.removeAll { $0.seen < time }
        lists.removeAll { $0 < time }
        settled.removeAll { $0 < time }
    }

    /// The listed name that was read: the one with the same letters, else the only nearest one with at most one
    /// misread letter in six. Nil for a raid the list does not know, or cannot tell from another.
    private func listed(_ read: String) -> String? {
        let letters = War.letters(read)
        if let name = names[letters] { return name }
        let near = names.compactMap { key, name in
            let apart = Self.distance(letters, key)
            return apart <= max(letters.count, key.count) / 6 ? (apart: apart, name: name) : nil
        }.sorted { $0.apart < $1.apart }
        guard let best = near.first, near.count == 1 || near[1].apart > best.apart else { return nil }
        return best.name
    }

    /// Whether two corrected names are of one raid. Two listed names are two raids, however alike.
    private func same(_ a: String, _ b: String) -> Bool {
        let (a, b) = (War.letters(a), War.letters(b))
        if a == b { return true }
        if names[a] != nil, names[b] != nil { return false }
        return Self.distance(a, b) <= max(a.count, b.count) / 6
    }

    /// Letters added, removed or changed between two texts.
    static func distance(_ a: String, _ b: String) -> Int {
        let b = Array(b)
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                (diagonal, row[j + 1]) = (row[j + 1], min(row[j + 1] + 1, row[j] + 1, diagonal + (x == y ? 0 : 1)))
            }
        }
        return row[b.count]
    }

    /// The number before "orns", and whether anything was read between "Costs:" and it: the coin as a sign or a digit.
    /// CostLine writes a coin read as a digit as a sign where the picture shows it; a line without the picture can still
    /// say 9 650 for 650 orns. A leading zero is a misreading.
    private static func cost(_ line: String) -> (orns: Int, signed: Bool)? {
        guard let number = line.range(of: #"(?<!\d)[1-9]\d{0,2}(?: ?\d{3})*(?= ?orns)"#, options: .regularExpression),
              let orns = Int(line[number].filter { $0 != " " }) else { return nil }
        let before = line[..<number.lowerBound].replacingOccurrences(of: "Costs:", with: "")
        return (orns, !before.allSatisfy(\.isWhitespace))
    }

    /// The cost most reads gave, the smaller of two read equally often. A number of four digits that only lacks a sign
    /// is left out when its last three were read after one: its first digit was the coin, however often it was read so.
    /// A page never read with a sign cannot be told apart this way.
    private static func most(_ costs: [Int: Int], signed: Set<Int>) -> Int {
        costs.filter { cost, _ in !(1_000..<10_000 ~= cost && !signed.contains(cost) && signed.contains(cost % 1_000)) }
            .max { ($0.value, $1.key) < ($1.value, $0.key) }!.key
    }
}

extension RaidReader {
    public enum Reason: Equatable {
        case noCostPage, limitPassed, noHold, otherName(String)
    }

    public enum Event: Equatable {
        case renamed(read: String, raid: String)
        case costPage(raid: String, cost: Int)
        case startedPage(raid: String)
        case started(Start)
        /// What was seen of the button's orange before a started page.
        case held(raid: String, RaidHold.Seen)
        case notCounted(raid: String, Reason)
        /// A counted cost of four digits that no look had a coin's sign before: its first digit may be the coin.
        case noCoinRead(raid: String, cost: Int)
    }
}
