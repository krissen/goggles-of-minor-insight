import XCTest
@testable import GogglesCore

final class ScreenshotDayTests: XCTestCase {
    func testAPictureWithoutADateHasNoDay() {
        XCTAssertEqual(RankLog.day(exif: "2026:12:27 11:17:34"), "2026-12-27")
        for none in [nil, "", "0000:00:00 00:00:00", "2026:13:01 10:00:00", "yesterday"] {
            XCTAssertNil(RankLog.day(exif: none), none ?? "nil")
        }
        XCTAssertEqual(RankLog.day(of: Date(timeIntervalSince1970: 0), in: TimeZone(secondsFromGMT: 3600)!), "1970-01-01")
        XCTAssertEqual(RankLog.day(of: Date(timeIntervalSince1970: 0), in: TimeZone(secondsFromGMT: -3600)!), "1969-12-31")
    }

    func testOnlyAScreenOfTheRecordIsAskedAbout() {
        func screen(_ rows: [(String, String)], heading: String? = nil) -> PlayerScreen {
            // Typed step by step: as one expression the compiler on CI gave up on it.
            var all: [(Double, Double, Double, String)] = []
            for (at, row) in rows.enumerated() {
                let y = 0.2 + Double(at) / 10
                all.append((0.1, 0.3, y, row.0))
                all.append((0.8, 0.96, y, row.1))
            }
            if let heading { all.append((0.4, 0.6, 0.1, heading)) }
            return PlayerScreen(rows: all.map { (left: $0.0, right: $0.1, y: $0.2, text: $0.3) })
        }
        var saved = RankLog()
        saved.take(screen([("Frostfallen", "Rank 44"), ("Monsters", "12")], heading: "EVENTS"), day: "2026-01-01")
        XCTAssertTrue(RankLog().holds(screen([("Frostfallen", "Rank 44")], heading: "EVENTS"), events: []))
        XCTAssertTrue(saved.holds(screen([("Frostfallen", "Rank 44"), ("Monsters", "12")]), events: []))
        XCTAssertFalse(saved.holds(screen([("Frostfallen", "Rank 44")]), events: []))
        XCTAssertFalse(saved.holds(screen([], heading: "EVENTS"), events: []))
    }
}
