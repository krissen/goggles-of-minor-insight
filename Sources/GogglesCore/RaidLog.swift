import Foundation

/// What the player's kingdom raids have cost: an entry a raid, sums by day, week and month, and an allowance
/// that is noticed when a period's sum goes past it.
public struct RaidLog: Codable, Equatable {
    public enum Unit: String, Codable { case orns, scrolls }
    public enum Period: String, Codable, CaseIterable {
        case day, week, month

        fileprivate var component: Calendar.Component {
            switch self {
            case .day: .day
            case .week: .weekOfYear
            case .month: .month
            }
        }

        public func interval(of date: Date, calendar: Calendar) -> DateInterval {
            calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 0)
        }

        /// The start of the period `count` periods away. From its start, since a month on from the 31st can be no day.
        public func step(_ count: Int, from date: Date, calendar: Calendar) -> Date {
            calendar.date(byAdding: component, value: count, to: interval(of: date, calendar: calendar).start) ?? date
        }
    }

    public struct Entry: Codable, Equatable, Identifiable {
        public var id: UUID
        public var date: Date
        public var raid: String
        /// What the whole raid cost, also when it is shared, a Duo.
        public var cost: Int
        public var unit: Unit
        /// Whether another player shares the cost. Only one starts the raid.
        public var duo: Bool
        public var byHand: Bool
        public var berserk: Bool
        /// The player's own part. A decimal, so that half of an odd cost is exact and sums lose nothing.
        public var share: Decimal { duo ? Decimal(cost) / 2 : Decimal(cost) }
        /// The game writes the names of raids in capitals only. A listed name has the list's spelling.
        public var name: String { byHand || raid != raid.uppercased() ? raid : raid.capitalized }

        public init(id: UUID = UUID(), date: Date, raid: String, cost: Int, unit: Unit = .orns, duo: Bool = false, byHand: Bool = false, berserk: Bool = false) {
            (self.id, self.date, self.raid, self.cost, self.unit, self.duo, self.byHand) = (id, date, raid, cost, unit, duo, byHand)
            self.berserk = berserk
        }
    }

    /// Orns a period may take before the player is told.
    public struct Allowance: Codable, Equatable {
        public var amount: Int
        public var period: Period

        public init(amount: Int, period: Period) {
            (self.amount, self.period) = (amount, period)
        }
    }

    public struct Passed: Equatable {
        public let allowance: Allowance
        public let sum: Decimal
    }

    /// The raids between two resets.
    public struct Span: Equatable {
        /// The reset it began with, nil for the first, and the one it ended with, nil for the one going on.
        public let start, end: Date?
        public let entries: [Entry]
    }

    /// The views the Raids page offers, each chosen behind the gear.
    public enum Pane: String, CaseIterable {
        case day, week, month, period, total

        public var key: String { "raidView-\(rawValue)" }
        public func isOn(in defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: key) as? Bool ?? onByDefault }
        public var onByDefault: Bool { self != .week && self != .month }
    }

    /// The order of the rows of a kind, chosen behind the gear: one for the days, one for Period and Total.
    public enum Order: String, CaseIterable {
        case latest, most, spent, alphabetical

        public static let dayKey = "raidOrderInDay", spanKey = "raidOrderInPeriod"

        func precedes(_ a: Kind, _ b: Kind) -> Bool {
            let (first, second) = (a.entries.first?.date ?? .distantPast, b.entries.first?.date ?? .distantPast)
            switch self {
            case .latest: if first != second { return first > second }
            case .most: if a.count != b.count { return a.count > b.count }
            case .spent:
                if a.sum != b.sum { return a.sum > b.sum }
                if first != second { return first > second }
            case .alphabetical:
                let byName = a.name.localizedStandardCompare(b.name)
                if byName != .orderedSame { return byName == .orderedAscending }
            }
            return (a.name, a.unit.rawValue) < (b.name, b.unit.rawValue)
        }
    }

    /// The raids of one name among some raids.
    public struct Kind: Identifiable, Equatable {
        public let name: String
        public let unit: Unit
        public let count: Int
        /// The player's part of all of them.
        public let sum: Decimal
        /// The player's part of each, nil when they differ, as with a Duo among them.
        public let share: Decimal?
        /// The newest first, as many as were asked for.
        public let entries: [Entry]
        public var id: String { "\(unit.rawValue) \(name)" }
    }

    public var version = 1
    public private(set) var entries: [Entry] = []
    /// Every reset, in order. They part the periods; the calendar's sums go on across them, and no raid is deleted.
    public private(set) var resets: [Date] = []
    public var allowance: Allowance? {
        didSet { if allowance != oldValue { noticed = [] } }
    }
    /// Where Total begins to count, nil for the first raid. The raids before it are kept.
    public private(set) var totalFrom: Date?
    /// The starts of the periods the player has been told about.
    private var noticed: Set<Date> = []

    public init() {}

    /// Whether a new raid is taken to be a Duo.
    public static let duoKey = "raidsDuo"

    /// Whether raids are counted. Off until the player turns it on.
    public static let key = "part-raids"
    public static func isOn(in defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: key) as? Bool ?? false }

    /// Not nil when this entry takes its period's sum past the allowance, once a period.
    public mutating func add(_ entry: Entry, calendar: Calendar) -> Passed? {
        entries.append(entry)
        return passed(by: entry, calendar: calendar)
    }

    /// Marks a raid as Duo or Single. Single can take the sum past the allowance.
    public mutating func mark(_ id: UUID, duo: Bool, calendar: Calendar) -> Passed? {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return nil }
        entries[i].duo = duo
        return passed(by: entries[i], calendar: calendar)
    }

    public mutating func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
    }

    public mutating func reset(at time: Date) {
        resets = (resets + [time]).sorted()
    }

    /// Leaves the count as in a new app. The allowance is a setting and stays.
    public mutating func removeAll() {
        (entries, resets, totalFrom, noticed) = ([], [], nil, [])
    }

    /// Total counts from the start of this day.
    public mutating func restartTotal(at time: Date, calendar: Calendar) {
        totalFrom = calendar.startOfDay(for: time)
    }

    /// The raids that Total counts.
    public var counted: [Entry] {
        totalFrom.map { from in entries.filter { $0.date >= from } } ?? entries
    }

    /// A row a name, in the order asked for.
    public static func kinds(_ entries: [Entry], keeping limit: Int = .max, order: Order = .most) -> [Kind] {
        struct Key: Hashable {
            let raid: String
            let unit: Unit
            let byHand: Bool
        }
        // By the name as kept first: spelling a name as it is shown costs too much to do for every raid.
        let kept = Dictionary(grouping: entries.indices) { Key(raid: entries[$0].raid, unit: entries[$0].unit, byHand: entries[$0].byHand) }
        let named = Dictionary(grouping: kept) { "\($0.key.unit.rawValue) \(entries[$0.value[0]].name)" }
        let kinds = named.values.map { parts in
            // By time: a raid added or imported afterwards stands last in the log.
            let at = parts.flatMap(\.value).sorted { (entries[$0].date, $0) < (entries[$1].date, $1) }
            let first = entries[at[0]]
            var (sum, share) = (Decimal(0), Optional(first.share))
            for i in at {
                let own = entries[i].share
                sum += own
                if own != share { share = nil }
            }
            return Kind(name: first.name, unit: first.unit, count: at.count, sum: sum, share: share, entries: at.suffix(limit).reversed().map { entries[$0] })
        }
        return kinds.sorted(by: order.precedes)
    }

    /// The periods that the resets part, the newest first. The one going on is there also when it is empty.
    public var spans: [Span] {
        let parted = Dictionary(grouping: entries) { entry in resets.count { $0 < entry.date } }
        return (0...resets.count).reversed().compactMap { at in
            guard let raids = parted[at] ?? (at == resets.count ? [] : nil) else { return nil }
            return Span(start: at > 0 ? resets[at - 1] : nil, end: at < resets.count ? resets[at] : nil, entries: raids)
        }
    }

    /// Takes in an exported log: the raids not already here, its allowance when it has one, and its resets.
    /// Returns how many raids were added.
    public mutating func merge(_ other: RaidLog) -> Int {
        let known = Set(entries.map(\.id))
        let new = other.entries.filter { !known.contains($0.id) }
        entries = (entries + new).sorted { $0.date < $1.date }
        if let theirs = other.allowance { allowance = theirs }
        resets = Set(resets + other.resets).sorted()
        // The later of the two: a restart is not undone by a file from before it.
        totalFrom = [totalFrom, other.totalFrom].compactMap { $0 }.max()
        noticed.formUnion(other.noticed)
        return new.count
    }

    /// The player's own part of the period that holds `date`; weeks and months are the calendar's.
    public func sum(_ period: Period, of date: Date, calendar: Calendar, unit: Unit = .orns) -> Decimal {
        Self.orns(raids(period, of: date, calendar: calendar), unit: unit)
    }

    public static func orns(_ entries: [Entry], unit: Unit = .orns) -> Decimal {
        entries.filter { $0.unit == unit }.reduce(0) { $0 + $1.share }
    }

    /// The days with raids of the period that holds `date`, and the raids of each, the newest first.
    public func days(_ period: Period, of date: Date, calendar: Calendar) -> [(day: Date, entries: [Entry])] {
        Dictionary(grouping: raids(period, of: date, calendar: calendar)) { calendar.startOfDay(for: $0.date) }
            .map { ($0, $1.sorted { $0.date > $1.date }) }.sorted { $0.0 > $1.0 }
    }

    private func raids(_ period: Period, of date: Date, calendar: Calendar) -> [Entry] {
        let span = period.interval(of: date, calendar: calendar)
        return entries.filter { $0.date >= span.start && $0.date < span.end }
    }

    private mutating func passed(by entry: Entry, calendar: Calendar) -> Passed? {
        guard let allowance, entry.unit == .orns else { return nil }
        let start = allowance.period.interval(of: entry.date, calendar: calendar).start
        guard !noticed.contains(start) else { return nil }
        let sum = sum(allowance.period, of: entry.date, calendar: calendar)
        guard sum > Decimal(allowance.amount) else { return nil }
        noticed.insert(start)
        return Passed(allowance: allowance, sum: sum)
    }
}

