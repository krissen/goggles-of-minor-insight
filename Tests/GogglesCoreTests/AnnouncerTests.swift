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

    func testSearchingLastsWhileNoQualityFits() {
        _ = see(axe(999))
        XCTAssertTrue(announcer.searching)
        // Seen twice: one differing value is at first taken for a misread.
        _ = see(axe(136))
        _ = see(axe(136))
        XCTAssertFalse(announcer.searching)
    }
}
