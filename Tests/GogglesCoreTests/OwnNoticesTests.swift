import XCTest
@testable import GogglesCore

/// The places are those of the phone's pictures of 2026-12-30: the title 0.095 down, the lines of text 0.026 apart.
final class OwnNoticesTests: XCTestCase {
    private let sent: OwnNotices = {
        var sent = OwnNotices()
        sent.add(title: "190% Asgard Helmet", body: "Ornate Shocking Asgard Helmet, level 1.")
        sent.add(title: "Picture taken", body: "Scroll on.")
        sent.add(title: "Scanning the kingdom war", body: "Scroll on to the end of both Attack and Defense.")
        sent.add(title: "Kingdom war read", body: "The war is already read. 26 pairs seen,\nnothing new.")
        return sent
    }()

    private func reach(_ lines: [String], from top: Double = 0.095) -> Double? {
        sent.reach([(0.038, "08:33 1")] + lines.enumerated().map { (top + 0.026 * Double($0.offset), $0.element) } + [(0.30, "STATS")])
    }

    func testANoticeReachesUnderItsLastLine() throws {
        XCTAssertEqual(try XCTUnwrap(reach(["Picture taken", "Scroll on.", "Birch"])), 0.151, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(reach(["Scanning the kingdom war", "Scroll on to the end of both Attack", "and Defense.", "KINGDOM WAR"])), 0.177, accuracy: 0.0001)
        // While it slides in, and as the phone reads it: run together with what shines through, a letter wrong, the time beside it.
        XCTAssertNotNil(reach(["Picture taken", "Scroll on."], from: 0.077))
        XCTAssertNotNil(reach(["Picture taken", "Scroll on.ter Dorado"]))
        XCTAssertNotNil(reach(["Scanning the kingdom war nu", "Scroll on to the end of both Attaek"]))
        XCTAssertNotNil(reach(["Ornate AriScanning the kingdom war", "0Scroll on to the end of both Attack"]))
        XCTAssertNotNil(reach(["Scanning the king…", "Scroll on to the end of both Attack"]))
    }

    func testTheWordsOfANoticeElsewhereAreNone() {
        // A renamed item has the title of its notice for a name.
        XCTAssertNil(reach(["190% Asgard Helmet", "Inventory"]))
        XCTAssertNil(reach(["190% Asgard Helmet", "Level 1"]))
        // The same words further down, on a page that lists them.
        XCTAssertNil(sent.reach([(0.40, "Picture taken"), (0.426, "Scroll on.")]))
        XCTAssertNil(reach(["Another app", "Scroll on."]))
        XCTAssertNil(OwnNotices().reach([(0.095, "Picture taken"), (0.121, "Scroll on.")]))
    }

    func testTheLastOnesAreKeptAndOutliveTheRun() throws {
        var many = sent
        for number in 0..<39 { many.add(title: "\(number)% Helmet", body: "Broken Helmet, level \(number).") }
        let read = try JSONDecoder().decode(OwnNotices.self, from: JSONEncoder().encode(many))
        XCTAssertEqual(read, many)
        XCTAssertNil(read.reach([(0.095, "Picture taken"), (0.121, "Scroll on.")]))
        XCTAssertNotNil(read.reach([(0.095, "Kingdom war read"), (0.121, "The war is already read. 26 pairs seen,")]))
    }

    func testAnItemUnderANoticeIsReadByTheNameUnderThePicture() {
        let stats = ["Ornate Asgard Helmet", "STATS", "HP: 59 (+59)"]
        XCTAssertNil(ItemScreen(lines: stats))
        XCTAssertEqual(ItemScreen(lines: stats, underNotice: true)?.displayName, "Ornate Asgard Helmet")
        XCTAssertEqual(ItemScreen(lines: ["Inventory"] + stats, underNotice: true)?.displayName, "Ornate Asgard Helmet")
        // The second line of a long name is not the name, and nor is one half hidden.
        XCTAssertEqual(ItemScreen(lines: ["Asgard Helmet", "Inventory"] + stats, underNotice: true)?.displayName, "Ornate Asgard Helmet")
        XCTAssertNil(ItemScreen(lines: ["mate Asgard Helmet", "STATS", "HP: 59 (+59)"], underNotice: true))
        // In the app switcher the page is cut off at the side, and nothing repeats what is left of the name.
        for heading in ["Inventory", "Inventor"] {
            XCTAssertNil(ItemScreen(lines: ["Ornate Fey Su", heading, "STATS", "HP: 0 (-50)"], underNotice: true))
        }
        XCTAssertFalse(ItemScreen.isHeadless(stats, underNotice: true))
    }
}
