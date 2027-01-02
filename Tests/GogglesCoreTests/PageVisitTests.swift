import XCTest
@testable import GogglesCore

final class PageVisitTests: XCTestCase {
    func testTheReadingIsBegunOnceForAVisit() {
        var visit = PageVisit()
        let at = { Date(timeIntervalSince1970: $0) }
        XCTAssertTrue(visit.begins(seen: at(1)))
        XCTAssertFalse(visit.begins(seen: at(2)))
        XCTAssertFalse(visit.away(seen: at(3)), "one other reading may be a transition")
        visit.there(seen: at(4))
        XCTAssertFalse(visit.away(seen: at(5)))
        XCTAssertFalse(visit.away(seen: at(0)), "a kept frame from before the page was seen says nothing")
        XCTAssertTrue(visit.away(seen: at(6)))
        XCTAssertFalse(visit.begins(seen: at(5)), "a kept frame of the visit that is over")
        XCTAssertTrue(visit.begins(seen: at(7)))
    }

    /// Seen on the phone (#178): the record read to its last line was felt and told again half a minute later.
    func testTheRecordIsQuietForTheChosenTimeOnTheSameDay() throws {
        let noon = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12)))
        var log = RankLog()
        XCTAssertNil(log.quietSince(at: noon, quiet: 600))
        log.whole = noon
        // It survives a restart of the app.
        log = try JSONDecoder().decode(RankLog.self, from: JSONEncoder().encode(log))
        XCTAssertEqual(log.quietSince(at: noon + 33, quiet: 600), 33)
        XCTAssertNil(log.quietSince(at: noon + 600, quiet: 600))
        XCTAssertNil(log.quietSince(at: noon + 33, quiet: 0))
        // The boards change with the day.
        log.whole = noon + 11.9 * 3600
        XCTAssertNil(log.quietSince(at: noon + 12.1 * 3600, quiet: 3600))
    }
}
