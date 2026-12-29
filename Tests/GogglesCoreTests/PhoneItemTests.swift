import XCTest
@testable import GogglesCore

/// Item pages as a phone read them on 2026-12-28, where the app held nothing or told a known item as unknown.
final class PhoneItemTests: XCTestCase {
    private func lines(_ text: String) -> [String] { text.components(separatedBy: " | ") }

    /// The heading of the Ability box is read before the rows of the Stats box above it. The anguished stats are not the item's.
    func testAHeadingReadAheadOfTheStatRowsDoesNotEndTheStats() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let page = lines("Ornate Serpent Arrows | Inventory | Ornate Serpent Arrows | Anguished 8 | Exotic | * 10 | STATS | ABILITY | HP: o (-210) Mana: 79 (-131) Att: 40 (-69) | Mag: 0 (-109) Def: 0 (-130) Res: 0 (-130) Dex: 0 (-84) | Ward: 59% (-27) Foresight: 0 (-61) Crit: 2% | Poison Volley | Deals damage thrice and may poison an opponent. | ANGUISIED-STATS | Mana: 88 Att: 44 | + Dexterity: +100")
        let scan = try XCTUnwrap(Scan(lines: page))
        XCTAssertEqual(scan.screen.stats["mana"], 79)
        XCTAssertEqual(scan.screen.stats["attack"], 40)
        XCTAssertEqual(scan.screen.stats["ward"], 59)
        XCTAssertTrue(scan.result.exact)
        // Nor are the item's own rows taken for an adornment's.
        var rows = Adornments()
        rows.add(lines: page)
        XCTAssertTrue(rows.kinds.isEmpty)
    }

    /// An item with an empty Stats box still has none, whatever the boxes under it hold.
    func testAnEmptyStatsBoxTakesNothingFromTheBoxesBelow() {
        XCTAssertNil(ItemScreen.statBlock(lines("STATS | ABILITY | Grants a turn. | ANGUISHED STATS | Mana: 88 | DETAILS")))
        XCTAssertNil(ItemScreen.statBlock(lines("STATS | ADORNMENTS | Att: 4")))
    }

    /// The bare Realmspikes of 19:17: "Hellion" changes no stat, and the base is plain Realmspikes.
    func testTheBareHellionRealmspikesAreRealmspikes() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let page = lines("Demonforged Hellion Realmspikes | Inventory | 000000000 | Demonforged Hellion Realmspikes | Level 12 | Locked | * 10 | STATS | Att: 1 379 (+1 091) Mag: 0 (-288) Dex: 134 (+134) | Ward: 152% (+152) Crit: 11% (+11) Two handed | DRAGON | ABILITY | Lay Spikes | DETAILS | Slots 0/9")
        let scan = try XCTUnwrap(Scan(lines: page))
        XCTAssertEqual(scan.item.id, "realmspikes")
        XCTAssertEqual(scan.dropped, "Hellion")
        XCTAssertTrue(scan.result.exact)
        let plain = try XCTUnwrap(Scan(lines: page.map { $0.replacingOccurrences(of: "Hellion ", with: "") }))
        XCTAssertEqual(scan.result, plain.result)
        var tracker = Tracker(), announcer = Announcer()
        let notice = announcer.take(tracker.read(lines: page, whole: page), items: tracker.items, template: NameTemplate.standard)
        XCTAssertEqual(notice?.detail, "Demonforged Hellion Realmspikes, level 12. Assessed as Realmspikes.")
    }

    /// Tick 440: a random shield, told as such and not as missing from the catalog.
    func testARandomlyGeneratedItemIsToldAsSuch() {
        let page = lines("Enchanted Heimdall's Shield | Inventory | ~ 38) | Enchanted Heimdall's Shield | × 10 | A piece of unknown origin. (This is a randomly generated | item) | STATS | HP: 0 (-210) Mana: 0 (-210) Att: 0 (-109) | Ward: 54% (-32) Foresight: 0 (-61) Crit: 0% (-2) | WATER | ABILITY | Bastion III | DETAILS")
        var tracker = Tracker(), announcer = Announcer()
        let notice = announcer.take(tracker.read(lines: page, whole: page), items: tracker.items, template: NameTemplate.standard)
        XCTAssertEqual(notice?.detail, "A randomly generated item cannot be assessed.")
        // The sentence gone from a later frame: still the same item, and nothing new to tell.
        let scrolled = page.filter { !$0.hasPrefix("A piece") && $0 != "item)" }
        let reading = tracker.read(lines: scrolled, whole: scrolled)
        XCTAssertEqual(reading.screen?.random, true)
        XCTAssertNil(announcer.take(reading, items: tracker.items, template: NameTemplate.standard))
        XCTAssertEqual(tracker.items, 1)
    }

    /// Tick 269 of 2026-12-29: the loupe's "39.5" read as "39 5", which gave 78 % against the game's own 79 %.
    /// Tick 256: the loupe on an item whose stats fit 92 to 94 %, where the rating settles it.
    func testALoupeRatingSettlesTheQualityWithOrWithoutItsPoint() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let robe = lines("Broken Arisen Robe | Inventory | Broken Arisen Robe | 79% Arisen Robe | Rating: 39 5/100 | * 10 | Robe worn by acolytes of Mammon, the demon of hubris. | STATS | HP: o (-59) Mana: 19 (-58) Att: 0 (-23) Mag: 0 (-23) | Def: 51 (-386) Res: 239 (-198) Ward: 3% (-1) | DETAILS | Equip place Torso")
        let armor = lines("Poor Hobgoblin Armor | Inventory | Poor Hobgoblin Armor | 92% Hobgoblin Armor | Rating: 46.5/100 | Light armour of a hobgoblin. | STATS | HP: 0 (-59) | Mana: 0 (-77) Att: o (-23) Mag: 0 (-23) | Def: 34 (-403) Res: 0 (-437) | Dex: 2 (+2) | Ward: 0% (- 4) | DETAILS | Equip place Torso")
        for (page, quality) in [(robe, 79), (armor, 93)] {
            let scan = try XCTUnwrap(Scan(lines: page))
            XCTAssertEqual(scan.result.quality, quality)
            XCTAssertEqual(scan.ratingAgrees, true)
        }
    }

    /// Stats that fit a listed item under the name do not make a random item that item, nor does a listed name.
    func testARandomItemNeverPassesByChance() {
        let catalog = Catalog(items: [CatalogItem(id: "spikes", name: "Spikes", stats: ["attack": 280, "ward": 29], boss: 1)])
        for name in ["Hellion Spikes", "Spikes"] {
            let title = "Demonforged " + name
            let page = lines("\(title) | Inventory | \(title) | Level 12 | STATS | Att: 1 379 Ward: 152% | DETAILS")
            XCTAssertNotNil(Scan(lines: page, catalog: catalog), name)
            var random = page
            random.insert(contentsOf: ["(This is a randomly", "generated item)"], at: 4)
            XCTAssertNil(Scan(lines: random, catalog: catalog), name)
            XCTAssertNil(ItemScreen(lines: random).flatMap { Scan.unlisted(screen: $0, catalog: catalog) }, name)
        }
    }

    /// The longest item name the catalog has, behind a word it does not, on a list: the notice keeps the line.
    func testTheLongestNoticeKeepsWhatItWasAssessedAs() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let item = try XCTUnwrap(Catalog.bundled.items.filter { $0.stats.count >= 2 && $0.place?.contains("adornment") != true }.max { $0.name.count < $1.name.count })
        let name = "Demonforged Hellion " + item.name
        let detail = "\(name), level 13. Assessed as \(item.name)."
        let list = Wishlist(format: 1, name: "Kingdom war set", entries: [.init(slot: "weapon", item: item.id, name: item.name, rank: 1)])
        let told = [list].marked(.init(title: "195% " + item.name, detail: detail), item: item.id, mark: "*")
        XCTAssertTrue(told.notice.detail.hasSuffix("Assessed as \(item.name)."), told.notice.detail)
        XCTAssertLessThanOrEqual(told.notice.detail.count, 220, told.notice.detail)
        // A list name of any length is cut, not the item's own words.
        var long = list
        long.name = String(repeating: "Kingdom war set ", count: 12)
        let cut = [long].marked(.init(title: "195% " + item.name, detail: detail), item: item.id, mark: "*").notice.detail
        XCTAssertTrue(cut.contains("…") && cut.hasSuffix("Assessed as \(item.name)."), cut)
        XCTAssertLessThanOrEqual(cut.count, 220, cut)
    }
}
