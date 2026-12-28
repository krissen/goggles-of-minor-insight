import XCTest
@testable import GogglesCore

final class StopsTests: XCTestCase {
    /// A look of one shade: two shades a step apart differ 1/255, under the limit, and ten apart far over it.
    private func look(_ shade: UInt8) -> [UInt8] { [UInt8](repeating: shade, count: 100) }

    /// The stops told when the shades are looked at a tenth of a second apart, by the number of the look.
    private func stops(_ shades: [UInt8], hold: Double = 0.25) -> [Int] {
        var detector = StopDetector(hold: hold)
        return shades.enumerated().filter { detector.take(look($0.element), at: Double($0.offset) / 10) }.map(\.offset)
    }

    func testAStillPageIsToldOnceWhenItHasHeld() {
        XCTAssertEqual(stops([0, 1, 0, 1, 0, 1, 0]), [3])
        XCTAssertEqual(stops([0, 0, 0, 0], hold: 0.2), [2])
    }

    func testAShortPauseIsNoStop() {
        XCTAssertEqual(stops([0, 20, 20, 20, 40, 60]), [])
    }

    func testEachNewPlaceIsAStop() {
        XCTAssertEqual(stops([0, 0, 0, 0, 20, 40, 60, 60, 60, 60]), [3, 9])
    }

    func testTheSamePlaceIsNotToldAgain() {
        // Something passes over the page, which then stands as it did.
        XCTAssertEqual(stops([0, 0, 0, 0, 90, 1, 1, 1, 1]), [3])
    }

    func testTheReadingThatFellBehindTellsWhenItHasCaughtUp() {
        var backlog = StopBacklog()
        // In step with the player: nothing to tell.
        XCTAssertTrue(backlog.keep())
        XCTAssertNil(backlog.read(counted: true))
        XCTAssertTrue(backlog.keep() && backlog.keep() && backlog.keep())
        XCTAssertNil(backlog.read(counted: true))
        XCTAssertNil(backlog.read(counted: false))
        XCTAssertEqual(backlog.read(counted: true), 2)
        // Behind on screens that are not of the page: nothing to tell either.
        XCTAssertTrue(backlog.keep() && backlog.keep())
        XCTAssertNil(backlog.read(counted: false))
        XCTAssertNil(backlog.read(counted: false))
    }

    func testThereIsRoomForSoManyFrames() {
        var backlog = StopBacklog()
        for _ in 0..<StopBacklog.room { XCTAssertTrue(backlog.keep()) }
        XCTAssertFalse(backlog.keep())
        XCTAssertEqual(backlog.waiting, StopBacklog.room)
    }

    func testDifference() {
        XCTAssertEqual(StopDetector.difference(look(0), look(255)), 1)
        XCTAssertEqual(StopDetector.difference(look(7), look(7)), 0)
        XCTAssertEqual(StopDetector.difference(look(7), [7]), 1)
    }
}
