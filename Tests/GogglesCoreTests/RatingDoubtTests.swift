import XCTest
@testable import GogglesCore

/// A rating that changes under an item already held is read twice before it is taken.
final class RatingDoubtTests: XCTestCase {
    private let catalog = Catalog(items: [
        CatalogItem(id: "robe", name: "Arisen Robe", stats: ["defense": 80], boss: -1),
        CatalogItem(id: "armor", name: "Hobgoblin Armor", stats: ["defense": 40], boss: -1),
    ])
    private var tracker = Tracker(), announcer = Announcer()

    private func see(_ rating: String?, name: String = "Broken Arisen Robe") -> (notice: Announcer.Notice?, rating: Tracker.RatingDoubt?) {
        let page = "\(name) | Inventory | \(name) | \(rating.map { "Rating: \($0)/100 | " } ?? "")STATS | Def: 51 | DETAILS"
        let lines = page.components(separatedBy: " | ")
        let reading = tracker.read(lines: lines, whole: lines, catalog: catalog)
        return (announcer.take(reading, items: tracker.items, template: NameTemplate.standard), reading.rating)
    }

    /// The phone's 17:58:43, with a wrong rating that the reader cannot refuse.
    func testAWrongRatingReadOnceChangesNothing() {
        XCTAssertEqual(see("39.5").notice?.title, "79% Arisen Robe")
        let wrong = see("39.0")
        XCTAssertNil(wrong.notice)
        XCTAssertEqual(wrong.rating, .doubted)
        XCTAssertEqual(announcer.insert, "79% Arisen Robe")
        let back = see("39.5")
        XCTAssertNil(back.notice)
        XCTAssertEqual(back.rating, .dropped)
        // Dropped for good: the same wrong value later is doubted anew.
        XCTAssertEqual(see("39.0").rating, .doubted)
        XCTAssertEqual(tracker.items, 1)
    }

    /// Another item of the name that differs only in its rating comes one reading later.
    func testANewRatingReadTwiceIsTaken() {
        _ = see("39.5")
        XCTAssertNil(see("20.0").notice)
        let second = see("20.0")
        XCTAssertEqual(second.notice?.title, "40% Arisen Robe")
        XCTAssertEqual(second.rating, .taken)
        XCTAssertEqual(tracker.items, 2)
        XCTAssertNil(see("20.0").rating)
    }

    func testASteadyRatingAndOneThatTurnsUpAreTakenAtOnce() {
        XCTAssertEqual(see("46.5", name: "Poor Hobgoblin Armor").notice?.title, "93% Hobgoblin Armor")
        XCTAssertNil(see("46.5", name: "Poor Hobgoblin Armor").rating)
        // A frame without the rating is one value missed, not a doubted rating.
        XCTAssertNil(see(nil, name: "Poor Hobgoblin Armor").rating)
        tracker = Tracker()
        _ = see(nil)
        XCTAssertNil(see("39.5").rating)
        XCTAssertEqual(announcer.insert, "79% Arisen Robe")
    }

    /// Another item leaves no doubt behind.
    func testAnotherItemDropsTheDoubt() {
        _ = see("39.5")
        _ = see("39.0")
        XCTAssertEqual(see("46.5", name: "Poor Hobgoblin Armor").rating, .dropped)
        XCTAssertEqual(announcer.insert, "93% Hobgoblin Armor")
    }
}
