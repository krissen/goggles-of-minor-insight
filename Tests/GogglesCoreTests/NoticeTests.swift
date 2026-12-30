import XCTest
@testable import GogglesCore

final class NoticeTests: XCTestCase {
    func testAnOutcomeUnderASheetWaitsItsTurnAndOneSeenGivesWay() {
        let (first, second, third) = (Notice("one"), Notice("two"), Notice("three"))
        var queue = NoticeQueue()
        queue.show(first, covered: true)
        queue.show(second, covered: true)
        XCTAssertEqual(queue.current, first)
        queue.close()
        XCTAssertEqual(queue.current, second)
        queue.show(third, covered: false)
        XCTAssertEqual(queue.current, third)
        queue.close()
        XCTAssertNil(queue.current)
    }

    func testOnlyASuccessWithoutVoiceOverGoesAwayByItself() {
        XCTAssertEqual(Notice("done").lifetime(voiceOver: false), 5)
        XCTAssertNil(Notice("done").lifetime(voiceOver: true))
        XCTAssertNil(Notice("no", failed: true).lifetime(voiceOver: false))
        XCTAssertNotEqual(Notice("done"), Notice("done"))
    }
}
