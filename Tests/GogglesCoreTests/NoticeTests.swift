import XCTest
@testable import GogglesCore

final class NoticeTests: XCTestCase {
    func testOnlyASuccessWithoutVoiceOverGoesAwayByItself() {
        XCTAssertEqual(Notice("done").lifetime(voiceOver: false), 5)
        XCTAssertNil(Notice("done").lifetime(voiceOver: true))
        XCTAssertNil(Notice("no", failed: true).lifetime(voiceOver: false))
        XCTAssertNotEqual(Notice("done"), Notice("done"))
    }
}
