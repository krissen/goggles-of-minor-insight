import Foundation

/// A notice or a vibration long after it was due tells of a screen the player has left: it is not sent as news.
public enum Lateness {
    /// Set from the phone's logs, with `tools/measure_readings.py --late`: a slow phone's honest sends stay under
    /// 20 s, and those of a backlog or of an app that stood still were 32 to 128 s.
    public static let limit: TimeInterval = 30

    /// How many seconds old, when that is too old to send; nil when it is in time, as also after the clock was set back.
    public static func tooOld(due: Date, now: Date = Date()) -> Int? {
        let age = now.timeIntervalSince(due)
        return age > limit ? Int(age) : nil
    }
}

/// When the app last stood still. A notification of what waited its turn in a queue is not old for that, only when the
/// app was not running meanwhile.
public struct Standstill {
    private var last: Date?, ended: Date?

    public init() {}

    /// The app is running now. Call it as work gets done: more than `Lateness.limit` between two calls is standing still.
    public mutating func mark(_ now: Date = Date()) {
        if let last, now.timeIntervalSince(last) > Lateness.limit { ended = now }
        last = now
    }

    /// What a queued notification of `seen` is due by: now, unless the app has stood still until well after that.
    public mutating func due(queued seen: Date, now: Date = Date()) -> Date {
        mark(now)
        guard let ended, ended.timeIntervalSince(seen) > Lateness.limit else { return now }
        return seen
    }
}
