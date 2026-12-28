import XCTest
@testable import GogglesCore

/// Adornments that take from a stat, and stats that end below zero.
final class AdornedNegativeTests: XCTestCase {
    /// The Realm Katar of 2026-12-28, level 12 with six adornments: ticks 44, 55, 56, 61, 64 and 65. The magic was
    /// read as "- 62" at the top, and one adornment's as "- 45" in one of the frames.
    private let frames = [
        "~21:47 | ~00 | ~66 | Demonforged Realm Katar | Inventory | Demonforged Realm Katar | Level 12 | Locked | * 10 | STATS | HP: 0 (-210) | Mag: - 62 (-171) | Dex: 116 (+32) | Mana: o (-210) Att: -74 (-183) | Def: -125 (-255) Res: -125 (-255) | Ward: 5% (-81) Foresight: o (-61) | Crit: 17% (+15) | ABILITY | Counterattack | ~ADORNMENTS | ~Pinion | ~Att: -40 Mag: -40 Der: -40 Res: -40 Dex: 12",
        "~•0 | ~21:47 | ~66 | ?% Realm Katar | nu | No single quality fits (-210--208%). If it is | adorned, scroll slowly down to Slots under... | Mag: -62 (-171) | Def: -125 (-255) Res: -125 (-255) | Dex: 116 (+32) | Ward: 5% (- 81) | Foresight: 0 (-61) | Crit: 17% (+15) | ABILITY | Counterattack | ADORNMENTS | Ashen Pinion | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | Lyncus' Bristle | Att: -12 Ward: 1% Crit: 2% | Superior Ashen Pinion | ~Att: -45 Mag: -45 Def: -45 Res: -45 Dex: 12 Ward: 2% | ~Crit: 4% | ~nion",
        "~•0 | ~21:47 | ~66 | ?% Realm Katar | nu | No single quality fits (-210--208%). If it is | adorned, scroll slowly down to Slots under... | ADORNMENTS | Ashen Pinion | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | * Lyncus' Bristle | Att: -12 Ward: 1% Crit: 2% | Superior Ashen Pinion | Att: -45 Mag: -45 Def: -45 Res: -45 Dex: 12 Ward: 2% | Crit: 4% | Ashen Pinion | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | ~Turul Feather | ~Dex: 2 | ~grant a piece of armour | ~adorned upon it. | ~Tt: 1%",
        "~21:47 | ~•0 | ~66 | Counterattack | ADORNMENTS | Ashen Pinion | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | * Lyncus' Bristle | Att: -12 Ward: 1% Crit: 2% | Superior Ashen Pinion | Att: -45 Mag: -45 Def: -45 Res: -45 Dex: 12 Ward: 2% | Crit: 4% | Ashen Pinion | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | Turul Feather | ~Dex: | ~1% | ~Turul Feather",
        "~•0 | ~21:47 | ~66 | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | Lyncus' Bristle | Att: -12 Ward: 1% Crit: 2% | Superior Ashen Pinion | Att: -45 Mag: - 45 Def: -45 Res: -45 Dex: 12 Ward: 2% | Crit: 4% | Ashen Pinion | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | Turul Feather | Dex: 22 Crit: 1% | Turul Feather | Dex: 22 Crit: 1% | ~DETAILS | ~Equip p | ~- hand | ~Acquired 2024-01-13",
        "~•0 | ~21:47 | ~66 | Superior Ashen Pinion | Att: -45 Mag: -45 Def: -45 Res: -45 Dex: 12 Ward: 2% | Crit: 4% | Ashen Pinion | Att: -40 Mag: -40 Def: -40 Res: -40 Dex: 12 | Ward: 1% Crit: 4% | Turul Feather | Dex: 22 Crit: 1% | Turul Feather | Dex: 22 Crit: 1% | DETAILS | Equip place Off-hand | Acquired 2024-01-13 | Slots 6/6 | Max: 6 | Immunities Cursed, Toxic | Useable by All classes | ~Materials | ~Cursed Ortanite | ~Realm Ore | ~APPRAISER'S LOUPE | ~DEMONWORKING TOOLS",
    ]

