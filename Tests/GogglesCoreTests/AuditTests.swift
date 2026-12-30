import XCTest
@testable import GogglesCore

/// Cases from a review of the assessment on 2026-12-27, each of which gave a wrong outcome before.
final class AuditTests: XCTestCase {
    private let catalog = Catalog(items: [CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80], boss: -1)])
    private func lines(_ text: String) -> [String] { text.components(separatedBy: " | ") }
    /// An axe at 170 % shows 136; one adornment adds 4.
    private let top = "Ornate Axe | Inventory | Ornate Axe | STATS | Att: 140 | ADORNMENTS"

    private func read(_ tracker: inout Tracker, _ text: String) -> Tracker.Reading {
        tracker.read(lines: lines(text), whole: lines(text), catalog: catalog)
    }

    func testFilledSlotsWithNoRowReadAreNotAnOutcome() {
        var tracker = Tracker()
        _ = read(&tracker, top)
        let slots = read(&tracker, "DETAILS | Slots 1/2")
        XCTAssertEqual(slots.scan?.result.exact, false)
        XCTAssertTrue(slots.slotsRead)
        _ = read(&tracker, top)
        XCTAssertEqual(read(&tracker, "ADORNMENTS | Att: 4 | DETAILS | Slots 1/2").scan?.generatedName, "170% Axe")
    }

    func testAStillScreenWithItsSlotsInViewReportsThemOnce() {
        var tracker = Tracker()
        let whole = top + " | Att: 3 | DETAILS | Slots 1/2"
        XCTAssertTrue(read(&tracker, whole).slotsRead)
        XCTAssertFalse(read(&tracker, whole).slotsRead)
    }

    func testAMisreadRowIsForgottenWhenTheTopIsSeenAgain() {
        var tracker = Tracker()
        _ = read(&tracker, top)
        XCTAssertEqual(read(&tracker, "ADORNMENTS | Att: 3 | Att: 4 | DETAILS | Slots 1/2").scan?.result.exact, false)
        _ = read(&tracker, top)
        XCTAssertEqual(read(&tracker, "ADORNMENTS | Att: 4 | DETAILS | Slots 1/2").scan?.generatedName, "170% Axe")
    }

    /// Three adornments, and a scroll so fast that the second never showed in a frame.
    func testRowsThatFollowOnNothingSeenLeaveTheItemUnsolved() {
        var tracker = Tracker()
        _ = read(&tracker, "Ornate Axe | Inventory | Ornate Axe | STATS | Att: 142 | ADORNMENTS | Att: 4")
        let jumped = read(&tracker, "Att: 2 | DETAILS | Slots 2/3")
        XCTAssertTrue(tracker.adornments.gap)
        XCTAssertEqual(jumped.scan?.result.exact, false)
        // From the top again, with each frame showing a row of the one before.
        _ = read(&tracker, "Ornate Axe | Inventory | Ornate Axe | STATS | Att: 142 | ADORNMENTS | Att: 4")
        XCTAssertFalse(tracker.adornments.gap)
        XCTAssertEqual(read(&tracker, "Att: 4 | Att: 2 | DETAILS | Slots 2/3").scan?.generatedName, "170% Axe")
    }

    func testOneMissedValueAtTheTopKeepsTheItem() {
        let catalog = Catalog(items: [CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80, "defense": 40], boss: -1)])
        var tracker = Tracker()
        let whole = lines("Ornate Axe | Inventory | Ornate Axe | STATS | Att: 136 Def: 68 | DETAILS")
        let partial = lines("Ornate Axe | Inventory | Ornate Axe | STATS | Att: 136 | DETAILS")
        _ = tracker.read(lines: whole, whole: whole, catalog: catalog)
        _ = tracker.read(lines: partial, whole: partial, catalog: catalog)
        XCTAssertEqual(tracker.items, 1)
        XCTAssertEqual(tracker.held?.stats.count, 2)
        // The same reading twice is another item of the same name.
        _ = tracker.read(lines: partial, whole: partial, catalog: catalog)
        XCTAssertEqual(tracker.items, 2)
    }

    func testAMissedRatingOrLevelLineKeepsTheItem() {
        let top = "Ornate Axe | Inventory | Ornate Axe | Level 10 | Rating: 93.5/100 | STATS | Att: 317 | DETAILS"
        for missed in ["Rating: 93.5/100 | ", "Level 10 | "] {
            var tracker = Tracker()
            _ = read(&tracker, top)
            _ = read(&tracker, top.replacingOccurrences(of: missed, with: ""))
            XCTAssertEqual(tracker.items, 1, missed)
        }
        // A rating that turns up is the loupe's doing and counts at once: a still screen may give only one frame.
        var tracker = Tracker()
        _ = read(&tracker, top.replacingOccurrences(of: "Rating: 93.5/100 | ", with: ""))
        XCTAssertEqual(read(&tracker, top).scan?.generatedName, "187% Axe")
    }

    /// The game writes a rating with one decimal, 0 or 5. A reading without that is not the rating.
    func testARatingThatLostItsPointIsReadRightOrNotAtAll() {
        func rating(_ read: String) -> Double? {
            ItemScreen(lines: lines("Ornate Axe | Inventory | Ornate Axe | Rating: \(read) | STATS | Att: 136 | DETAILS"))?.rating
        }
        for read in ["39.5/100", "39,5/100", "39·5/100", "39•5/100", "39-5/100", "39 5/100", "39. 5/100", "39.5/100 Locked", "39.5"] {
            XCTAssertEqual(rating(read), 39.5, read)
        }
        XCTAssertEqual(rating("46.0/100"), 46)
        XCTAssertEqual(rating("100.0/100"), 100)
        for read in ["395/100", "39/100", "39 /100", "39.3/100", "39 57100", "39.o/100", "3 95/100", "101.5/100"] {
            XCTAssertNil(rating(read), read)
        }
    }

    /// From the phone: the point of "39.5" read as a space gave 39, and with it another quality than the game shows.
    func testARatingWithItsPointReadAsASpaceGivesTheSameQuality() {
        func quality(_ rating: String) -> Int? {
            Scan(lines: lines("Ornate Axe | Inventory | Ornate Axe | Rating: \(rating)/100 | STATS | Att: 136 | DETAILS"), catalog: catalog)?.result.quality
        }
        XCTAssertEqual(quality("93 5"), 187)
    }

    func testARatingOutsideTheShownClassIsNotUsed() {
        func quality(_ rating: String) -> Int? {
            Scan(lines: lines("Ornate Axe | Inventory | Ornate Axe | Rating: \(rating)/100 | STATS | Att: 136 | DETAILS"), catalog: catalog)?.result.quality
        }
        XCTAssertEqual(quality("93.5"), 187)
        XCTAssertEqual(quality("93,5"), 187)
        XCTAssertEqual(quality("935"), 170)   // from the stats
        XCTAssertEqual(quality("9.35"), 170)  // 19 % is not Ornate
    }

    func testSlotCountsThatCannotBeAreIgnored() {
        XCTAssertEqual(Adornments.slots("Slots 5/8"), 5)
        XCTAssertEqual(Adornments.slots("Slots 0/6 3"), 0)
        XCTAssertEqual(Adornments.slots("Slots 6/6 g"), 6)
        XCTAssertNil(Adornments.slots("Slots 12112"))
        XCTAssertNil(Adornments.slots("Slots 9/8"))
        XCTAssertNil(Adornments.slots("Slots 120/212"))
    }

    func testAnItemsOwnRowAboveTheAbilityIsNoAdornment() {
        var rows = Adornments()
        rows.add(lines: lines("Crit: 2% | DRAGON | ABILITY | Flame | ADORNMENTS | Att: 4"))
        XCTAssertEqual(rows.kinds, [["attack": 4]])
    }

    func testEitherApostropheFindsTheItem() {
        let catalog = Catalog(items: [CatalogItem(id: "boots", name: "Mochi’s Boots", stats: ["defense": 10], boss: -1)])
        XCTAssertEqual(catalog.matches(name: "Mochi's Boots").count, 1)
    }

    func testAnAbsurdlyLongNumberDoesNotCrash() {
        XCTAssertEqual(Assessment.quality(observed: 123_456_789_012_345_678, base: 80, level: 1, bossScaling: false)?.exact, false)
        XCTAssertNil(Adornments.row("Att: 1234567890123456789"))
        let huge = "Ornate Axe | Inventory | Ornate Axe | Level 1234567890123456789 | STATS | Att: 136 | DETAILS"
        XCTAssertEqual(Scan(lines: lines(huge), catalog: catalog)?.result.exact, false)
    }

    func testOnlyAnElementWordIsDroppedFromAName() {
        let catalog = Catalog(items: [CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80], boss: -1),
                                      CatalogItem(id: "wild-axe", name: "Wild Axe", stats: ["attack": 90], boss: -1)])
        XCTAssertEqual(catalog.matches(name: "Angelic Axe").map(\.id), ["axe"])
        XCTAssertEqual(catalog.matches(name: "Icy Angelic Axe").map(\.id), ["axe"])
        XCTAssertEqual(catalog.matches(name: "Wild Axe").map(\.id), ["wild-axe"])  // a name in the catalog comes first
        XCTAssertTrue(catalog.matches(name: "Battle Axe").isEmpty)
        XCTAssertTrue(catalog.matches(name: "Arlsen Axe").isEmpty)
    }
}
