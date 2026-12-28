import XCTest
@testable import GogglesCore

final class WishlistTests: XCTestCase {
    private let file = """
        {"format": 1, "name": "Ember build", "class": "Mage", "inspiredBy": "a friend", "unmatched": ["Moss Hat"],
         "entries": [{"slot": "weapon", "item": "ash-wand", "name": "Ash Wand", "rank": 2},
                     {"slot": "off_hand", "item": "ash-wand", "name": "Ash Wand", "rank": 1},
                     {"slot": "tail", "item": "not-in-any-catalog", "name": "Moss Ribbon", "note": "later"}]}
        """
    private let notice = Announcer.Notice(title: "170% Ash Wand", detail: "Level 1")

    private func list() throws -> Wishlist { try XCTUnwrap(Wishlist.read(Data(file.utf8))) }

    func testAFileIsReadWithEveryEntryAndUnknownKeysIgnored() throws {
        let list = try list()
        XCTAssertEqual(list.characterClass, "Mage")
        XCTAssertEqual(list.entries.map(\.item), ["ash-wand", "ash-wand", "not-in-any-catalog"])
        XCTAssertEqual(Wishlist.read(try JSONEncoder().encode(list)), list)
    }

    func testAdornmentsAreReadAndWrittenBackUnchanged() throws {
        let adorned = file.replacingOccurrences(of: "\"rank\": 2", with: """
            "rank": 2, "adornments": [{"name": "Oak Gem", "item": "oak-gem", "count": 5, "quality": "superior", "note": "2-3", "shared": "armor"},
                                       {"name": "any ward gem"}]
            """)
        let list = try XCTUnwrap(Wishlist.read(Data(adorned.utf8)))
        XCTAssertEqual(list.entries[0].adornments, [
            .init(name: "Oak Gem", item: "oak-gem", count: 5, quality: "superior", note: "2-3", shared: "armor"), .init(name: "any ward gem"),
        ])
        XCTAssertNil(list.entries[1].adornments)
        XCTAssertEqual(Wishlist.read(try JSONEncoder().encode(list)), list)
    }

    func testAFileOfAnotherKindOrFormatIsRefused() {
        XCTAssertNil(Wishlist.read(Data("{}".utf8)))
        XCTAssertNil(Wishlist.read(Data(file.replacingOccurrences(of: "\"format\": 1", with: "\"format\": 2").utf8)))
        XCTAssertNil(Wishlist.read(Data(file.replacingOccurrences(of: "Ember build", with: " ").utf8)))
    }

    func testAnItemIsFoundOnItsListsFirstChoiceFirst() throws {
        let other = Wishlist(format: 1, name: "Tide build", entries: [.init(slot: "weapon", item: "ash-wand", name: "Ash Wand")])
        let lists = [try list(), other]
        XCTAssertEqual(lists.matches(item: "ash-wand").map(\.list.name), ["Ember build", "Tide build"])
        XCTAssertEqual(lists.matches(item: "ash-wand")[0].entries.map(\.slot), ["off_hand", "weapon"])
        XCTAssertTrue(lists.matches(item: "moss-hat").isEmpty)
        // Under `swift test` there is no string catalog, and the English key is the text.
        XCTAssertEqual(lists.marked(notice, item: "ash-wand", mark: "🥳"),
                       .init(title: "🥳 170% Ash Wand", detail: "Wishlist: Ember build (#1), Tide build. Level 1"))
        XCTAssertEqual(lists.marked(notice, item: "ash-wand", mark: "").title, notice.title)
        XCTAssertEqual(lists.marked(notice, item: "moss-hat", mark: "🥳"), notice)
    }

    func testAListIsNotAddedTwiceAndNoneIsReplaced() throws {
        var lists = [try list()]
        var changed = lists[0]
        changed.purpose = "Raids"
        XCTAssertEqual(lists.add([try list(), changed]), 1)
        XCTAssertEqual(lists.add([changed]), 0)
        XCTAssertEqual(lists, [try list(), changed])
    }
}
