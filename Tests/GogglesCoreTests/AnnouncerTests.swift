import XCTest
@testable import GogglesCore

final class AnnouncerTests: XCTestCase {
    private let catalog = Catalog(items: [CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80], boss: -1)])
    private var tracker = Tracker()
    private var announcer = Announcer()

    private func see(_ text: String) -> Announcer.Notice? {
        let lines = text.components(separatedBy: " | ")
        return announcer.take(tracker.read(lines: lines, whole: lines, catalog: catalog), items: tracker.items,
                              template: NameTemplate.standard)
    }
    private func axe(_ attack: Int) -> String { "Ornate Axe | Inventory | Ornate Axe | STATS | Att: \(attack) | DETAILS" }

    func testAnItemIsAnnouncedOnceAndAnotherOfTheSameNameAgain() {
        XCTAssertEqual(see(axe(136))?.title, "170% Axe")
        XCTAssertNil(see(axe(136)))
        _ = see("Ornate Pike | Inventory | Ornate Pike | STATS | Att: 9 | DETAILS")
        XCTAssertEqual(see(axe(136))?.title, "170% Axe")
    }

    func testAChosenNameIsHeldUntilAnotherItemIsRead() {
        _ = see(axe(136))
        announcer.choose("90% Pike")
        XCTAssertEqual(announcer.offered, "90% Pike")
        // Frames without an item, of the item still held, and of another screen with stats but no name.
        _ = see("Inventory")
        _ = see(axe(136))
        _ = see("Inventory | STATS | Att: 9 | Def: 4 | DETAILS")
        XCTAssertEqual(announcer.offered, "90% Pike")
        // A capture begun again keeps it, with nothing else held.
        (tracker, announcer) = (Tracker(), { announcer.restart(); return announcer }())
        _ = see("Inventory")
        XCTAssertEqual(announcer.offered, "90% Pike")
        _ = see(axe(136))
        XCTAssertEqual(announcer.offered, "170% Axe")
        XCTAssertNil(announcer.chosen)
    }

    func testAReadingMakesARowForTheItemList() throws {
        func entry(_ text: String) -> ItemLog.Entry? {
            let lines = text.components(separatedBy: " | ")
            let reading = tracker.read(lines: lines, whole: lines, catalog: catalog)
            _ = announcer.take(reading, items: tracker.items, template: NameTemplate.standard)
            return ItemLog.Entry(reading: reading, name: announcer.insert, read: Date())
        }
        let found = try XCTUnwrap(entry(axe(136)))
        XCTAssertEqual([found.item, found.base, found.word, found.name], ["axe", "Axe", "ornate", "170% Axe"])
        XCTAssertEqual(found.copy.quality, 170...170)
        let unknown = try XCTUnwrap(entry("Pike | Inventory | Pike | STATS | Att: 9 | DETAILS"))
        XCTAssertEqual([unknown.item, unknown.base, unknown.word, unknown.name], [nil, "Pike", nil, "Pike"])
        XCTAssertNil(unknown.copy.quality)
        XCTAssertNil(entry("Inventory"))
    }

    func testEveryUnknownItemIsAnnouncedAndLeavesNoName() {
        XCTAssertEqual(see("Pike | Inventory | Pike | STATS | Att: 9 | DETAILS")?.title, "Pike")
        XCTAssertEqual(announcer.name, "")
        XCTAssertNil(see("Pike | Inventory | Pike | STATS | Att: 9 | DETAILS"))
        XCTAssertEqual(see("Maul | Inventory | Maul | STATS | Att: 9 | DETAILS")?.title, "Maul")
    }

    func testAQualityAboveTheCapIsToldAsSuch() {
        XCTAssertEqual(see(axe(170))?.detail, "The stats give 212%, more than any item has, so it is adorned. Scroll slowly down to Slots under DETAILS.")
    }

    func testOneValueOutsideTheClassIsNotToldAsSeveral() {
        XCTAssertEqual(see("Axe | Inventory | Axe | STATS | Att: 90 | DETAILS")?.detail,
                       "The quality is not certain (found 112%). If it is adorned, scroll slowly down to Slots under DETAILS.")
    }

    /// Every outcome of an assessment: what the notice says, what a tap on the keyboard inserts, and the icon.
    func testEveryOutcomeHasItsSentenceItsNameToInsertAndItsIcon() {
        let catalog = Catalog(items: [
            CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80], boss: -1),
            CatalogItem(id: "bag", name: "Bag", stats: [:], boss: 1),
            CatalogItem(id: "rod", name: "Rod", stats: ["attack": 80], boss: -1),
            CatalogItem(id: "star", name: "Star", stats: ["attack": 80], boss: -1, celestial: true),
        ])
        func screen(_ name: String, _ stats: String, _ more: String = "DETAILS") -> String {
            "\(name) | Inventory | \(name) | \(more == "random" ? "(This is a randomly generated item) | " : "")STATS | \(stats) | DETAILS"
        }
        let table: [(screen: String, outcome: ItemOutcome, insert: String, notice: String)] = [
            (screen("Ornate Axe", "Att: 136"), .assessed, "170% Axe", "Ornate Axe, level 1"),
            (screen("Star", "Att: 80"), .celestial, "Star", "Level 1. Celestial weapons have no quality."),
            (screen("Ornate Axe", "Att: 90"), .scroll, "Ornate Axe", "The quality is not certain (found 112%). If it is adorned, scroll slowly down to Slots under DETAILS."),
            (screen("Ornate Axe", "Att: 90") + " | Slots 0/3 | Max: 3", .unexplained, "Ornate Axe", "The quality is not certain (found 112%)."),
            (screen("Enchanted Shield", "Ward: 5", "random"), .random, "Enchanted Shield", "A randomly generated item cannot be assessed."),
            (screen("Broken Pike", "Att: 9"), .unlisted, "Broken Pike", "Not in the catalog."),
            (screen("Broken Bag", "Att: 0 Mag: 0"), .unassessable, "Broken Bag", "The catalog has no stats for this item."),
        ]
        for row in table {
            var (tracker, announcer) = (Tracker(), Announcer())
            let lines = row.screen.components(separatedBy: " | ")
            let notice = announcer.take(tracker.read(lines: lines, whole: lines, catalog: catalog), items: tracker.items, template: NameTemplate.standard)
            XCTAssertEqual(announcer.outcome, row.outcome, row.screen)
            XCTAssertEqual(announcer.insert, row.insert, row.screen)
            XCTAssertEqual(notice?.detail, row.notice, row.screen)
            XCTAssertEqual(notice?.title, row.insert, row.screen)
        }
        XCTAssertEqual(Set(table.map(\.outcome)).union([.unread]), Set(ItemOutcome.allCases))
    }

    func testAnotherItemsStatsUnderAHiddenNameLeaveNothingToInsert() {
        _ = see(axe(136))
        _ = see("STATS | Att: 9 Mag: 9 | DETAILS | Inventory")
        _ = see("Inventory | STATS | DETAILS")
        XCTAssertEqual(announcer.outcome, .unread)
        XCTAssertEqual(announcer.insert, "")
    }

    func testSearchingLastsWhileNoQualityFits() {
        _ = see(axe(999))
        XCTAssertTrue(announcer.searching)
        // Seen twice: one differing value is at first taken for a misread.
        _ = see(axe(136))
        _ = see(axe(136))
        XCTAssertFalse(announcer.searching)
    }
}
