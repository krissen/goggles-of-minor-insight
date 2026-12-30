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

    private func copy(_ attack: Int, _ quality: Int, day: String = "2026-12-01", wearing: Adornments.Wearing? = nil) -> Sighting {
        Sighting(day: day, quality: quality...quality, stats: ["attack": attack, "magic": 10], level: 10, name: "Ash Wand \(attack)", wearing: wearing)
    }

    func testACopyReadAgainIsNotCountedAndWhatWasOnItOutlastsAScanThatMissedIt() {
        var lists = [list()]
        let wearing = Adornments.Wearing(worn: [.init(name: "Ember Ruby", count: 2)])
        lists.keep(copy(100, 180, wearing: wearing), of: "ash-wand")
        lists.keep(copy(100, 180, day: "2026-12-03"), of: "ash-wand")
        let kept = lists[0].scans?["ash-wand"]
        XCTAssertEqual(kept?.seen, 1)
        XCTAssertEqual([kept?.first, kept?.day], ["2026-12-01", "2026-12-03"])
        XCTAssertEqual(kept?.held.map(\.wearing), [wearing])
        // Another statistic, and other adornments, are each another copy.
        lists.keep(copy(101, 181), of: "ash-wand")
        lists.keep(copy(100, 180, wearing: .init(worn: [.init(name: "Tide Pearl", count: 1)])), of: "ash-wand")
        XCTAssertEqual(lists[0].scans?["ash-wand"]?.seen, 3)
    }

    func testFiveCopiesAreKeptByTheListsRule() {
        let qualities = [150, 190, 120, 180, 130, 170, 160]
        for (rule, expected) in [(CopiesKept.best, [190, 180, 170, 160, 150]), (.worst, [120, 130, 150, 160, 170]), (.recent, [160, 170, 130, 180, 120])] {
            var lists = [list()]
            lists[0].keeps = rule
            for quality in qualities { lists.keep(copy(quality, quality), of: "ash-wand") }
            let sighting = lists[0].scans!["ash-wand"]!
            XCTAssertEqual(rule.ranked(sighting.held).map { $0.quality!.lowerBound }, expected, "\(rule)")
            XCTAssertEqual(sighting.seen, 7)
            // The copy just read is not counted again, kept or not.
            lists.keep(copy(160, 160), of: "ash-wand")
            XCTAssertEqual(lists[0].scans?["ash-wand"]?.seen, 7)
        }
    }

    func testTheRuleFollowsTheBuildUnlessChosenAndACopyCanBeRemoved() throws {
        var low = list()
        XCTAssertEqual(low.copiesKept, .best)
        low.statPriority = ["defense:low"]
        XCTAssertEqual(low.copiesKept, .worst)
        low.keeps = .recent
        XCTAssertEqual(low.copiesKept, .recent)
        XCTAssertNil(low.shared.keeps)
        var lists = [low]
        lists.keep(copy(100, 180), of: "ash-wand")
        lists.keep(copy(101, 181), of: "ash-wand")
        XCTAssertEqual(try JSONDecoder().decode([Wishlist].self, from: JSONEncoder().encode(lists)), lists)
        lists[0].remove(lists[0].scans!["ash-wand"]!.held[0], of: "ash-wand")
        XCTAssertEqual(lists[0].scans?["ash-wand"]?.held.map(\.name), ["Ash Wand 101"])
        XCTAssertEqual(lists[0].scans?["ash-wand"]?.seen, 2)
        // The same file taken in again adds nothing to the count.
        var other = lists
        XCTAssertEqual(other.add(lists), 0)
        XCTAssertEqual(other[0].scans?["ash-wand"]?.seen, 2)
    }

    func testAScanKeptBeforeThereWereSeveralCopiesIsOne() throws {
        let old = #"{"day": "2026-12-01", "name": "188% Ash Wand"}"#
        XCTAssertEqual(try JSONDecoder().decode(Sighting.self, from: Data(old.utf8)).held.map(\.name), ["188% Ash Wand"])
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
