import XCTest
@testable import GogglesCore

final class LastTests: XCTestCase {
    /// The war page asks for its picture each time it is drawn, during a capture many times a second.
    func testAPictureIsMadeAnewOnlyWhenWhatItShowsChanges() {
        var last = Last<String, Int>(), made = 0
        let ask = { (key: String) in last.value(for: key) { made += 1; return made } }
        XCTAssertEqual([ask("a"), ask("a"), ask("b"), ask("b"), ask("a")], [1, 1, 2, 2, 3])
    }
}
