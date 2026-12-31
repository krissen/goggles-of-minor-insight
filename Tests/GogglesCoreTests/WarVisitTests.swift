import XCTest
@testable import GogglesCore

final class WarVisitTests: XCTestCase {
    func testTheReadingIsBegunOnceForAVisit() {
        var visit = WarVisit()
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
}
