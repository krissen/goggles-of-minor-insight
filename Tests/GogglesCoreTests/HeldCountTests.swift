import XCTest
@testable import GogglesCore

final class HeldCountTests: XCTestCase {
    func testTheCountAfterTheNameUnderThePictureIsNoPartOfIt() {
        let lines = ["Bag of Tricks", "Inventory", "Bag of Tricks (2)", "Level 1", "STATS", "Att: 0 (-109)"]
        XCTAssertEqual(ItemScreen(lines: lines)?.name, "Bag of Tricks")
    }
}
