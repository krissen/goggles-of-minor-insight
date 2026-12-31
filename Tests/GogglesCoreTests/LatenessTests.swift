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

    func testAQueueWorkedThroughIsNotOld() {
        let seen = Date(timeIntervalSince1970: 1_000_000)
        var still = Standstill()
        for second in stride(from: 0, through: 80, by: 8) { still.mark(seen + Double(second)) }
        XCTAssertNil(Lateness.tooOld(due: still.due(queued: seen, now: seen + 90), now: seen + 90))
    }

    func testAQueueTheAppStoodStillOverIsOld() {
        let seen = Date(timeIntervalSince1970: 1_000_000)
        var still = Standstill()
        still.mark(seen)
        // Found also when the notice is the first thing done after it.
        XCTAssertEqual(still.due(queued: seen, now: seen + 148), seen)
        // And still when more of the queue has been worked through since.
        still.mark(seen + 155)
        XCTAssertEqual(still.due(queued: seen, now: seen + 160), seen)
        // What was seen after it is not.
        XCTAssertEqual(still.due(queued: seen + 150, now: seen + 160), seen + 160)
    }

    func testANoticeThatWaitsOnPurposeIsNotOldForThat() {
        let seen = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(Lateness.tooOld(due: seen + 20, now: seen + 45))
    }
}
