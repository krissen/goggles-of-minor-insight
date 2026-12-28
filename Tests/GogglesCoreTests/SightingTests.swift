import XCTest
@testable import GogglesCore

final class SightingTests: XCTestCase {
    private func list(_ name: String = "Ember build", items: [String] = ["ash-wand"]) -> Wishlist {
        Wishlist(format: 1, name: name, entries: items.map { .init(slot: "weapon", item: $0, name: $0) })
    }

    func testAScanIsKeptOnEveryListTheItemIsOnAndOnNoOther() {
        var lists = [list(), list("Tide build", items: ["oak-rod"]), list("Third")]
        XCTAssertEqual(lists.keep(Sighting(day: "2026-12-01", quality: 182...183), of: "ash-wand"), 2)
        XCTAssertEqual(lists[0].scans?["ash-wand"]?.quality, 182...183)
        XCTAssertNil(lists[1].scans)
    }

    func testTheLastScanAndTheBestAreKept() {
        var lists = [list()]
        func scan(_ day: String, _ quality: ClosedRange<Int>?) -> Sighting? {
            lists.keep(Sighting(day: day, quality: quality), of: "ash-wand")
            return lists[0].scans?["ash-wand"]
        }
        _ = scan("2026-12-01", 188...188)
        let worse = scan("2026-12-02", 170...171)
        XCTAssertEqual(worse?.day, "2026-12-02")
        XCTAssertEqual(worse?.quality, 170...171)
        XCTAssertEqual(worse?.best, 188...188)
        // Adornments not read: scanned, and no quality to say.
        let unread = scan("2026-12-03", nil)
        XCTAssertNil(unread?.quality)
        XCTAssertEqual(unread?.best, 188...188)
        XCTAssertEqual(scan("2026-12-04", 192...192)?.best, 192...192)
    }

    func testAListThatWantsAStatLowCallsTheLowerPieceTheBest() {
        var low = list()
        low.statPriority = ["defense:low"]
        var lists = [low]
        lists.keep(Sighting(day: "2026-12-01", quality: 190...190, stats: ["defense": 40]), of: "ash-wand")
        lists.keep(Sighting(day: "2026-12-02", quality: 120...120, stats: ["defense": 25]), of: "ash-wand")
        lists.keep(Sighting(day: "2026-12-03", quality: 200...200, stats: ["defense": 42]), of: "ash-wand")
        XCTAssertEqual(lists[0].scans?["ash-wand"]?.best, 120...120)
    }

    func testAnOlderSightingFromAFileDoesNotTakeTheNewersPlace() {
        var here = [list()], file = [list()]
        here.keep(Sighting(day: "2026-12-10", quality: 180...180), of: "ash-wand")
        file.keep(Sighting(day: "2026-12-01", quality: 192...192), of: "ash-wand")
        XCTAssertEqual(here.add(file), 0, "it is the same list")
        XCTAssertEqual(here[0].scans?["ash-wand"]?.day, "2026-12-10")
        XCTAssertEqual(here[0].scans?["ash-wand"]?.quality, 180...180)
        XCTAssertEqual(here[0].scans?["ash-wand"]?.best, 192...192)
    }

    func testTheFileOfAllDataCarriesTheScansAndASharedListDoesNot() throws {
        var lists = [list()]
        lists.keep(Sighting(day: "2026-12-10", quality: 180...181, stats: ["magic": 100]), of: "ash-wand")
        let whole = try JSONDecoder().decode([Wishlist].self, from: JSONEncoder().encode(lists))
        XCTAssertEqual(whole, lists)
        let shared = try JSONEncoder().encode(lists[0].shared)
        XCTAssertFalse(String(decoding: shared, as: UTF8.self).contains("scans"))
        // A list file that has them all the same does not bring another player's scans.
        XCTAssertNil(Wishlist.read(try JSONEncoder().encode(lists[0]))?.scans)
    }

    func testAListFromBeforeTheScansLoads() throws {
        let old = #"{"format": 1, "name": "Ember build", "entries": []}"#
        XCTAssertNil(try JSONDecoder().decode(Wishlist.self, from: Data(old.utf8)).scans)
    }

    func testWhatWasOnAnItemOutlastsAScanThatDidNotComeToTheAdornments() {
        var lists = [list()]
        let wearing = Adornments.Wearing(worn: [.init(name: "Ember Ruby", count: 2)])
        lists.keep(Sighting(day: "2026-12-01", name: "188% Ash Wand", wearing: wearing), of: "ash-wand")
        lists.keep(Sighting(day: "2026-12-02", name: "Ash Wand"), of: "ash-wand")
        XCTAssertEqual(lists[0].scans?["ash-wand"]?.name, "Ash Wand")
        XCTAssertEqual(lists[0].scans?["ash-wand"]?.wearing, wearing)
    }

    func testAMutedListIsNotHeardAndAListSentOnIsNotMuted() throws {
        var lists = [list(), list("Third")]
        lists[0].muted = true
        XCTAssertEqual(lists.heard.map(\.name), ["Third"])
        XCTAssertEqual(try JSONDecoder().decode([Wishlist].self, from: JSONEncoder().encode(lists)), lists)
        XCTAssertNil(lists[0].shared.muted)
        XCTAssertTrue(lists[0].same(as: list()))
    }
}