    private func read(_ frames: [String]) -> (Scan?, [Announcer.Notice]) {
        var tracker = Tracker(), announcer = Announcer()
        var last: Scan?, told: [Announcer.Notice] = []
        for frame in frames {
            let all = frame.components(separatedBy: " | ")
            let reading = tracker.read(lines: all.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }, whole: all.filter { !$0.hasPrefix("~") })
            last = reading.scan ?? last
            if let notice = announcer.take(reading, items: tracker.items, template: NameTemplate.standard) { told.append(notice) }
        }
        return (last, told)
    }

    func testTheRealmKatarIsAssessedOnceItsAdornmentsAreRead() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let (scan, told) = read(frames)
        XCTAssertEqual(scan?.screen.stats["magic"], -62)
        XCTAssertEqual(scan?.result.exact, true, "\(String(describing: scan?.result))")
        XCTAssertEqual(scan?.result.range, 171...173)
        for notice in told { XCTAssertFalse(notice.detail.contains("-2"), notice.detail) }
    }

    /// Every stat the catalog has below zero: an adornment that takes, leaves and gives, on an item whose own stat
    /// leaves the sum below, at and above zero. A sum of zero is read as shown, and as left off the page.
    func testEveryAdornmentSignOnEverySum() {
        let labels = ["attack": "Att", "magic": "Mag", "defense": "Def", "resistance": "Res", "ward": "Ward", "mana": "Mana", "hp": "HP"]
        for (key, label) in labels {
            for adornment in [-40, 0, 40] {
                for total in [-30, 0, 30] {
                    let own = total - adornment
                    let other = key == "attack" ? ("magic", "Mag") : ("attack", "Att")
                    let item = CatalogItem(id: "x", name: "Thing", stats: [other.0: 100, key: own].filter { $0.value != 0 }, boss: -1)
                    let catalog = Catalog(items: [item])
                    // Every adornment also gives Dex, so that a row that takes nothing is a row all the same.
                    let row = (adornment == 0 ? "" : "\(label): \(adornment) ") + "Dex: 5"
                    let shown = own == 0 ? 0 : Assessment.value(of: key, base: own, level: 1, quality: 100, bossScaling: false)
                    let sum = shown + adornment
                    for (spaced, omitted) in [(false, false), (true, false), (false, true)] where !omitted || sum == 0 {
                        let value = spaced && sum < 0 ? "- \(-sum)" : "\(sum)"
                        let stats = "\(other.1): 100 Dex: 5" + (omitted ? "" : " \(label): \(value)")
                        let page = "Thing | Inventory | Thing | STATS | \(stats) | ADORNMENTS | Gem | \(row) | DETAILS | Slots 1/1"
                            .components(separatedBy: " | ")
                        var tracker = Tracker()
                        let scan = tracker.read(lines: page, whole: page, catalog: catalog).scan
                        XCTAssertEqual(scan?.result.exact, true, "\(key) adornment \(adornment) sum \(sum) spaced \(spaced) omitted \(omitted)")
                    }
                }
            }
        }
    }

    /// No item has a quality below zero: such a number is not told, whatever gave it.
    func testAQualityBelowZeroIsNotTold() {
        let catalog = Catalog(items: [CatalogItem(id: "x", name: "Thing", stats: ["attack": 100], boss: -1)])
        for slots in ["", " | ADORNMENTS | Gem | Dex: 5 | DETAILS | Slots 1/1"] {
            let page = "Thing | Inventory | Thing | STATS | Att: -74\(slots)".components(separatedBy: " | ")
            var tracker = Tracker(), announcer = Announcer()
            let notice = announcer.take(tracker.read(lines: page, whole: page, catalog: catalog), items: tracker.items, template: NameTemplate.standard)
            XCTAssertEqual(notice?.title, "?% Thing")
            XCTAssertNotNil(notice)
            let detail = notice?.detail ?? ""
            XCTAssertTrue(detail.contains("The stats give no quality an item can have.") && !detail.contains("74"), detail)
            // The longest of these sentences fits the banner, also behind a list's name of any length.
            let list = Wishlist(format: 1, name: String(repeating: "Kingdom war set ", count: 12), entries: [.init(slot: "weapon", item: "x", name: "Thing", rank: 1)])
            let told = [list].marked(notice!, item: "x", mark: "*").notice.detail
            XCTAssertTrue(told.contains(detail) && told.count <= 220, "\(told.count): \(told)")
        }
    }
}
