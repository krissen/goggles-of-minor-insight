// What the player has scanned of the items on a list. It is kept in the list, so that it follows the list in the
// file of all data and goes when the list goes; a list shared with others leaves it behind.

/// One copy of an item, as its last scan showed it.
public struct ScannedCopy: Codable, Equatable {
    public var day: String
    /// Nil where the level line was not read for certain.
    public var level: Int?
    public var stats: [String: Int]?
    public var quality: ClosedRange<Int>?
    /// The name the template gave it and what was on it. `wearing` is nil where no scan came to the adornments.
    public var name: String?
    public var wearing: Adornments.Wearing?

    public init(day: String, level: Int? = nil, stats: [String: Int]? = nil, quality: ClosedRange<Int>? = nil, name: String? = nil,
                wearing: Adornments.Wearing? = nil) {
        (self.day, self.level, self.stats, self.quality, self.name, self.wearing) = (day, level, stats, quality, name, wearing)
    }

    /// Whether two readings are of one copy: the same level, no statistic that differs, and the same adornments.
    /// What one reading did not come to says nothing. Two copies alike in all of it are one here.
    func matches(_ other: ScannedCopy) -> Bool {
        if let level, let theirs = other.level, level != theirs { return false }
        if let wearing, let theirs = other.wearing, Self.worn(wearing) != Self.worn(theirs) { return false }
        guard let stats, !stats.isEmpty, let theirs = other.stats, !theirs.isEmpty else { return name == other.name }
        let shared = Set(stats.keys).intersection(theirs.keys)
        return !shared.isEmpty && shared.allSatisfy { stats[$0] == theirs[$0] }
    }

    private static func worn(_ wearing: Adornments.Wearing) -> [String] {
        wearing.worn.map { "\($0.count) \($0.quality ?? "") \($0.name)" }.sorted()
    }

    /// The later reading of one copy, with what only the earlier one came to.
    func followed(by later: ScannedCopy) -> ScannedCopy {
        var result = later
        result.level = later.level ?? level
        result.stats = (stats ?? [:]).merging(later.stats ?? [:]) { $1 }
        result.quality = later.quality ?? quality
        result.wearing = later.wearing ?? wearing
        return result
    }
}

/// Which copies of an item a list holds on to when more have been scanned than it keeps.
public enum CopiesKept: String, Codable, CaseIterable {
    case best, worst, recent

    /// The copies in the order this rule prefers them; `copies` has the last seen last. One without a quality cannot
    /// be compared and comes after those that have one.
    public func ranked(_ copies: [ScannedCopy]) -> [ScannedCopy] {
        copies.enumerated().sorted { a, b in
            if self != .recent {
                switch (a.element.quality, b.element.quality) {
                case let (x?, y?) where x != y:
                    let higher = (x.upperBound, x.lowerBound) > (y.upperBound, y.lowerBound)
                    return self == .best ? higher : !higher
                case (.some, nil): return true
                case (nil, .some): return false
                default: break
                }
            }
            return a.offset > b.offset
        }.map(\.element)
    }

    public static let most = 5
}

/// The scans of one item of a list.
public struct Sighting: Codable, Equatable {
    /// The day of the last scan, and of the first. `first` is nil in scans kept before it was.
    public var day: String
    public var first: String?
    /// The quality at the last scan, and of the best piece scanned. More than one quality can give the same stats,
    /// so a quality is a range. Nil where the stats give none: a celestial item, or one whose adornments were not read.
    public var quality, best: ClosedRange<Int>?
    /// The stats of the best piece, for a list that does not go by quality.
    public var bestStats: [String: Int]?
    /// How many times a copy has been seen. Nil, for once, in scans kept before it was counted.
    public var count: Int?
    /// The copies held on to, the last seen last, and the last one read, which a list may have let go.
    public var copies: [ScannedCopy]?
    public var latest: ScannedCopy?
    /// Where the only copy was kept before there were several; read, and no longer written.
    public var name: String?
    public var wearing: Adornments.Wearing?

