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
        XCTAssertEqual(lists.marked(notice, item: "ash-wand", mark: "🥳").notice,
                       .init(title: "🥳 170% Ash Wand", detail: "Wishlists: Ember build (#1), Tide build. Level 1."))
        XCTAssertEqual(lists.marked(notice, item: "ash-wand", mark: "").notice.title, notice.title)
        XCTAssertEqual(lists.marked(notice, item: "moss-hat", mark: "🥳").notice, .init(title: notice.title, detail: "Level 1."))
    }

    func testAListIsNotAddedTwiceAndNoneIsReplaced() throws {
        var lists = [try list()]
        var changed = lists[0]
        changed.purpose = "Raids"
        XCTAssertEqual(lists.add([try list(), changed]), 1)
        XCTAssertEqual(lists.add([changed]), 0)
        XCTAssertEqual(lists, [try list(), changed])
    }

    func testWhatIsWantedAgainstWhatIsOn() {
        typealias Worn = Adornments.Worn
        let catalog = Catalog(items: [CatalogItem(id: "steady-hands-of-selene", name: "Steady Hands of Selene", stats: [:], boss: 0)])
        let hands = "Steady Hands of Selene"
        func on(_ wanted: [Wishlist.Adornment], _ worn: [Worn]) -> [Int] {
            Wishlist.compare(wanted, to: .init(worn: worn), catalog: catalog).map(\.on)
        }
        let five = Wishlist.Adornment(name: hands, item: "steady-hands-of-selene", count: 5)
        let ornate = Wishlist.Adornment(name: hands, item: "steady-hands-of-selene", count: 5, quality: "ornate")
        // None wanted, all on, some on, the wrong quality, more on than wanted.
        XCTAssertEqual(on([], [Worn(name: hands, count: 5)]), [])
        XCTAssertEqual(on([five], [Worn(name: hands, quality: "ornate", count: 2), Worn(name: hands, count: 3)]), [5])
        XCTAssertEqual(on([five], [Worn(name: hands, quality: "famed", count: 3), Worn(name: "Arms of Selene", count: 2)]), [3])
        XCTAssertEqual(on([ornate], [Worn(name: hands, quality: "legendary", count: 4), Worn(name: hands, quality: "ornate", count: 1)]), [1])
        XCTAssertEqual(on([five], [Worn(name: hands, count: 7)]), [5])
        // The stricter want takes its piece first, and a piece counts once.
        var any = five
        any.count = 1
        var one = ornate
        one.count = 1
        XCTAssertEqual(on([any, one], [Worn(name: hands, quality: "ornate", count: 1), Worn(name: hands, quality: "famed", count: 1)]), [1, 1])
        XCTAssertEqual(on([any, one], [Worn(name: hands, quality: "ornate", count: 1)]), [0, 1])
        // Another spelling and no id; no count is one; advice is not checked; a gem the catalog lacks is.
        XCTAssertEqual(on([.init(name: "steady hand of selene (Ashen)")], [Worn(name: hands, count: 2)]), [1])
        XCTAssertEqual(on([.init(name: "any 2% ward adorns"), .init(name: "Mammon's Teardrops", count: 3)], [Worn(name: "Mammon's Teardrop", count: 2)]), [2])
    }

    func testAnyOfTheAlternativesMakesUpTheNumber() throws {
        typealias Worn = Adornments.Worn
        let catalog = Catalog(items: [])
        var want = try JSONDecoder().decode(Wishlist.Adornment.self, from: Data(#"{"name": "Tide Gem", "count": 3, "quality": "superior", "or": [{"name": "Moss Gem"}]}"#.utf8))
        func on(_ worn: [Worn]) -> [Int] { Wishlist.compare([want], to: .init(worn: worn), catalog: catalog).map(\.on) }
        XCTAssertEqual(on([.init(name: "Tide Gem", quality: "ornate", count: 3)]), [3])
        XCTAssertEqual(on([.init(name: "Moss Gem", quality: "ornate", count: 3)]), [3])
        XCTAssertEqual(on([.init(name: "Tide Gem", quality: "ornate", count: 1), .init(name: "Moss Gem", quality: "famed", count: 1)]), [2])
        XCTAssertEqual(on([.init(name: "Moss Gem", count: 3)]), [0])  // the choice's quality holds for both
        var list = Wishlist(format: 1, name: "L", entries: [])
        list.entries = [.init(slot: "weapon", item: "ash-wand", name: "Ash Wand", adornments: [want])]
        XCTAssertEqual([list].adornmentLines(item: "ash-wand", wearing: .init(worn: [.init(name: "Moss Gem", quality: "famed", count: 3)]), catalog: catalog),
                       ["3 of 3 Superior Tide Gem or Moss Gem."])
        // Advice as the first choice leaves the named one to be counted.
        want = .init(name: "any ward gem", or: [.init(name: "Moss Gem")])
        XCTAssertEqual(on([.init(name: "Moss Gem", count: 1)]), [1])
    }

    func testTheLinesAboutAnItemsAdornments() {
        var list = Wishlist(format: 1, name: "Tide", entries: [])
        list.entries = [.init(slot: "weapon", item: "ash-wand", name: "Ash Wand", adornments: [
            .init(name: "Tide Gem", count: 3, quality: "ornate"), .init(name: "Moss Gem", count: 2), .init(name: "Sand Gem", count: 5, shared: "armor")])]
        let wearing = Adornments.Wearing(worn: [.init(name: "Tide Gem", quality: "ornate", count: 1), .init(name: "Moss Gem", count: 2)])
        XCTAssertEqual([list].adornmentLines(item: "ash-wand", wearing: wearing),
                       ["1 of 3 Ornate Tide Gem, 2 missing.", "2 of 2 Moss Gem.", "0 of 5 Sand Gem on this piece, for the whole armor."])
        XCTAssertEqual([list].adornmentLines(item: "ash-wand", wearing: .init(worn: wearing.worn, unread: 4)).map { $0.hasPrefix("At least") || $0.hasPrefix("4 ") },
                       [true, false, false, true])
        XCTAssertEqual([list].adornmentLines(item: "moss-hat", wearing: wearing), [])
    }

    func testWhatIsBetterWithStatsWantedHighOrLow() throws {
        typealias Piece = (quality: String?, stats: [String: Int])
        // Alike in quality: one with much attack and defence, one with a little of each, one that gives no defence.
        let heavy: Piece = ("famed", ["attack": 20, "defense": 9]), light: Piece = ("famed", ["attack": 10, "defense": 2]), bare: Piece = ("famed", ["ward": 1])
        let fineHeavy: Piece = ("ornate", ["attack": 5, "defense": 9])
        var list = try list()
        // The list's priority, the entry's, and what is preferred: heavy over light, bare over light, the finer heavy over light.
        let cases: [([String]?, [String]?, heavy: Bool, bare: Bool, fine: Bool)] = [
            (nil, nil, true, false, true),
            (["attack"], nil, true, false, true),
            (["defense:low"], nil, false, true, false),
            (["attack"], ["defense:low"], false, true, false),
            (["defense:low"], ["attack"], true, false, true),
            // Neither has the first stat: the next one decides.
            (["mana", "attack"], nil, true, false, true),
            (["foresight:low", "attack"], nil, true, false, false),
            // A low stat that is not first leaves the quality word first.
            (["attack", "defense:low"], nil, true, false, true),
        ]
        for (listed, own, heavyWins, bareWins, fineWins) in cases {
            (list.statPriority, list.entries[0].statPriority) = (listed, own)
            let rule = list.rule(for: list.entries[0]), message = "\(listed ?? []) \(own ?? [])"
            XCTAssertEqual(rule.prefers(heavy, over: light), heavyWins, message)
            XCTAssertEqual(rule.prefers(light, over: heavy), !heavyWins, message)
            XCTAssertEqual(rule.prefers(bare, over: light), bareWins, message)
            XCTAssertEqual(rule.prefers(fineHeavy, over: light), fineWins, message)
        }
        // The same stats: the quality word, also where a stat is wanted low.
        XCTAssertTrue(Wishlist.Rule(priority: ["defense:low"]).prefers(("ornate", light.stats), over: ("famed", light.stats)))
    }

    func testTheNoticeSaysWhichStatIsWantedLow() throws {
        var new = try list()
        XCTAssertNil(new.statPriority)
        new.statPriority = ["defense:low"]
        XCTAssertEqual(Wishlist.read(try JSONEncoder().encode(new)), new)
        let notice = Announcer.Notice(title: "Ash Wand", detail: "Level 1")
        XCTAssertEqual([new].marked(notice, item: "ash-wand", mark: "").notice.detail, "Wishlist: Ember build (#1). Level 1. Ember build: low defense.")
        XCTAssertEqual([new].wants(item: "ash-wand"), ["Ember build: low defense."])
        XCTAssertEqual([new].wants(item: "moss-hat"), [])
        XCTAssertEqual([try list()].wants(item: "ash-wand"), [])
    }
}

final class NoneSeenTests: XCTestCase {
    // With none of a wanted name seen, one line says it and how many rows went unread.
    func testNoneSeenAndTheUnreadAreOneLine() throws {
        let list = try XCTUnwrap(Wishlist.read(Data(#"{"format": 1, "name": "A", "entries": [{"slot": "weapon", "item": "ash-wand", "name": "Ash Wand", "adornments": [{"name": "Crimson Pinion", "count": 8}]}]}"#.utf8)))
        var wearing = Adornments.Wearing(worn: [])
        wearing.unread = 2
        XCTAssertEqual([list].adornmentLines(item: "ash-wand", wearing: wearing), ["Crimson Pinion: none seen, 2 adornments not read."])
        wearing.unread = 1
        XCTAssertEqual([list].adornmentLines(item: "ash-wand", wearing: wearing), ["Crimson Pinion: none seen, 1 adornment not read."])
    }
}
