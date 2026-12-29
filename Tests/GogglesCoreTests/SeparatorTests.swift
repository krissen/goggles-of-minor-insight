import XCTest
@testable import GogglesCore

/// The thousands separator in a stat line. The phone this was built on writes a space; other phones may not.
final class SeparatorTests: XCTestCase {
    private func stats(_ line: String) -> [String: Int] { ItemScreen.statBlock(["STATS", line]) ?? [:] }

    func testStatLines() {
        let cases: [(String, [String: Int])] = [
            ("Att: 1654", ["attack": 1654]),
            ("Att: 1 654", ["attack": 1654]),
            ("Att: 1\u{202F}654", ["attack": 1654]),
            ("Att: 1\u{00A0}654", ["attack": 1654]),
            ("Att: 1,654", ["attack": 1654]),
            ("Att: 1.654", ["attack": 1654]),
            ("Att: 1'654", ["attack": 1654]),
            ("Att: 1’654", ["attack": 1654]),
            ("Att: -1 634", ["attack": -1634]),
            ("Att: -1,634", ["attack": -1634]),
            ("HP: 12 345 678", ["hp": 12_345_678]),
            ("HP: 12,345,678", ["hp": 12_345_678]),
            ("HP: 12.345.678", ["hp": 12_345_678]),
            ("Att: 1,654 (+1,366) Mag: 2.052", ["attack": 1654, "magic": 2052]),
            ("Crit: 24% (+23)", ["crit": 24]),
            ("Ward: 202% (+182)", ["ward": 202]),
            // Not three digits, so not a separator. The page shows whole per cents, and this stays as it was.
            ("Ward: 1,5%", ["ward": 1]),
            ("Att: 329, 316", ["attack": 329]),
            ("Def: 135 Res: 135", ["defense": 135, "resistance": 135]),
            ("47 428 715 341", [:]),
        ]
        for (line, expected) in cases { XCTAssertEqual(stats(line), expected, line) }
    }

    func testTheRatingKeepsItsDecimal() {
        for (text, rating) in [("Rating: 99.0/100", 99.0), ("Rating: 99,0/100", 99.0), ("Rating: 100/100", 100.0)] {
            XCTAssertEqual(ItemScreen(lines: ["X", "Inventory", "X", text, "STATS", "DETAILS"])?.rating, rating, text)
        }
    }

    func testRowsBesideAStatRow() {
        let screen = ItemScreen(lines: ["X", "Inventory", "X", "Level 10", "STATS", "Att: 1,654", "Def: 26", "DETAILS", "Slots 1/4"])
        XCTAssertEqual(screen?.level, 10)
        XCTAssertEqual(screen?.stats, ["attack": 1654, "defense": 26])
        XCTAssertEqual(Adornments.row("Att: 1,024 Mag: 19"), ["attack": 1024, "magic": 19])
        XCTAssertEqual(Adornments.row("Att: 19, Mag: 19"), nil)
    }

    // An invented item in the comma form and in the full stop form, followed as the app follows it.
    private let catalog = Catalog(items: [CatalogItem(id: "test-maul", name: "Test Maul", stats: ["attack": 1000, "magic": 900], boss: -1)])

    private func page(_ separator: String) -> [String] {
        ["Ornate Test Maul", "Inventory", "Ornate Test Maul", "Level 10", "STATS",
         "Att: 3\(separator)600 (+1\(separator)366) Mag: 3\(separator)240", "DETAILS"]
    }

    func testInventedPagesInOtherForms() {
        for (separator, scalar) in [(",", ","), (".", ".")] as [(String, Character)] {
            var tracker = Tracker()
            let first = tracker.read(lines: page(separator), whole: page(separator), catalog: catalog)
            XCTAssertEqual(first.scan?.result.quality, 180, separator)
            XCTAssertEqual(first.separator, scalar, separator)
            // Said once for each item.
            XCTAssertNil(tracker.read(lines: page(separator), whole: page(separator), catalog: catalog).separator)
        }
        var tracker = Tracker()
        XCTAssertNil(tracker.read(lines: page(" "), whole: page(" "), catalog: catalog).separator)
    }
}
