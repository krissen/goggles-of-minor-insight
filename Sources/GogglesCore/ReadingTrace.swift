// What one text reading of a picture took, and where: written to the log to tell a reading that waits from one
// that works.

import Foundation

public struct ReadingRecord: Equatable {
    public var kind: String
    public var number = 0
    /// What the picture turned out to show.
    public var screen = "other"
    /// From when the picture was on screen to when its reading began. Nil for a screenshot.
    public var ageMs: Int?
    public var waiting = 0
    /// Making the image, Vision's own work, and what the app did with the text. `cpuMs` is the processor time of the
    /// whole app during Vision's work.
    public var imageMs = 0, performMs = 0, cpuMs = 0, afterMs = 0
    /// What `afterMs` went to, "file 12": the parts that were timed, in the order they first ran.
    public var parts: [String] = []
    /// From the start of Vision's work to its first word of progress. Nil when it gave none.
    public var firstProgressMs: Int?
    public var width = 0, height = 0
    public var input = "CIImage"
    public var app = "active"
    public var thermal = 0
    public var lowPower = false
    public var availableMB = 0, footprintMB = 0
    /// Milliseconds since the reading before ended, and seconds since the rest.
    public var sinceReadingMs: Int?
    public var sinceInstall = 0, sinceLaunch = 0, sinceCapture = 0
    public var queue = ""
    public var variations: [String] = []
    /// The domain and number of the error of a reading Vision refused or gave up.
    public var error: String?

    public init(kind: String) { self.kind = kind }

    public var totalMs: Int { imageMs + performMs + afterMs }

    /// What the phone was about, as far as the app can tell.
    public var state: String {
        "app \(app), thermal \(thermal), low power \(lowPower ? "on" : "off"), \(availableMB) MB left, \(footprintMB) MB used"
    }

    public var line: String {
        let age = ageMs.map { "age \($0) ms, " } ?? ""
        let since = sinceReadingMs.map { "\($0) ms since the last, " } ?? ""
        let progress = firstProgressMs.map { ", first progress \($0)" } ?? ""
        let went = parts.isEmpty ? "" : " (\(parts.joined(separator: ", ")))"
        return "reading \(number): \(kind), \(screen), \(totalMs) ms\(error.map { ", failed with \($0)" } ?? ""); "
            + "\(age)\(waiting) waiting; image \(imageMs), vision \(performMs) (cpu \(cpuMs)\(progress)), after \(afterMs)\(went); \(width)x\(height) \(input); "
            + "\(state); "
            + "\(since)\(sinceInstall) s since install, \(sinceLaunch) s since launch, \(sinceCapture) s since capture; "
            + "queue \(queue), \(variations.isEmpty ? "no variations" : variations.joined(separator: " and "))"
    }
}

/// What a share sheet's choice was, without saying which app or whom: the identifier it gives names the app.
public func shareOutcome(activity: String?, done: Bool) -> String {
    let kind: String? = activity.map {
        switch $0 {
        case "com.apple.UIKit.activity.SaveToCameraRoll": "save image"
        case "com.apple.UIKit.activity.CopyToPasteboard": "copy"
        case "com.apple.DocumentManagerUICore.SaveToFiles", "com.apple.CloudDocsUI.AddToiCloudDrive": "save to files"
        default: "another app"
        }
    }
    return (done ? "done" : "cancelled") + (kind.map { ", \($0)" } ?? "")
}

/// Says once when readings turn slow while waiting rather than working, and once when they are back. Slow is a second
/// or more of Vision's work with less than two thirds of it spent by the processor; on the phone a reading as usual
/// takes under 0.7 s, with about as much processor time as time.
public struct SlowReadings {
    public enum Change: Equatable {
        case slow
        /// Back after so many seconds, in which so many readings were slow.
        case back(after: Int, slow: Int)
    }
    /// Two slow ones in a row begin an episode, and three under a second in a row end it: one alone says little.
    private var row = 0, count = 0
    private var since: Date?
    public init() {}

    public mutating func take(_ record: ReadingRecord, at now: Date) -> Change? {
        let slow = record.performMs >= 1000 && record.cpuMs * 3 < record.performMs * 2
        guard let since else {
            row = slow ? row + 1 : 0
            guard row == 2 else { return nil }
            (self.since, row, count) = (now, 0, 2)
            return .slow
        }
        if slow { count += 1 }
        row = record.performMs < 1000 ? row + 1 : 0
        guard row == 3 else { return nil }
        (self.since, row) = (nil, 0)
        return .back(after: Int(now.timeIntervalSince(since)), slow: count)
    }

    /// The seconds and the slow readings of an episode that has not ended.
    public func open(at now: Date) -> (seconds: Int, slow: Int)? { since.map { (Int(now.timeIntervalSince($0)), count) } }
}

/// The times of a capture's readings, by kind, for a line each at its end.
public struct ReadingTimes {
    private var times: [String: [Int]] = [:]
    public init() {}

    public mutating func add(_ record: ReadingRecord) { times[record.kind, default: []].append(record.totalMs) }

    public var lines: [String] {
        times.sorted { $0.key < $1.key }.map { kind, all in
            let sorted = all.sorted()
            /// The time that `part` of the readings stayed within.
            func within(_ part: Double) -> Int { sorted[max(Int((part * Double(sorted.count)).rounded(.up)) - 1, 0)] }
            return "readings, \(kind): \(sorted.count), median \(within(0.5)) ms, p90 \(within(0.9)) ms, longest \(sorted[sorted.count - 1]) ms"
        }
    }
}
