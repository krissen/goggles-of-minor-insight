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
