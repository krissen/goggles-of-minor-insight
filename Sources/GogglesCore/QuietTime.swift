import Foundation

/// How long what was read to its end can be opened again without notices and signals, as chosen in the settings. 0 is never.
public enum QuietTime {
    public static let key = "quietAfterReading", standard: TimeInterval = 600
    public static let choices: [TimeInterval] = [0, 300, 600, 900, 1800, 3600]
    public static func current(in defaults: UserDefaults = .standard) -> TimeInterval { defaults.object(forKey: key) as? Double ?? standard }

    /// How long ago it was read to its end, when that is less than the quiet time.
    public static func since(_ read: Date?, at now: Date, quiet: TimeInterval = current()) -> Int? {
        read.map { now.timeIntervalSince($0) }.flatMap { (0..<quiet).contains($0) ? Int($0) : nil }
    }
}
