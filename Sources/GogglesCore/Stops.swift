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

    public init(limit: Double = 0.005, hold: Double = 0.2) {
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
    /// A page that differs from that one only in its top third has not been scrolled: a tall banner lies over it, or
    /// has left it.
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
        // The bottom two thirds: the pictures are rows from the top, so these are the end of the array.
        if let kept, Self.difference(grey, kept) < limit || Self.difference(Array(grey.suffix(grey.count * 2 / 3)), Array(kept.suffix(grey.count * 2 / 3))) < limit { return false }
        kept = grey
        return true
    }
}

/// The stops of a page and the kept frames that wait to be read. The reading may lag behind the player, who is told
/// when it has caught up, and when stops were passed over while there was no room to keep them.
public struct StopReader {
    /// A kept frame is a whole screen, some 13 MB.
    public static let room = 8
    public var detector = StopDetector()
    public private(set) var waiting = 0
    /// Stops seen while there was no room, and not taken since.
    public private(set) var missed = 0
    /// Follows the page while there is no room, so that the detector itself takes nothing it cannot keep.
    private var watch: StopDetector?
    private var passed: [UInt8]?
    private var lagged = false
    private var stops = 0

    public init() {}

    /// Reads a kept frame once, and says whether it is of the page. Another screen's text is handed on to what
    /// reads other screens, unless a newer frame has been read since this one was seen.
    public static func read<Text>(seen: Date, lastRead: Date, recognise: () -> Text, page: (Text) -> Bool, other: (Text) -> Void) -> Bool {
        let text = recognise()
        if page(text) { return true }
        if lastRead < seen { other(text) }
        return false
    }

    /// A new capture: nothing is held of the page, and the frames that wait still do.
    public mutating func restart() {
        (detector, watch, passed, missed) = (StopDetector(), nil, nil, 0)
    }

    public enum Look: Equatable { case nothing, keep, passed }

    /// One look at the screen. `keep` says to keep the frame for reading, which then waits until `read`, and `passed`
    /// that a stop was seen for which there is no room. That stop is taken when room comes, if the page still stands.
    public mutating func look(_ grey: [UInt8], at time: Double) -> Look {
        guard waiting < Self.room else {
            var watching = watch ?? detector
            defer { watch = watching }
            guard watching.take(grey, at: time) else { return .nothing }
            (passed, missed) = (grey, missed + 1)
            return .passed
        }
        watch = nil
        guard detector.take(grey, at: time) else { return .nothing }
        if let passed, StopDetector.difference(grey, passed) < detector.limit { missed -= 1 }
        passed = nil
        waiting += 1
        lagged = lagged || waiting > 1
        return .keep
    }

    /// A frame that was to be kept could not be.
    public mutating func lose() {
        waiting = max(waiting - 1, 0)
        missed += 1
    }

    /// One frame is read, and `counted` says whether it was of the page. When no more wait, gives what there is to
    /// tell: a reading that had fallen behind has caught up, or stops were passed over.
    public mutating func read(counted: Bool) -> (stops: Int, missed: Int)? {
        waiting = max(waiting - 1, 0)
        if counted { stops += 1 }
        guard waiting == 0 else { return nil }
        let tell = (stops: stops, missed: missed)
        let say = missed > 0 || lagged && stops > 0
        (lagged, stops, missed, passed) = (false, 0, 0, nil)
        return say ? tell : nil
    }
}
