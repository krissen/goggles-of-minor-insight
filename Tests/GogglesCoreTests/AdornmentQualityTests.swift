import XCTest
@testable import GogglesCore

final class AdornmentQualityTests: XCTestCase {
    private typealias Piece = Adornments.Piece

    private func piece(_ name: String, _ quality: String, _ row: [String: Int], count: Int = 1) -> Piece {
        Piece(name: name, quality: quality, percent: Adornments.percent(name, row: row), count: count)
    }

    private func both(_ all: Int, ward: Int? = nil, attack: Int? = nil, defense: Int) -> [String: Int] {
        var row = ["hp": all, "mana": all, "defense": defense, "resistance": defense]
        row["ward"] = ward
        if let attack { (row["attack"], row["magic"]) = (attack, attack) }
        return row
    }

    func testSixAdornmentsOfABulwark() {
        let wearing = Adornments.Wearing(worn: [], pieces: [
            piece("Jewel of the End", "legendary", both(26, ward: 2, defense: 13)),
            piece("Manticore Eye", "legendary", both(6, ward: 2, attack: 5, defense: 5)),
            piece("Manticore Eye", "legendary", both(7, ward: 2, attack: 5, defense: 5), count: 2),
            piece("Soul of Rhada", "legendary", ["defense": 26, "resistance": 26, "ward": 2]),
            piece("Soul of Rhada", "legendary", ["defense": 25, "resistance": 25, "ward": 2])])
        XCTAssertEqual(wearing.qualityLines, ["Manticore Eye: Legendary 134–150%, 2 × 151–166%.",
                                              "Soul of Rhada: Legendary 151–156%, 157–162%.", "Jewel of the End: Legendary 157–162%."])
        XCTAssertEqual(wearing.told(after: .init(title: "t", detail: "")).detail, wearing.qualityLines.joined(separator: " "))
    }

    func testFivePiecesOnALuteAsTheScreenShowsThem() {
        func row(_ name: String, _ stats: String) -> [String] { ["\(name) of \(name.hasSuffix("Feet") ? "Prometheus" : "Selene")", "A piece of a Titan themself.", stats] }
        var adornments = Adornments()
        adornments.add(lines: ["ADORNMENTS"] + row("Ornate Steady Hands", "Att: 169 Mag: 169") + row("Legendary Steady Hands", "Att: 142 Mag: 142")
            + row("Legendary Steady Hands", "Att: 128 Mag: 128") + row("Ornate Arms", "Att: 46 Mag: 46 Crit: 1%")
            + row("Ornate Sturdy Feet", "Ward: 4%") + ["DETAILS", "Slots 5/5"])
        XCTAssertEqual(adornments.wearing(sum: nil)?.qualityLines, ["Steady Hands of Selene: Legendary 142%, 157%, Ornate 187%.",
                                                                    "Sturdy Feet of Prometheus: Ornate 151–200%.", "Arms of Selene: Ornate 181–184%."])
    }

    func testTheNoticeKeepsWholeLinesAndCountsTheRest() {
        let wearing = Adornments.Wearing(worn: [], pieces: [
            Piece(name: "Tide Gem", quality: "ornate", percent: 187...187),
            Piece(name: "Tide Gem", quality: "legendary", percent: 142...142),
            Piece(name: "Moss Gem", quality: "famed", percent: 120...130, count: 2),
            Piece(name: "Sand Gem")])
        XCTAssertEqual(wearing.qualityLines, ["Moss Gem: 2 × Famed 120–130%.", "Tide Gem: Legendary 142%, Ornate 187%."])
        XCTAssertEqual(wearing.told(after: .init(title: "t", detail: "d"), limit: 1).detail,
                       "d Moss Gem: 2 × Famed 120–130%. 2 more adornments in the app.")
    }

    func testAPieceUnderTheWantedQualityIsSaidSo() {
        var list = Wishlist(format: 1, name: "L", entries: [])
        list.entries = [.init(slot: "weapon", item: "ash-wand", name: "Ash Wand", adornments: [.init(name: "Tide Gem", count: 2, quality: "ornate")])]
        let wearing = Adornments.Wearing(worn: [.init(name: "Tide Gem", quality: "legendary", count: 1)],
                                         pieces: [Piece(name: "Tide Gem", quality: "legendary", percent: 142...142)])
        XCTAssertEqual([list].adornmentLines(item: "ash-wand", wearing: wearing),
                       ["0 of 2 Ornate Tide Gem, 2 missing. On it below that: Legendary 142%."])
    }
}
