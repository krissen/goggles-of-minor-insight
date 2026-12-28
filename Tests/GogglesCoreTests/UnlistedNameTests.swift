import XCTest
@testable import GogglesCore

/// A name that is not listed, with a listed item under its first word, is that item only when the stats say so.
final class UnlistedNameTests: XCTestCase {
    private let catalog = Catalog(items: [
        CatalogItem(id: "spikes", name: "Spikes", stats: ["attack": 280, "dexterity": 50, "crit": 11, "ward": 29], boss: 1),
        CatalogItem(id: "shield", name: "Shield", stats: ["ward": 26], boss: -1),
    ])
    /// Spikes at level 12 and 197 %, as the bare item of 2026-12-28 reads.
    private let bare = "Att: 1 379 (+1 091) Mag: 0 (-288) Dex: 134 (+134) | Ward: 152% (+152) Crit: 11% (+11) Two handed"

    private func screen(_ stats: String, name: String = "Spikes", word: String = "Demonforged ", unknown: String = "Hellion ") -> ItemScreen {
        let title = word + unknown + name
        return ItemScreen(lines: "\(title) | Inventory | \(title) | Level 12 | STATS | \(stats) | DETAILS".components(separatedBy: " | "))!
    }

    private func check(_ screen: ItemScreen, adornments: Adornments = .init(), fails: Character?, _ cell: String) {
        XCTAssertEqual(Scan(screen: screen, adornments: adornments, catalog: catalog) == nil, fails != nil, cell)
        XCTAssertEqual(Scan.unlisted(screen: screen, adornments: adornments, catalog: catalog)?.failed, fails, cell)
    }

    func testEveryWayAMatchCanGo() {
        let scan = Scan(screen: screen(bare), catalog: catalog)
        XCTAssertEqual(scan?.item.id, "spikes")
        XCTAssertEqual(scan?.dropped, "Hellion")
        XCTAssertEqual(scan?.result.exact, true)
        check(screen(bare), fails: nil, "stats match")
        check(screen(bare + " HP: 96"), fails: "a", "extra stat")
        check(screen(bare.replacingOccurrences(of: "Dex: 134 (+134)", with: "")), fails: "a", "missing stat")
        check(screen(bare.replacingOccurrences(of: "Ward: 152%", with: "Ward: 90%")), fails: "b", "no single quality")
        check(screen(bare.replacingOccurrences(of: "Dex: 134", with: "Dex: 150")), fails: "b", "a stat that takes no quality reads otherwise")
        check(screen(bare, word: "Superior "), fails: "c", "quality outside the word's range")
        check(screen("Ward: 52%", name: "Shield", word: ""), fails: "d", "one-stat base")
        // Two adornments of "Att: 10 HP: 48", all slots read and not.
        let adorned = screen("HP: 96 Att: 1 399 Dex: 134 | Ward: 152% Crit: 11%")
        var read = Adornments()
        read.add(lines: "ADORNMENTS | Ruby | Att: 10 HP: 48".components(separatedBy: " | "))
        check(adorned, adornments: read, fails: "a", "adorned without Slots")
        read.add(lines: "Att: 10 HP: 48 | Slots 2/9".components(separatedBy: " | "))
        check(adorned, adornments: read, fails: nil, "adorned with Slots read")
    }

    /// The Loupe's rating still decides the quality, for a name that passes and for one that does not.
    func testARatingStillCounts() {
        let rated = { (stats: String) in "Demonforged Hellion Spikes | Inventory | Demonforged Hellion Spikes | Level 12 | Rating: 98.5 | STATS | \(stats) | DETAILS".components(separatedBy: " | ") }
        XCTAssertEqual(Scan(lines: rated(bare), catalog: catalog)?.ratingAgrees, true)
        let other = Scan(lines: rated(bare + " HP: 96"), catalog: catalog)
        XCTAssertEqual(other?.result.quality, 195)
        XCTAssertEqual(other?.item.name, "Hellion Spikes")
        XCTAssertNil(other?.dropped)
    }

    func testElementWordsAndListedNamesAreNotTouched() {
        XCTAssertNil(Scan.unlisted(screen: screen(bare, unknown: "Impious "), catalog: catalog))
        XCTAssertNil(Scan(screen: screen(bare, unknown: "Impious "), catalog: catalog)?.dropped)
        XCTAssertEqual(Scan(screen: screen(bare, unknown: "Impious Hellion "), catalog: catalog)?.dropped, "Hellion")
    }

    /// A word that makes another item fails by itself when its own item is missing: its stats are not the base's.
    func testAWordThatMakesAnotherItemDoesNotPassForIt() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let base = try XCTUnwrap(Catalog.bundled.matches(name: "Stonewarg Grimoire").first)
        let without = Catalog(items: [base])
        for name in ["Arisen Stonewarg Grimoire", "Fey Stonewarg Grimoire"] {
            let other = try XCTUnwrap(Catalog.bundled.matches(name: name).first, name)
            let stats = other.stats.map { key, value in
                let shown = Assessment.value(of: key, base: value, level: 1, quality: 180, bossScaling: other.boss > 0)
                return "\(ItemScreen.statKeys.first { $0.value == key }!.key): \(shown)"
            }.joined(separator: " ")
            let title = "Ornate " + name
            let page = "\(title) | Inventory | \(title) | STATS | \(stats) | DETAILS".components(separatedBy: " | ")
            XCTAssertNil(Scan(lines: page, catalog: without), "\(name): \(stats)")
            XCTAssertNotNil(Scan(lines: page), name)
        }
    }

    /// The game leaves the brackets out for a stat that equals the equipped item's: on any row, any of them.
    func testEveryStatIsReadWithAndWithoutItsComparison() {
        let rows = [["HP: o", "Mana: 79", "Att: 1 379"], ["Mag: o", "Def: 12", "Res: 8", "Dex: 134"], ["Ward: 59%", "Foresight: o", "Crit: 2%"]]
        let expected = ["hp": 0, "mana": 79, "attack": 1379, "magic": 0, "defense": 12, "resistance": 8, "dexterity": 134, "ward": 59, "foresight": 0, "crit": 2]
        // Which places on each row have no comparison: none, all, the first, the middle one, the last, two of three.
        let without: [(Int, Int) -> Bool] = [{ _, _ in false }, { _, _ in true }, { at, _ in at == 0 }, { at, n in at == n / 2 },
                                             { at, n in at == n - 1 }, { at, _ in at != 1 }]
        for (number, bare) in without.enumerated() {
            let lines = rows.map { row in row.enumerated().map { bare($0.offset, row.count) ? $0.element : "\($0.element) (-1 210)" }.joined(separator: " ") }
            XCTAssertEqual(ItemScreen.statBlock(["STATS"] + lines + ["DETAILS"]), expected, "pattern \(number)")
            // Each row read as its cells, one a line.
            let cells = rows.flatMap { row in row.enumerated().map { bare($0.offset, row.count) ? $0.element : "\($0.element) (+3)" } }
            XCTAssertEqual(ItemScreen.statBlock(["STATS"] + cells), expected, "pattern \(number), a line each")
        }
    }
}
