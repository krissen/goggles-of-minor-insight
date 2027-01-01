import Foundation

/// Tells from the game's texts that the player started a kingdom raid: the raid's page with its cost, then within
/// `limit` seconds the same raid's page as started. docs/developer/prior-art.md says how this was measured.
public struct RaidReader {
    public struct Start: Equatable {
        public let raid: String
        public let cost: Int
        public let time: Date
        public let berserk: Bool
    }

    /// From the last read of the cost page to the first of the started page.
    public static let limit: TimeInterval = 10

    /// The raid of the cost page read last, while its start can still follow.
    private var pending: (raid: String, seen: Date, costs: [Int: Int])?
    /// When the list was last seen or a start counted: a cost page from before that is read too late to count.
    private var cleared = Date.distantPast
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

    /// Until when a read cost page can still be followed by its start.
    public var startBy: Date? { pending.map { $0.seen + Self.limit } }

    /// True while a read cost page can still be followed by its start: the time to read fast.
    public func awaitsStart(at time: Date) -> Bool {
        pending.map { time.timeIntervalSince($0.seen) <= Self.limit } ?? false
    }

    /// What one read of the screen's lines, in reading order, changes. At most one `started` for one start. `time` is
    /// when the screen was seen: a kept stop can be read after newer frames.
    public mutating func read(_ lines: [String], at time: Date) -> [Event] {
        if lines.contains(where: { $0.contains("KINGDOM RAIDS") }) {
            (cleared, renamed) = (max(cleared, time), nil)
            if let pending, pending.seen > time { return [] }
            (pending, saidCost, showing) = (nil, nil, nil)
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
            return said + started(raid, berserk: read != title, at: time)
        }
        showing = nil
        guard lines.contains(where: { $0.contains("START RAID") }), let cost = lines.lazy.compactMap(Self.cost).first else { return said }
        guard time > cleared, pending.map({ time >= $0.seen }) ?? true else { return said }
        if let old = pending, same(old.raid, raid), time.timeIntervalSince(old.seen) <= Self.limit {
            pending = (old.raid, time, old.costs.merging([cost: 1], uniquingKeysWith: +))
        } else {
            pending = (raid, time, [cost: 1])
            saidCost = nil
        }
        let most = Self.most(pending!.costs)
        guard saidCost?.cost != most else { return said }
        saidCost = (pending!.raid, most)
        return said + [.costPage(raid: pending!.raid, cost: most)]
    }

    private mutating func started(_ raid: String, berserk: Bool, at time: Date) -> [Event] {
        let new = showing.map { !same($0, raid) } ?? true
        showing = raid
        var events: [Event] = new ? [.startedPage(raid: raid)] : []
        guard let cost = pending else { return new ? events + [.notCounted(raid: raid, .noCostPage)] : events }
        guard same(cost.raid, raid) else { return new ? events + [.notCounted(raid: raid, .otherName(cost.raid))] : events }
        // A kept stop can be read late, and show what was on the screen before the cost page.
        guard time >= cost.seen else { return events }
        if time.timeIntervalSince(cost.seen) <= Self.limit {
            events.append(.started(Start(raid: cost.raid, cost: Self.most(cost.costs), time: time, berserk: berserk)))
            cleared = max(cleared, time)
        } else {
            events.append(.notCounted(raid: raid, .limitPassed))
        }
        (pending, saidCost) = (nil, nil)
        return events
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
    private static func distance(_ a: String, _ b: String) -> Int {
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

    /// The number before "orns". The coin in front of it is read as a sign, or now and then as a digit, which the
    /// other reads of the page outvote. A leading zero is a misreading too.
    private static func cost(_ line: String) -> Int? {
        line.range(of: #"(?<!\d)[1-9]\d{0,2}(?: ?\d{3})*(?= ?orns)"#, options: .regularExpression)
            .flatMap { Int(line[$0].filter { $0 != " " }) }
    }

    /// The cost most reads gave, the smaller of two read equally often: a coin read as a digit makes it larger.
    private static func most(_ costs: [Int: Int]) -> Int {
        costs.max { ($0.value, $1.key) < ($1.value, $0.key) }!.key
    }
}

extension RaidReader {
    public enum Reason: Equatable {
        case noCostPage, limitPassed, otherName(String)
    }

    public enum Event: Equatable {
        case renamed(read: String, raid: String)
        case costPage(raid: String, cost: Int)
        case startedPage(raid: String)
        case started(Start)
        case notCounted(raid: String, Reason)
    }
}
