/// When an item on a wishlist was last scanned, and at what quality.
public struct Sighting: Codable, Equatable {
    public var day: String
    /// The quality last made out, and the highest so far. Nil while none has been: an item whose stats give no
    /// single quality yet, or a celestial one, which has none.
    public var quality, best: Int?

    public init(day: String, quality: Int? = nil, best: Int? = nil) {
        (self.day, self.quality, self.best) = (day, quality, best ?? quality)
    }

    /// The two as one: the later day and its quality, the higher best. A scan without a quality keeps the one before.
    public func taking(_ other: Sighting) -> Sighting {
        let (old, new) = other.day < day ? (other, self) : (self, other)
        return Sighting(day: new.day, quality: new.quality ?? old.quality, best: [old.best, new.best].compactMap { $0 }.max())
    }
}

extension [String: Sighting] {
    /// Keyed by the item's id in the catalog.
    public mutating func take(_ sighting: Sighting, of item: String) {
        self[item] = self[item]?.taking(sighting) ?? sighting
    }
}
