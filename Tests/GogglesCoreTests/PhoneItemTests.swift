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

    /// "Hellion" stands before the name as an element word does, on an item of the Dragon element.
    func testHellionIsAWordBeforeTheName() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let page = lines("Demonforged Hellion Realmspikes | Inventory | 00000 | Demonforged Hellion Realmspikes | Level 12 | Locked | * 10 | STATS | HP: 96 (+96) | Mag: 0 (-288) | Mana: 96 (+96) | Att: 1 379 (+1 091) | Dex: 150 (+150) | Ward: 156% (+156) | Crit: 15% (+15) Two handed | DRAGON | ABILITY | Lay Spikes")
        XCTAssertEqual(try XCTUnwrap(Scan(lines: page)).item.id, "realmspikes")
    }
}
