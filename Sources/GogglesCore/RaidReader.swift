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

    public init() {}

    /// True while a read cost page can still be followed by its start: the time to read fast.
    public func awaitsStart(at time: Date) -> Bool {
        pending.map { time.timeIntervalSince($0.seen) <= Self.limit } ?? false
    }

    /// What one read of the screen's lines, in reading order, changes. At most one `started` for one start. `time` is
    /// when the screen was seen: a kept stop can be read after newer frames.
    public mutating func read(_ lines: [String], at time: Date) -> [Event] {
        if lines.contains(where: { $0.contains("KINGDOM RAIDS") }) {
            cleared = max(cleared, time)
            if let pending, pending.seen > time { return [] }
            (pending, saidCost, showing) = (nil, nil, nil)
            return []
        }
        guard let heading = lines.firstIndex(of: "Kingdom Raid"), heading + 1 < lines.count else {
            showing = nil
            return []
        }
        // A cost page can say "(BERSERK)" and its started page not, and the other way round. The started page is right.
        let title = lines[heading + 1], raid = title.replacingOccurrences(of: " (BERSERK)", with: "")
        if lines.contains(where: { $0.contains("Started:") || $0.contains("HOLD TO BATTLE") }) {
            return started(raid, berserk: raid != title, at: time)
        }
        showing = nil
        guard lines.contains(where: { $0.contains("START RAID") }), let cost = lines.lazy.compactMap(Self.cost).first else { return [] }
        guard time > cleared, pending.map({ time >= $0.seen }) ?? true else { return [] }
        if let old = pending, Self.same(old.raid, raid), time.timeIntervalSince(old.seen) <= Self.limit {
            pending = (old.raid, time, old.costs.merging([cost: 1], uniquingKeysWith: +))
        } else {
            pending = (raid, time, [cost: 1])
            saidCost = nil
        }
        let most = Self.most(pending!.costs)
        guard saidCost?.cost != most else { return [] }
        saidCost = (pending!.raid, most)
        return [.costPage(raid: pending!.raid, cost: most)]
    }

    private mutating func started(_ raid: String, berserk: Bool, at time: Date) -> [Event] {
        let new = showing.map { !Self.same($0, raid) } ?? true
        showing = raid
        var events: [Event] = new ? [.startedPage(raid: raid)] : []
        guard let cost = pending else { return new ? events + [.notCounted(raid: raid, .noCostPage)] : events }
        guard Self.same(cost.raid, raid) else { return new ? events + [.notCounted(raid: raid, .otherName(cost.raid))] : events }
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

    private static func same(_ a: String, _ b: String) -> Bool { War.letters(a) == War.letters(b) }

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
        case costPage(raid: String, cost: Int)
        case startedPage(raid: String)
        case started(Start)
        case notCounted(raid: String, Reason)
    }
}
