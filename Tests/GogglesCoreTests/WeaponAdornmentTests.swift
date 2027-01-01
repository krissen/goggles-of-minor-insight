import XCTest
@testable import GogglesCore

/// Two weapons read on the phone on 2027-01-01, whose adornments the catalogue places with the weapons. The fixtures
/// hold the frames of each as the diagnostics log wrote them, one a line, "~" outside the band that rows are read from.
/// The app's own notices are taken out, as the app takes them out; the first frames lie under one, which it tells the tracker.
final class WeaponAdornmentTests: XCTestCase {
    private func read(_ file: String) throws -> Scan {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let url = try XCTUnwrap(Bundle.module.url(forResource: file, withExtension: "txt"))
        var tracker = Tracker(), last: Scan?
        for frame in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
            let parts = frame.components(separatedBy: " | ")
            let reading = tracker.read(lines: parts.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 },
                                       whole: parts.filter { !$0.hasPrefix("~") }, underNotice: true)
            last = reading.scan ?? last
        }
        return try XCTUnwrap(last)
    }

    private func worn(_ wearing: Adornments.Wearing) -> [String] {
        wearing.worn.map { "\($0.count) \($0.quality.map { $0 + " " } ?? "")\($0.name)" }
    }

    func testFifteenAdornmentsOnFeathers() throws {
        let scan = try read("adornments-ymir")
        let wearing = try XCTUnwrap(scan.wearing)
        XCTAssertEqual(worn(wearing), ["1 ornate Bestial Eye", "3 Eye of the Morrigan", "1 legendary Eye of the Morrigan",
                                       "1 superior Eye of the Morrigan", "3 Gorgon's Eye", "3 legendary Soul of Achlys", "3 superior Soul of Achlys"])
        XCTAssertEqual(wearing.unread, 0)
        XCTAssertEqual(wearing.qualityLines, ["Eye of the Morrigan: 3 × 92–100%, Superior 113–116%, Legendary 151–158%.",
                                              "Gorgon's Eye: 3 × 100–103%.",
                                              "Soul of Achlys: 3 × Superior 113–125%, Legendary 138–150%, 151–162%, 163–175%.",
                                              "Bestial Eye: Ornate."])
        XCTAssertEqual(scan.result.quality, 176)
    }

    func testFourteenAdornmentsOnAStaff() throws {
        let scan = try read("adornments-qatvanga")
        let wearing = try XCTUnwrap(scan.wearing)
        XCTAssertEqual(wearing.worn.reduce(0) { $0 + $1.count }, 14)
        XCTAssertEqual(wearing.unread, 0)
        XCTAssertEqual(wearing.qualityLines.count, 7)
        XCTAssertEqual(scan.result.quality, 190)
    }

    func testABulletReadAsLettersIsNoPartOfTheName() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        for bullet in ["i", "if"] {
            var adornments = Adornments()
            adornments.add(lines: ["\(bullet) Famed Mammon's Teardrop", "A relic of Mammon capable of granting a piece of",
                                   "Att: 11 Mag: 11 Def: 8 Res: 8 Dex: 12 Ward: 2% Crit: 1%", "DETAILS", "Slots 1/14"])
            XCTAssertEqual(adornments.wearing(sum: nil).map(worn), ["1 famed Mammon's Teardrop"], bullet)
        }
    }

    func testTheItemsOwnNameAndAListOfNamesAreNoAdornments() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        var adornments = Adornments()
        adornments.add(lines: ["176% Ymir Brilliant Feathers", "Demonforged Chimeric Ymir Brilliant Feathers",
                               "Soul of Achlys", "Level 10", "Bestial Eye", "Level 6", "Gorgon's Eye", "Slots 3/15"])
        XCTAssertEqual(adornments.wearing(sum: nil)?.worn, [])
        // Beside rows, the item's title over a row is not taken for the name of one.
        adornments = Adornments()
        adornments.add(lines: ["ADORNMENTS", "Soul of Achlys", "Att: 14 Crit: 2%", "176% Ymir Brilliant Feathers", "DETAILS", "Slots 1/15"])
        XCTAssertEqual(adornments.wearing(sum: nil).map(worn), ["1 Soul of Achlys"])
    }
}
