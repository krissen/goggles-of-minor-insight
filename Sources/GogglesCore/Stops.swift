// Stops in a scrolled page: the screen is looked at often, and where it stays the same for a moment it stands
// still. One look is kept of each stop.

import Foundation

public struct StopDetector {
    /// Two looks of the same still page differ less than this, as a part of full scale.
    public var limit: Double
    /// How long the page has to stay under the limit to count as a stop, in seconds.
    public var hold: Double

    private var last: (time: Double, grey: [UInt8])?
    private var still: Double?
    private var told = false
    private var kept: [UInt8]?

    public init(limit: Double = 0.005, hold: Double = 0.25) {
        (self.limit, self.hold) = (limit, hold)
    }

    /// The mean difference of two pictures of the same size, 0 to 1. Pictures of different sizes differ in all.
    public static func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        var sum = 0
        for i in a.indices { sum += abs(Int(a[i]) - Int(b[i])) }
        return Double(sum) / Double(a.count) / 255
    }

    /// True once for each stop: the page has stayed still for long enough, and is not as it was at the stop kept last.
    public mutating func take(_ grey: [UInt8], at time: Double) -> Bool {
        defer { last = (time, grey) }
        guard let last, Self.difference(grey, last.grey) < limit else {
            (still, told) = (nil, false)
            return false
        }
        let since = still ?? last.time
        still = since
        // A hair of slack: times that are a step apart do not add up exactly.
        guard !told, time - since >= hold - 0.001 else { return false }
        told = true
        if let kept, Self.difference(grey, kept) < limit { return false }
        kept = grey
        return true
    }
}
