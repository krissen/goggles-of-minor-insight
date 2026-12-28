// What the player has scanned of the items on a list. It is kept in the list, so that it follows the list in the
// file of all data and goes when the list goes; a list shared with others leaves it behind.

/// The scans of one item of a list.
public struct Sighting: Codable, Equatable {
    /// The day of the last scan.
    public var day: String
    /// The quality at the last scan, and of the best piece scanned. More than one quality can give the same stats,
    /// so a quality is a range. Nil where the stats give none: a celestial item, or one whose adornments were not read.
    public var quality, best: ClosedRange<Int>?
    /// The stats of the best piece, for a list that does not go by quality.
    public var bestStats: [String: Int]?
    /// The name the template gave the item and what was on it at the last scan, so that the next item does not
    /// take them away. Nil where the adornments were not read, and in scans kept before this was.
    public var name: String?
    public var wearing: Adornments.Wearing?

    public init(day: String, quality: ClosedRange<Int>? = nil, stats: [String: Int] = [:], name: String? = nil, wearing: Adornments.Wearing? = nil) {
        (self.name, self.wearing) = (name, wearing)
        (self.day, self.quality, best, bestStats) = (day, quality, quality, quality == nil ? nil : stats)
    }
}

extension Wishlist {
    /// Whether a piece is better than the best so far, of an item on this list.
    func prefers(_ new: Sighting, over old: Sighting, of item: String) -> Bool {
        // A list that wants a stat low goes by the stats, as it does between two adornments.
        if let entry = entries(for: item).first, rule(for: entry).lowFirst != nil, let mine = new.bestStats, let theirs = old.bestStats {
            return rule(for: entry).prefers((nil, mine), over: (nil, theirs))
        }
        guard let new = new.best, let old = old.best else { return new.best != nil }
        return (new.upperBound, new.lowerBound) > (old.upperBound, old.lowerBound)
    }

    /// Takes in a scan, or a sighting from another copy of the list: the later day and its quality, the better best.
    mutating func take(_ sighting: Sighting, of item: String) {
        guard let kept = scans?[item] else {
            scans = (scans ?? [:]).merging([item: sighting]) { $1 }
            return
        }
        var result = sighting.day < kept.day ? kept : sighting
        // A scan that did not come to the adornments says nothing about them.
        result.wearing = result.wearing ?? sighting.wearing ?? kept.wearing
        let better = prefers(sighting, over: kept, of: item) ? sighting : kept
        (result.best, result.bestStats) = (better.best, better.bestStats)
        scans?[item] = result
    }

    /// The list as another player gets it: without what this one has scanned.
    public var shared: Wishlist {
        var list = self
        (list.scans, list.muted) = (nil, nil)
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
