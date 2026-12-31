import XCTest
@testable import GogglesCore

final class LatenessTests: XCTestCase {
    func testTheLimit() {
        let due = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(Lateness.tooOld(due: due, now: due))
        XCTAssertNil(Lateness.tooOld(due: due, now: due + Lateness.limit - 0.1))
        XCTAssertNil(Lateness.tooOld(due: due, now: due + Lateness.limit))
        XCTAssertEqual(Lateness.tooOld(due: due, now: due + Lateness.limit + 0.1), 30)
        XCTAssertEqual(Lateness.tooOld(due: due, now: due + 148), 148)
    }

    func testAClockSetBackHoldsNothingBack() {
        let due = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(Lateness.tooOld(due: due, now: due - 3600))
    }

    func testANoticeThatWaitsOnPurposeIsNotOldForThat() {
        let seen = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(Lateness.tooOld(due: seen + 20, now: seen + 45))
    }
}
