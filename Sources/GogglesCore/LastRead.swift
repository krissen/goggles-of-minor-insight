// What Start says of the last reading of each thing the app scans for.

import Foundation

/// What was read last of one thing, or, when that reading is unfinished, what is left to do in the game.
public struct LastRead: Equatable {
    public let what: String
    /// `what` is something left to do.
    public let isLeft: Bool
    let date: Date
    /// False when only the day is known.
    let timed: Bool

    init(_ what: String, isLeft: Bool, date: Date, timed: Bool = true) { (self.what, self.isLeft, self.date, self.timed) = (what, isLeft, date, timed) }

    /// "today 14:32", "yesterday" or "28 Dec 10:41", with the year when it is another.
    public func when(now: Date, calendar: Calendar = .current) -> String {
        let time = timed ? date.formatted(date: .omitted, time: .shortened) : nil
        if calendar.isDate(date, inSameDayAs: now) { return time.map { String(localized: "today \($0)") } ?? String(localized: "today") }
        if let before = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: before) {
            return time.map { String(localized: "yesterday \($0)") } ?? String(localized: "yesterday")
        }
        let day = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return [date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? day : day.year()), time].compactMap { $0 }.joined(separator: " ")
    }
}

/// The item read last, kept so that Start can name it after the app has been closed.
public struct LastItem: Codable, Equatable {
    public var name: String
    /// Nil for an outcome that only a later build has.
    public var outcome: ItemOutcome? { ItemOutcome(rawValue: became) }
    private var became: String
    public var read: Date
    private static let key = "lastItem"

    public init(name: String, outcome: ItemOutcome, read: Date) { (self.name, became, self.read) = (name, outcome.rawValue, read) }

    public static func load(from defaults: UserDefaults = .standard) -> LastItem? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(LastItem.self, from: $0) }
    }

    public func save(in defaults: UserDefaults = .standard) { defaults.set(try? JSONEncoder().encode(self), forKey: Self.key) }

    /// From a file taken in, which can be older than what the phone has read since: the later of the two is kept.
    public func restore(in defaults: UserDefaults = .standard) {
        if read > Self.load(from: defaults)?.read ?? .distantPast { save(in: defaults) }
    }

    /// Unfinished while the quality waits for the adornments, which end with Slots.
    public var lastRead: LastRead {
        let left = outcome == .scroll
        return LastRead(left ? String(localized: "\(name) has no quality yet. Scroll slowly down to Slots in the game.") : name, isLeft: left, date: read)
    }
}

extension RankLog {
    /// The latest day. It is unfinished while it is today and its last section has not been seen; a day from before that was kept counts as read.
    public func lastRead(now: Date, calendar: Calendar = .current) -> LastRead? {
        guard let last = measurements.last else { return nil }
        let parts = last.day.split(separator: "-").compactMap { Int($0) }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard parts.count == 3, let day = gregorian.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        let left = last.complete == false && last.day == Self.day(of: now, in: calendar.timeZone)
        let ranked = [Self.global, Self.regional, Self.competitive].allSatisfy { last.number($0) != nil }
        let what = !left ? String(localized: "\(last.stats.count) values")
            : ranked ? String(localized: "The ranks are read. Scroll Player Record to its end in the game.")
            : String(localized: "Scroll Player Record to its end in the game.")
        return LastRead(what, isLeft: left, date: last.read ?? day, timed: last.read != nil)
    }
}

extension RaidLog {
    /// The latest raid the app has read the start of; one added by hand was not read. There is nothing left to do about one.
    public var lastRead: LastRead? {
        entries.filter { !$0.byHand }.max { $0.date < $1.date }.map {
            LastRead(String(localized: "\($0.name), \($0.share.formatted()) orns"), isLeft: false, date: $0.date)
        }
    }
}

extension WarLog {
    /// The newest war. It is unfinished until both lists are read and as long, or the war has ended: by its countdown, or
    /// by its result, which is all that a war first read after its end shows.
    public func lastRead(now: Date) -> LastRead? {
        guard let last = wars.last else { return nil }
        let (attack, defence) = last.war.sizes, ended = last.war.ended
        if last.isRead || last.war.outcome != nil || last.ends.map({ $0 <= now }) ?? false {
            let foe = last.war.theirs ?? "?"
            return LastRead(attack == defence ? String(localized: "\(foe), \(attack) pairs in each list") : String(localized: "\(foe), \(attack) pairs in Attack and \(defence) in Defense"),
                            isLeft: false, date: last.read)
        }
        let left = switch (ended.contains(.attack), ended.contains(.defence)) {
        case (true, false): String(localized: "Attack is read. Scroll Defense to its end in the game.")
        case (false, true): String(localized: "Defense is read. Scroll Attack to its end in the game.")
        case (true, true) where attack < defence: String(localized: "Scroll Attack again in the game: it has fewer pairs than Defense.")
        case (true, true) where defence < attack: String(localized: "Scroll Defense again in the game: it has fewer pairs than Attack.")
        default: String(localized: "Scroll Attack and Defense to their ends in the game.")
        }
        return LastRead(left, isLeft: true, date: last.read)
    }
}