    public init(day: String, quality: ClosedRange<Int>? = nil, stats: [String: Int] = [:], level: Int? = nil, name: String? = nil,
                wearing: Adornments.Wearing? = nil) {
        (self.day, self.quality, best, bestStats) = (day, quality, quality, quality == nil ? nil : stats)
        let copy = ScannedCopy(day: day, level: level, stats: stats, quality: quality, name: name, wearing: wearing)
        (first, count, copies, latest) = (day, 1, [copy], copy)
    }

    public var seen: Int { count ?? 1 }

    public var held: [ScannedCopy] {
        copies ?? (name.map { [ScannedCopy(day: day, quality: quality, name: $0, wearing: wearing)] } ?? [])
    }
}

extension Wishlist {
    /// The list's rule, or what suits it: a build that wants a stat low is after the low copies.
    public var copiesKept: CopiesKept {
        keeps ?? (entries.contains { rule(for: $0).lowFirst != nil } ? .worst : .best)
    }

    /// Whether a piece is better than the best so far, of an item on this list.
    func prefers(_ new: Sighting, over old: Sighting, of item: String) -> Bool {
        // A list that wants a stat low goes by the stats, as it does between two adornments.
        if let entry = entries(for: item).first, rule(for: entry).lowFirst != nil, let mine = new.bestStats, let theirs = old.bestStats {
            return rule(for: entry).prefers((nil, mine), over: (nil, theirs))
        }
        guard let new = new.best, let old = old.best else { return new.best != nil }
        return (new.upperBound, new.lowerBound) > (old.upperBound, old.lowerBound)
    }

    /// Takes in a scan, or with `fromFile` a sighting from another copy of the list: the later day and its quality,
    /// the better best, and the copies of both as the list's rule keeps them.
    mutating func take(_ sighting: Sighting, of item: String, fromFile: Bool = false) {
        guard let kept = scans?[item] else {
            scans = (scans ?? [:]).merging([item: sighting]) { $1 }
            return
        }
        let older = sighting.day < kept.day
        var result = older ? kept : sighting
        let better = prefers(sighting, over: kept, of: item) ? sighting : kept
        (result.best, result.bestStats) = (better.best, better.bestStats)
        var copies = kept.held, new = 0
        for copy in sighting.held {
            if let at = copies.lastIndex(where: { $0.matches(copy) }) {
                let held = copies.remove(at: at)
                copies.append(copy.day < held.day ? copy.followed(by: held) : held.followed(by: copy))
            } else {
                if kept.latest?.matches(copy) != true { new += 1 }
                copies.append(copy)
            }
        }
        // By day, and within a day in the order they were seen.
        copies = copies.enumerated().sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }.map(\.element)
        let chosen = copiesKept.ranked(copies).prefix(CopiesKept.most)
        result.copies = copies.filter(chosen.contains)
        (result.name, result.wearing) = (nil, nil)
        result.count = fromFile ? max(kept.seen, sighting.seen) : kept.seen + new
        result.first = min(kept.first ?? kept.day, sighting.first ?? sighting.day)
        result.latest = fromFile && older ? kept.latest : sighting.latest
        scans?[item] = result
    }

    /// The player takes a copy away; the count of times seen stays.
    public mutating func remove(_ copy: ScannedCopy, of item: String) {
        guard var sighting = scans?[item] else { return }
        sighting.copies = sighting.held.filter { $0 != copy }
        (sighting.name, sighting.wearing) = (nil, nil)
        scans?[item] = sighting
    }

    /// The list as another player gets it: without what this one has scanned.
    public var shared: Wishlist {
        var list = self
        (list.scans, list.muted, list.keeps) = (nil, nil, nil)
        return list
    }

    /// Whether two are one list, whatever has been scanned of either.
    public func same(as other: Wishlist) -> Bool { shared == other.shared }
}

extension [Wishlist] {
    /// Keeps a scan in every list the item is on, and says on how many.
    @discardableResult public mutating func keep(_ sighting: Sighting, of item: String) -> Int {
        var kept = 0
        for at in indices where !self[at].entries(for: item).isEmpty {
            self[at].take(sighting, of: item)
            kept += 1
        }
        return kept
    }
}
