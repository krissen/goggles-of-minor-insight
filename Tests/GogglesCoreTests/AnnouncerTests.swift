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
        let table: [(screen: String, outcome: ItemOutcome, insert: String, title: String, notice: String)] = [
            (screen("Ornate Axe", "Att: 136"), .assessed, "170% Axe", "170% Axe", "Ornate Axe, level 1"),
            (screen("Star", "Att: 80"), .celestial, "Star", "Star", "Level 1. Celestial weapons have no quality."),
            (screen("Ornate Axe", "Att: 90"), .scroll, "Axe", "Ornate Axe", "The quality is not certain (found 112%). If it is adorned, scroll slowly down to Slots under DETAILS."),
            (screen("Ornate Axe", "Att: 90") + " | Slots 0/3 | Max: 3", .unexplained, "Axe", "Ornate Axe", "The quality is not certain (found 112%)."),
            (screen("Enchanted Shield", "Ward: 5", "random"), .random, "Enchanted Shield", "Enchanted Shield", "A randomly generated item cannot be assessed."),
            (screen("Broken Pike", "Att: 9"), .unlisted, "Pike", "Broken Pike", "Not in the catalog."),
            (screen("Broken Bag", "Att: 0 Mag: 0"), .unassessable, "Bag", "Broken Bag", "The catalog has no stats for this item."),
        ]
        for row in table {
            var (tracker, announcer) = (Tracker(), Announcer())
            let lines = row.screen.components(separatedBy: " | ")
            let notice = announcer.take(tracker.read(lines: lines, whole: lines, catalog: catalog), items: tracker.items, template: NameTemplate.standard)
            XCTAssertEqual(announcer.outcome, row.outcome, row.screen)
            XCTAssertEqual(announcer.insert, row.insert, row.screen)
            XCTAssertEqual(notice?.detail, row.notice, row.screen)
            XCTAssertEqual(notice?.title, row.title, row.screen)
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
