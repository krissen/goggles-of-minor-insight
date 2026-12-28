import XCTest
@testable import GogglesCore

final class KeyboardBarTests: XCTestCase {
    func testWhatTheBarShows() {
        XCTAssertEqual(KeyboardBar(name: nil, status: nil), .nothing)
        XCTAssertEqual(KeyboardBar(name: "", status: "frame 3 at 12:00, 9 text lines"), .nothing)
        XCTAssertEqual(KeyboardBar(name: "190% Thing", status: "frame 3"), .name("190% Thing"))
        XCTAssertEqual(KeyboardBar(name: "", status: KeyboardBar.randomMark + ", frame 3"), .random)
    }

    func testARandomItemIsSaidToTheKeyboardUntilAnotherItemIsRead() {
        var tracker = Tracker(), announcer = Announcer()
        func read(_ page: String) {
            let lines = page.components(separatedBy: " | ")
            _ = announcer.take(tracker.read(lines: lines, whole: lines), items: tracker.items, template: NameTemplate.standard)
        }
        read("Thing | Inventory | Thing | A piece of unknown origin. (This is a randomly generated | item) | STATS | Ward: 54% | DETAILS")
        XCTAssertTrue(announcer.random)
        XCTAssertEqual(announcer.name, "")
        read("Other | Inventory | Other | STATS | Att: 40 | DETAILS")
        XCTAssertFalse(announcer.random)
    }
}
