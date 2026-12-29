import XCTest
@testable import GogglesCore

final class ReadingTraceTests: XCTestCase {
    private func record(_ kind: String, _ ms: Int) -> ReadingRecord {
        var record = ReadingRecord(kind: kind)
        record.performMs = ms
        return record
    }

    func testMedianAndNinetiethPerKind() {
        var times = ReadingTimes()
        for ms in [1000, 100, 900, 200, 800, 300, 700, 400, 600, 500] { times.add(record("live", ms)) }
        times.add(record("stop", 12000))
        XCTAssertEqual(times.lines, ["readings, live: 10, median 500 ms, p90 900 ms, longest 1000 ms",
                                     "readings, stop: 1, median 12000 ms, p90 12000 ms, longest 12000 ms"])
    }

    func testTheLineSaysWhereTheTimeWent() {
        var reading = record("live", 1210)
        (reading.number, reading.screen, reading.ageMs, reading.waiting, reading.afterMs, reading.cpuMs) = (12, "war", 80, 1, 220, 90)
        (reading.width, reading.height, reading.app, reading.thermal, reading.availableMB, reading.footprintMB) = (1206, 2622, "background", 1, 900, 210)
        (reading.sinceReadingMs, reading.sinceInstall, reading.sinceLaunch, reading.sinceCapture, reading.queue) = (300, 5000, 400, 60, "default")
        XCTAssertEqual(reading.line, "reading 12: live, war, 1430 ms; age 80 ms, 1 waiting; image 0, vision 1210 (cpu 90), after 220; 1206x2622 CIImage; "
            + "app background, thermal 1, low power off, 900 MB left, 210 MB used; 300 ms since the last, 5000 s since install, 400 s since launch, 60 s since capture; "
            + "queue default, no variations")
        (reading.firstProgressMs, reading.parts) = (700, ["marks 40", "file 12"])
        XCTAssertTrue(reading.line.contains("vision 1210 (cpu 90, first progress 700), after 220 (marks 40, file 12); "))
        (reading.ageMs, reading.sinceReadingMs, reading.error, reading.variations) = (nil, nil, "com.apple.Vision 9", ["cpu", "pixel buffer"])
        XCTAssertTrue(reading.line.hasPrefix("reading 12: live, war, 1430 ms, failed with com.apple.Vision 9; 1 waiting;"))
        XCTAssertTrue(reading.line.hasSuffix("queue default, cpu and pixel buffer"))
    }

    /// The times of the phone's captures of 2026-12-28: a reading waits far longer than the processor works.
    func testSlowReadingsAreSaidOnceAndOnceWhenTheyAreOver() {
        var slow = SlowReadings()
        let start = Date(timeIntervalSince1970: 0)
        func take(_ vision: Int, _ cpu: Int, _ at: Double) -> SlowReadings.Change? {
            var reading = ReadingRecord(kind: "stop")
            (reading.performMs, reading.cpuMs) = (vision, cpu)
            return slow.take(reading, at: start + at)
        }
        XCTAssertNil(take(400, 500, 0))
        XCTAssertNil(take(1142, 307, 1), "one alone says little")
        XCTAssertNil(take(277, 96, 2))
        XCTAssertNil(take(3504, 597, 3))
        XCTAssertEqual(take(6918, 592, 10), .slow)
        XCTAssertNil(take(3495, 511, 15))
        XCTAssertNil(take(1103, 846, 16), "slow, but working: neither way")
        XCTAssertNil(take(259, 308, 17))
        XCTAssertNil(take(147, 180, 18))
        XCTAssertEqual(slow.open(at: start + 18)?.slow, 3)
        XCTAssertEqual(take(214, 241, 20), .back(after: 10, slow: 3))
        XCTAssertNil(slow.open(at: start + 21))
    }

    func testAShareSaysWhatKindItWasAndNotWhere() {
        XCTAssertEqual(shareOutcome(activity: nil, done: false), "cancelled")
        XCTAssertEqual(shareOutcome(activity: "com.apple.UIKit.activity.SaveToCameraRoll", done: true), "done, save image")
        XCTAssertEqual(shareOutcome(activity: "com.apple.DocumentManagerUICore.SaveToFiles", done: true), "done, save to files")
        XCTAssertEqual(shareOutcome(activity: "net.example.chat.share", done: false), "cancelled, another app")
    }
}