/// The diagnostics log's lines about raids. Raid names are the game's; a name typed by hand is left out, since
/// anything can be typed there.
extension RaidReader.Event {
    public var line: String {
        switch self {
        case .costPage(let raid, let cost): "raid: cost page of \(raid), \(cost) orns"
        case .noCoinRead(let raid, let cost): "raid: \(raid), \(cost) orns: no coin read before it in any look"
        case .startedPage(let raid): "raid: started page of \(raid)"
        case .renamed(let read, let raid): "raid: name read as \(read), taken as \(raid)"
        case .started(let start): "raid: counted \(start.raid), \(start.cost) orns\(start.berserk ? ", berserk" : "")"
        case .held(let raid, let seen):
            "raid: hold on \(raid): " + (seen.orange == 0 ? "no orange, \(seen.looks) looks"
                : String(format: "orange in %d of %d looks, up to %d %%, from %.1f to %.1f s before its started page was seen",
                         seen.orange, seen.looks, Int(seen.most * 100), seen.first, seen.last))
                + String(format: ", at most %.1f s between looks", seen.gap) + (seen.orange > 0 || seen.unheld ? "" : ", so a hold can have been missed")
        case .notCounted(let raid, .noCostPage): "raid: \(raid) not counted: no cost page read before it"
        case .notCounted(let raid, .otherName(let other)): "raid: \(raid) not counted: the cost page was of \(other)"
        case .notCounted(let raid, .noHold): "raid: \(raid) not counted: START RAID was not seen held, so another player may have started it"
        case .notCounted(let raid, .limitPassed):
            "raid: \(raid) not counted: more than \(Int(RaidReader.limit)) s since its cost page was read"
        }
    }
}

extension RaidLog {
    public static func addedLine(_ entry: Entry) -> String {
        "raid: added by hand, \(entry.cost) \(entry.unit.rawValue)\(entry.duo ? ", Duo" : "")"
    }

    public static func markedLine(_ entry: Entry) -> String {
        "raid: marked \(entry.duo ? "Duo" : "Single"), \(entry.cost) \(entry.unit.rawValue)"
    }

    public static func removedLine(_ entry: Entry) -> String { "raid: removed, \(entry.cost) \(entry.unit.rawValue)" }

    public static let resetLine = "raid: a new period was started"

    public static let totalLine = "raid: the total was started again"
    public static let removedAllLine = "raid: all raids were removed"

    public static func passedLine(_ passed: Passed) -> String {
        "raid: the allowance of \(passed.allowance.amount) orns a \(passed.allowance.period.rawValue) is passed, at \(passed.sum)"
    }
}
