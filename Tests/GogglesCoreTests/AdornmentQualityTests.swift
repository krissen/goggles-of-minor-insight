import XCTest
@testable import GogglesCore

extension XCTestCase {
    /// Adornments are named and rated by the catalogue's own of that name, which a checkout may lack: there is no
    /// catalogue until tools/import_yaco.py has run, and one from before it kept each item's place has no adornments.
    func needCatalog(_ names: String...) throws {
        for name in names {
            let held = Catalog.bundled.matches(name: name).contains { item in
                item.place.map { $0.contains("adornment") || $0.contains("augment") } ?? false
            }
            try XCTSkipIf(!held, "no catalog with \(name): run tools/import_yaco.py")
        }
    }
}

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

    func testSixAdornmentsOfABulwark() throws {
        try needCatalog("Jewel of the End", "Manticore Eye", "Soul of Rhada")
        let wearing = Adornments.Wearing(worn: [], pieces: [
            piece("Jewel of the End", "legendary", both(26, ward: 2, defense: 13)),
            piece("Manticore Eye", "legendary", both(6, ward: 2, attack: 5, defense: 5)),
            piece("Manticore Eye", "legendary", both(7, ward: 2, attack: 5, defense: 5), count: 2),
            piece("Soul of Rhada", "legendary", ["defense": 26, "resistance": 26, "ward": 2]),
            piece("Soul of Rhada", "legendary", ["defense": 25, "resistance": 25, "ward": 2])])
        XCTAssertEqual(wearing.qualityLines, ["Manticore Eye: Legendary 134–150%, 2 × 151–166%.",
                                              "Soul of Rhada: Legendary 151–156%, 157–162%.", "Jewel of the End: Legendary 157–162%."])
    }

    func testFivePiecesOnALuteAsTheScreenShowsThem() throws {
        try needCatalog("Steady Hands of Selene", "Sturdy Feet of Prometheus", "Arms of Selene")
        func row(_ name: String, _ stats: String) -> [String] { ["\(name) of \(name.hasSuffix("Feet") ? "Prometheus" : "Selene")", "A piece of a Titan themself.", stats] }
        var adornments = Adornments()
        adornments.add(lines: ["ADORNMENTS"] + row("Ornate Steady Hands", "Att: 169 Mag: 169") + row("Legendary Steady Hands", "Att: 142 Mag: 142")
            + row("Legendary Steady Hands", "Att: 128 Mag: 128") + row("Ornate Arms", "Att: 46 Mag: 46 Crit: 1%")
            + row("Ornate Sturdy Feet", "Ward: 4%") + ["DETAILS", "Slots 5/5"])
        XCTAssertEqual(adornments.wearing(sum: nil)?.qualityLines, ["Steady Hands of Selene: Legendary 142%, 157%, Ornate 187%.",
                                                                    "Sturdy Feet of Prometheus: Ornate 151–200%.", "Arms of Selene: Ornate 181–184%."])
    }

    /// The case from the phone: a lute on three lists with five adornments, and a bulwark on one with six.
    func testTheNoticeFitsABanner() {
        let lute = Adornments.Wearing(worn: [.init(name: "Steady Hands of Selene", quality: "ornate", count: 1),
                                             .init(name: "Steady Hands of Selene", quality: "legendary", count: 2)], pieces: [
            Piece(name: "Steady Hands of Selene", quality: "legendary", percent: 142...142),
            Piece(name: "Steady Hands of Selene", quality: "legendary", percent: 157...157),
            Piece(name: "Steady Hands of Selene", quality: "ornate", percent: 187...187),
            Piece(name: "Sturdy Feet of Prometheus", quality: "ornate", percent: 151...200),
            Piece(name: "Arms of Selene", quality: "ornate", percent: 181...184)])
        func list(_ name: String, _ adornments: [Wishlist.Adornment]? = nil, priority: [String]? = nil) -> Wishlist {
            var list = Wishlist(format: 1, name: name, entries: [])
            list.entries = [.init(slot: "weapon", item: "lute", name: "Lute", adornments: adornments)]
            list.statPriority = priority
            return list
        }
        let wanted: [Wishlist.Adornment] = [.init(name: "Steady Hands of Selene", count: 2), .init(name: "Crimson Pinion", count: 8)]
        let notice = Announcer.Notice(title: "Celestial Lute", detail: "")
        let three = [list("Verse 4", wanted), list("Prov låg def", priority: ["defense:low"]), list("Prov adornments")]
        func told(_ lists: [Wishlist], _ wearing: Adornments.Wearing = lute) -> [Wishlist].Told {
            lists.marked(notice, item: "lute", mark: "", wearing: wearing, qualities: true)
        }
        XCTAssertEqual(told([]).notice.detail, "Steady Hands of Selene: Legendary 142%, 157%, Ornate 187%. Sturdy Feet of Prometheus: Ornate 151–200%. Arms of Selene: Ornate 181–184%.")
        XCTAssertEqual(told([list("Verse 4", wanted)]).notice.detail,
                       "Wishlist: Verse 4. 0 of 8 Crimson Pinion, 8 missing. Steady Hands of Selene: Legendary 142%, 157%, Ornate 187%. Sturdy Feet of Prometheus: Ornate 151–200%. Arms of Selene: Ornate 181–184%. 2 of 2 Steady Hands of Selene.")
        XCTAssertEqual(told(three), [Wishlist].Told(notice: .init(title: "Celestial Lute", detail:
            "Wishlists: Verse 4 and 2 more lists. Prov låg def: low defense. 0 of 8 Crimson Pinion, 8 missing. Steady Hands of Selene: Legendary 142%, 157%, Ornate 187%. Sturdy Feet of Prometheus: Ornate 151–200%. 2 more in the app."),
                                          listsLeft: 2, linesLeft: 2))
        let eyes = Adornments.Wearing(worn: [.init(name: "Manticore Eye", quality: "legendary", count: 3)], pieces: [
            Piece(name: "Manticore Eye", quality: "legendary", percent: 134...150),
            Piece(name: "Manticore Eye", quality: "legendary", percent: 151...166, count: 2),
            Piece(name: "Soul of Rhada", quality: "legendary", percent: 151...156),
            Piece(name: "Soul of Rhada", quality: "legendary", percent: 157...162),
            Piece(name: "Jewel of the End", quality: "legendary", percent: 157...162)])
        XCTAssertEqual(told([list("Bulwark", [.init(name: "Manticore Eye", count: 6, quality: "ornate")])], eyes).notice.detail,
                       "Wishlist: Bulwark. 0 of 6 Ornate Manticore Eye, 6 missing. On the item in lower quality: Legendary 134–150%, 2 × Legendary 151–166%. Soul of Rhada: Legendary 151–156%, 157–162%. Jewel of the End: Legendary 157–162%.")
        XCTAssertEqual(three.itemLines(item: "lute", wearing: lute).map(\.kind), [.lists, .onIt])
    }

    func testAPieceUnderTheWantedQualityIsSaidSo() {
        var list = Wishlist(format: 1, name: "L", entries: [])
        list.entries = [.init(slot: "weapon", item: "ash-wand", name: "Ash Wand", adornments: [.init(name: "Tide Gem", count: 2, quality: "ornate")])]
        let wearing = Adornments.Wearing(worn: [.init(name: "Tide Gem", quality: "legendary", count: 1)],
                                         pieces: [Piece(name: "Tide Gem", quality: "legendary", percent: 142...142)])
        XCTAssertEqual([list].adornmentLines(item: "ash-wand", wearing: wearing),
                       ["0 of 2 Ornate Tide Gem, 2 missing. On the item in lower quality: Legendary 142%."])
    }
}
