import XCTest
@testable import GogglesCore

/// The whole way from the lines of a screen to a name, on invented items. The catalog built from YACO is
/// not in the repository, so these are the tests of that way that run everywhere. Every number shown is
/// computed with `Assessment.stat`, and none is taken from the game.
final class OwnCatalogTests: XCTestCase {
    private let catalog = Catalog(items: [
        CatalogItem(id: "plate", name: "Test Plate", stats: ["defense": 300, "resistance": 120, "hp": -90], boss: -1),
        CatalogItem(id: "arisen-plate", name: "Arisen Test Plate", stats: ["defense": 400, "resistance": 160, "hp": -120], boss: -1),
        CatalogItem(id: "lyre", name: "Test Lyre", stats: ["attack": 500, "magic": 400], boss: -1, celestial: true),
        CatalogItem(id: "idol", name: "Test Idol", stats: ["ward": 9], boss: 1),
        CatalogItem(id: "charm", name: "Test Charm", stats: [:], boss: 0, place: "accessory"),
    ])
    private func lines(_ text: String) -> [String] { text.components(separatedBy: " | ") }
    private func shown(_ base: Int, level: Int, quality: Int, boss: Bool = false, celestial: Bool = false) -> Int {
        Assessment.stat(base: base, level: level, quality: quality, bossScaling: boss, celestial: celestial)
    }

    /// A Demonforged armour with a stat below zero and three kinds of adornment, one of them twice and one
    /// on two lines, read from frames that each show a row of the frame before.
    func testForgedAdornedArmourThroughTheTracker() throws {
        let (def, res, hp) = (shown(400, level: 12, quality: 176), shown(160, level: 12, quality: 176), shown(-120, level: 12, quality: 176))
        // What the four adornments add: 2 × (Def 6, Res 6), (HP 12, Def 8), (HP 9, Def 3, Res 3, Ward 2).
        let top = "Demonforged Shocking Arisen Test Plate | Inventory | Demonforged Shocking Arisen Test Plate | Level 12 | STATS"
            + " | HP: \(hp + 21) Def: \(def + 23) Res: \(res + 15) | Ward: 2% | ADORNMENTS | Test Gem | Def: 6 Res: 6"
        var tracker = Tracker()
        let first = try XCTUnwrap(tracker.read(lines: lines(top), whole: lines(top), catalog: catalog).scan)
        XCTAssertEqual(first.item.id, "arisen-plate")
        XCTAssertFalse(first.result.exact)
        let middle = lines("Def: 6 Res: 6 | Test Gem | Def: 6 Res: 6 | Test Stone | HP: 12 Def: 8")
        XCTAssertNil(tracker.read(lines: middle, whole: middle, catalog: catalog).scan?.result.exact == true ? () : nil)
        let last = lines("HP: 12 Def: 8 | Test Charm | of armour when adorned upon it. | HP: 9 Def: 3 Res: 3 | Ward: 2% | DETAILS | Slots 4/6")
        let reading = tracker.read(lines: last, whole: last, catalog: catalog)
        XCTAssertTrue(reading.slotsRead)
        let scan = try XCTUnwrap(reading.scan)
        XCTAssertEqual(scan.generatedName, "176% Arisen Test Plate")
        XCTAssertEqual(NameTemplate.render("{forged}% {element} {rating}", scan: scan), "178% Shocking 89.0")
    }

    /// A celestial weapon is at level 20 and gets nothing for it, unlike a forged item.
    func testCelestialWeaponGetsNoForgeBonus() throws {
        let (att, mag) = (shown(500, level: 20, quality: 100, celestial: true), shown(400, level: 20, quality: 100, celestial: true))
        let scan = try XCTUnwrap(Scan(lines: lines("Test Lyre | Inventory | Test Lyre | Level 20 | STATS | Att: \(att) Mag: \(mag) | DETAILS | Slots 0/5"), catalog: catalog))
        XCTAssertTrue(scan.result.exact)
        XCTAssertEqual(scan.result.quality, 100)
        XCTAssertEqual(scan.generatedName, "Test Lyre")
        XCTAssertEqual(NameTemplate.render("{base} {quality.range}% [{forged}] L{level}", scan: scan), "Test Lyre [] L20")
    }

    /// A small stat cannot tell neighbouring qualities apart: the name carries the lowest that fits.
    func testASmallStatGivesARangeAndTheNameItsLowEnd() throws {
        let ward = shown(9, level: 10, quality: 185, boss: true)
        let scan = try XCTUnwrap(Scan(lines: lines("Ornate Test Idol | Inventory | Ornate Test Idol | Level 10 | STATS | Ward: \(ward)% | DETAILS"), catalog: catalog))
        XCTAssertTrue(scan.result.range.contains(185))
        XCTAssertGreaterThan(scan.result.range.count, 1)
        XCTAssertTrue(scan.generatedName.hasPrefix("\(scan.result.range.lowerBound)"), scan.generatedName)
    }

    /// An item without assessable stats gets its quality from the game's rating, and is known by its catalog name.
    func testAnItemWithoutStatsIsAssessedFromTheRating() throws {
        let scan = try XCTUnwrap(Scan(lines: lines("Ornate Angelic Test Charm | Inventory | Ornate Angelic Test Charm | Level 10 | Rating: 90.0 | STATS | DETAILS"), catalog: catalog))
        XCTAssertEqual(scan.item.id, "charm")
        XCTAssertEqual(scan.item.place, "accessory")
        XCTAssertEqual(scan.result, .init(quality: 180, range: 180...180, exact: true))
        XCTAssertNil(scan.ratingAgrees)
        XCTAssertEqual(NameTemplate.render("{quality}% {element} {base}", scan: scan), "180% Angelic Test Charm")
    }

    /// Without a rating there is nothing to assess it from: no scan, with or without a stat on the screen.
    func testAnItemWithoutStatsAndWithoutARatingGivesNoScan() {
        for stats in ["STATS", "STATS | Def: 5"] {
            XCTAssertNil(Scan(lines: lines("Ornate Test Charm | Inventory | Ornate Test Charm | Level 10 | \(stats) | DETAILS"), catalog: catalog), stats)
        }
    }

    func testCatalogReadsWithAndWithoutAPlace() throws {
        let json = #"[{"id":"a","name":"A","stats":{},"boss":0,"place":"accessory"},{"id":"b","name":"B","stats":{"magic":1},"boss":-1}]"#
        let items = try JSONDecoder().decode([CatalogItem].self, from: Data(json.utf8))
        XCTAssertEqual(items.map(\.place), ["accessory", nil])
        XCTAssertEqual(items[0].stats, [:])
    }

    /// The quality word in the name bounds the answer: stats that only fit outside its class fit nothing.
    func testStatsOutsideTheShownClassAreNotAnAnswer() throws {
        let def = shown(300, level: 10, quality: 150), res = shown(120, level: 10, quality: 150), hp = shown(-90, level: 10, quality: 150)
        let scan = try XCTUnwrap(Scan(lines: lines("Ornate Test Plate | Inventory | Ornate Test Plate | Level 10 | STATS | HP: \(hp) Def: \(def) Res: \(res) | DETAILS"), catalog: catalog))
        XCTAssertFalse(scan.result.exact)
    }
}
