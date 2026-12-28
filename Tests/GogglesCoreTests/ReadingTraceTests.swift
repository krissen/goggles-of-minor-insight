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
}
