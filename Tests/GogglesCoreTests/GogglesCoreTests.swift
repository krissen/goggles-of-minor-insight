import XCTest
@testable import GogglesCore

/// OCR output recorded on device during the feasibility spike, 2026-12-26, split on " | ".
private func lines(_ recorded: String) -> [String] { recorded.components(separatedBy: " | ") }

final class ItemScreenTests: XCTestCase {
    func testAnguishedItemUsesTheStatBlockNotTheAnguishedBlock() throws {
        let screen = try XCTUnwrap(ItemScreen(lines: lines(
            "19:23 | •0 | ·1 | 804 | Ornate Dokkalfar Sword | Inventory | 00 | Ornate Dokkalfar Sword | Anguished 4 | An ebony blade of a Dokkalfar warrior. | STATS | Att: 329 (+316) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | Dex: 0 (-13) Ward: 0% (-20) Crit: 0% (-1) | DARK | ANGUISHED STATS- | Att: 350 | + Crit Chance: +10% | DETAILS | Equip place Weapon")))
        XCTAssertEqual(screen.displayName, "Ornate Dokkalfar Sword")
        XCTAssertEqual(screen.qualityWord, "ornate")
        XCTAssertEqual(screen.name, "Dokkalfar Sword")
        XCTAssertEqual(screen.level, 1)
        XCTAssertEqual(screen.stats, [
            "attack": 329, "magic": 0, "defense": 0, "resistance": 0, "dexterity": 0, "ward": 0, "crit": 0,
        ])
    }

    func testMisreadZeroAndStatsSplitOverLines() throws {
        let screen = try XCTUnwrap(ItemScreen(lines: lines(
            "19:23 | Ornate Arisen Deathbringer | Inventory | 000000 | Ornate Arisen Deathbringer | Anguished 4 | STATS | Att: 391 (+378) | Mag: 120 (-559) | Def: o (-9) Res: 0 (-9) | Dex: 15 (+2) Ward: 0% (-20) Crit: 0% (-1) | EXP Bonus: +29% | DARK | ANGUISHED STATS | Att: 417 Mag: 128 | Dex: 15 | DETAILS")))
        XCTAssertEqual(screen.name, "Arisen Deathbringer")
        XCTAssertEqual(screen.stats["attack"], 391)
        XCTAssertEqual(screen.stats["magic"], 120)
        XCTAssertEqual(screen.stats["defense"], 0)
        XCTAssertEqual(screen.stats["dexterity"], 15)
    }

    func testThousandsSpacesLevelAndRenamedItem() throws {
        // Transcribed from a screenshot: a renamed, upgraded item. The header keeps the original name.
        let screen = try XCTUnwrap(ItemScreen(lines: [
            "18:35", "Godforged Wild Swansong", "Inventory", "Godforged Wild Swansong", "193% Swansong", "Level 13",
            "Anguished 3", "Locked", "10", "Golden harp of Medea.", "STATS",
            "Att: 1 654 (+1 641) Mag: 1 654 (+975) Def: 135 (+126)", "Res: 135 (+126) Dex: 96 (+83) Ward: 202% (+182)",
            "Crit: 24% (+23) Two handed", "DRAGON", "ABILITY", "Swansong", "ANGUISHED STATS", "Att: 1 720 Mag: 1 720",
        ]))
        XCTAssertEqual(screen.name, "Wild Swansong")
        XCTAssertEqual(screen.qualityWord, "godforged")
        XCTAssertEqual(screen.level, 13)
        XCTAssertEqual(screen.stats["attack"], 1654)
        XCTAssertEqual(screen.stats["ward"], 202)
        XCTAssertEqual(screen.stats["crit"], 24)
    }

    func testRegularItemHasNoQualityWord() throws {
        let screen = try XCTUnwrap(ItemScreen(lines: ["Boulderbold", "Inventory", "Boulderbold", "STATS", "Att: 100 (+87)", "DETAILS"]))
        XCTAssertNil(screen.qualityWord)
        XCTAssertEqual(screen.name, "Boulderbold")
    }

    func testDimmedScreenBehindRenameDialogIsRejected() {
        XCTAssertNil(ItemScreen(lines: lines(
            "19:23 | •0 | ·1 | 804 | AlL: 241(7234) | 1ag.0(019) | ет: 0 (-9) kes: 0 (-9) | Dex: 30 (+17) Ward: 0% (-20) | Crit: 0% (-1) | ARCANE | DETAILS | Equip place Weapon | RENAME ITEM | Please enter a new name for this item: | Superior Annwn Rapier | CANCEL | SAVE")))
    }

    func testHeaderCoveredByNotificationIsRejected() {
        XCTAssertNil(ItemScreen(lines: lines(
            "19:23 | •0 | · 1 | 804 | Famed Boulderbold | Seen in frame 1059 | nu | Famed Boulderbold | STATS | Att: 115 (+102) Mag: 0 (-679) | DETAILS")))
    }

    func testOtherScreensAreRejected() {
        XCTAssertNil(ItemScreen(lines: ["Status", "Inventory", "Runeshop", "Search...", "193% Swansong", "Level 13"]))
        XCTAssertNil(ItemScreen(lines: []))
    }
}

final class AssessmentTests: XCTestCase {
    func testStatFollowsTheFormula() {
        XCTAssertEqual(Assessment.stat(base: 100, level: 1, quality: 196, bossScaling: false), 196)
        XCTAssertEqual(Assessment.stat(base: 100, level: 10, quality: 150, bossScaling: false), 300)   // (100 + 10·10) · 1.5
        XCTAssertEqual(Assessment.stat(base: 100, level: 13, quality: 190, bossScaling: false), 444)   // 230 · 193 / 100, up
        XCTAssertEqual(Assessment.stat(base: 100, level: 5, quality: 100, bossScaling: true), 165)     // increment ceil(100/8) = 13
        XCTAssertEqual(Assessment.stat(base: -150, level: 10, quality: 100, bossScaling: false), -130) // increment ceil(-150/-75) = 2
        XCTAssertEqual(Assessment.stat(base: 131, level: 1, quality: 200, bossScaling: false), 262)
    }

    func testQualityIsRecoveredForEveryCombination() {
        for base in [7, 43, 131, 250, 1200, -20, -150] {
            for level in [1, 2, 7, 10, 11, 13] {
                for bossScaling in [false, true] {
                    for quality in stride(from: 70, through: 200, by: 1) {
                        let observed = Assessment.stat(base: base, level: level, quality: quality, bossScaling: bossScaling)
                        guard observed != 0 else { continue }
                        let result = Assessment.quality(observed: observed, base: base, level: level, bossScaling: bossScaling)
                        let context = "base \(base) level \(level) boss \(bossScaling) quality \(quality)"
                        XCTAssertEqual(result?.exact, true, context)
                        XCTAssertEqual(result?.range.contains(quality), true, context)
                    }
                }
            }
        }
    }

    func testLargeStatsGiveASingleQualityAndSmallOnesARange() throws {
        let large = try XCTUnwrap(Assessment.quality(observed: 2352, base: 1200, level: 1, bossScaling: false))
        XCTAssertEqual(large.range, 196...196)
        let small = try XCTUnwrap(Assessment.quality(observed: 14, base: 7, level: 1, bossScaling: false))
        XCTAssertEqual(small.range, 186...200)   // ceil(7q/100) = 14 for q in 186...200
        XCTAssertEqual(small.quality, 200)
    }

    func testAStatNoQualityExplainsIsNotExact() throws {
        // With base 1200 each quality step is 12, so 2353 lies between 196 % (2352) and 197 % (2364).
        let result = try XCTUnwrap(Assessment.quality(observed: 2353, base: 1200, level: 1, bossScaling: false))
        XCTAssertFalse(result.exact)
    }

    /// Every stat the catalog has, at four qualities and three levels, with a boss-scaled base of 48.
    func testEachStatShownAtEachQualityAndLevel() {
        // (48 + level * 6), times quality plus the forge bonus of level 13, rounded up.
        let scaled = [1: [34, 48, 72, 96], 10: [76, 108, 162, 216], 13: [92, 130, 193, 256]]
        let dexterity = [1: 48, 10: 108, 13: 126]
        for key in ["attack", "magic", "defense", "resistance", "hp", "mana", "ward", "foresight", "dexterity", "crit"] {
            for level in [1, 10, 13] {
                for (at, quality) in [70, 100, 150, 200].enumerated() {
                    XCTAssertEqual(Assessment.value(of: key, base: 48, level: level, quality: quality, bossScaling: true),
                                   key == "crit" ? 48 : key == "dexterity" ? dexterity[level]! : scaled[level]![at], "\(key), level \(level), \(quality) %")
                }
            }
        }
    }

    func testAssessmentPicksTheLargestStatAndSkipsCritAndDexterity() throws {
        let result = try XCTUnwrap(Assessment.quality(
            stats: ["attack": 262, "dexterity": 900, "crit": 3, "magic": 0],
            baseStats: ["attack": 131, "dexterity": 13, "crit": 3], level: 1, bossScaling: false))
        XCTAssertEqual(result.range, 200...200)
        XCTAssertNil(Assessment.quality(stats: ["crit": 3], baseStats: ["crit": 3], level: 1, bossScaling: false))
    }
}

final class ScanTests: XCTestCase {
    /// Screens transcribed from screenshots of the game: the first upgraded items (level 10, boss
    /// scaling) and anguished items. The STATS box of an anguished item holds its plain stats.
    func testUpgradedAndAnguishedScreensFromTheGame() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let cases: [(String, String)] = [
            ("Ornate Arisen Stone Dagger | Inventory | Ornate Arisen Stone Dagger | Level 10 | Locked | 9 | STATS | Att: 922 (+909) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | Dex: 108 (+95) Ward: 0% (-20) Crit: 1% | DETAILS", "190% Arisen Stone Dagger"),
            ("Ornate Arisen Stone Dagger | Inventory | Ornate Arisen Stone Dagger | Level 10 | Anguished 4 | 9 | STATS | Att: 830 (+817) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | Dex: 108 (+95) Ward: 0% (-20) Crit: 1% | ANGUISHED STATS | Att: 888 Dex: 108 +Dexterity: +107 | DETAILS", "171% Arisen Stone Dagger"),
            ("Ornate Arisen Stone Dagger | Inventory | Ornate Arisen Stone Dagger | 9 | STATS | Att: 422 (+409) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | Dex: 48 (+35) Ward: 0% (-20) Crit: 1% | DETAILS", "196% Arisen Stone Dagger"),
            ("Ornate Arisen Stone Dagger | Inventory | Ornate Arisen Stone Dagger | Anguished 4 | 9 | STATS | Att: 387 (+374) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | Dex: 48 (+35) Ward: 0% (-20) Crit: 1% | ANGUISHED STATS | Att: 413 Dex: 48 +Crit Chance: +8% | DETAILS", "180% Arisen Stone Dagger"),
            ("Ornate Court Staff | Inventory | Ornate Court Staff | 7 | STATS | Att: 0 (-13) Mag: 315 (-364) Def: 0 (-9) Res: 0 (-9) | Dex: 0 (-13) Ward: 0% (-20) Crit: 0% (-1) | DETAILS", "192% Court Staff"),
            ("Ornate Ancient Jinn Staff | Inventory | Ornate Ancient Jinn Staff | Anguished 4 | 9 | STATS | Att: 0 (-13) Mag: 374 (-305) Def: 0 (-9) Res: 0 (-9) | Dex: 0 (-13) Ward: 0% (-20) Crit: 0% (-1) | ANGUISHED STATS | Mag: 398 +Faction Element Damage: +7% | DETAILS", "183% Ancient Jinn Staff"),
        ]
        for (recorded, name) in cases {
            let scan = try XCTUnwrap(Scan(lines: lines(recorded)), name)
            XCTAssertEqual(scan.generatedName, name)
            XCTAssertTrue(scan.result.exact, name)
        }
    }

    /// YACO adds 3 to quality per anguish level. The ANGUISHED STATS box of the level 10 dagger shows
    /// 888, which is its 171 % plus 12 at Anguished 4, the only anguish level seen so far.
    func testAnguishedStatIsThePlainQualityPlusThreePerLevel() {
        XCTAssertEqual(Assessment.stat(base: 215, level: 10, quality: 171, bossScaling: true), 830)
        XCTAssertEqual(Assessment.stat(base: 215, level: 10, quality: 171 + 4 * 3, bossScaling: true), 888)
    }

    /// The five items seen on device, with the quality class the game showed for each.
    func testRecordedScreensAssessWithinTheQualityClassTheGameShows() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let cases: [(String, String, ClosedRange<Int>)] = [
            ("Ornate Fail-not | Inventory | Ornate Fail-not | STATS | Att: 275 (+262) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | Dex: 33 (+20) Ward: 0% (-20) Crit: 3% (+2) | Accuracy: +50% | DETAILS", "177% Fail-not", 170...200),
            ("Ornate Dokkalfar Sword | Inventory | 00 | Ornate Dokkalfar Sword | Anguished 4 | STATS | Att: 329 (+316) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | DARK | ANGUISHED STATS- | Att: 350 | DETAILS", "188% Dokkalfar Sword", 170...200),
            ("Famed Boulderbold | Inventory | Famed Boulderbold | STATS | Att: 115 (+102) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | EARTHEN | DETAILS", "127% Boulderbold", 120...139),
            ("Ornate Arisen Deathbringer | Inventory | 000000 | Ornate Arisen Deathbringer | Anguished 4 | STATS | Att: 391 (+378) | Mag: 120 (-559) | Def: o (-9) Res: 0 (-9) | Dex: 15 (+2) Ward: 0% (-20) Crit: 0% (-1) | DARK | ANGUISHED STATS | Att: 417 Mag: 128 | DETAILS", "181% Arisen Deathbringer", 170...200),
            ("Superior Annwn Rapier | Inventory | Superior Annwn Rapier | * 9 | STATS | Att: 247 (+234) Mag: 0 (-679) Def: 0 (-9) Res: 0 (-9) | Dex: 30 (+17) Ward: 0% (-20) Crit: 0% (-1) | ARCANE | DETAILS", "115% Annwn Rapier", 101...119),
        ]
        for (recorded, name, qualityClass) in cases {
            let scan = try XCTUnwrap(Scan(lines: lines(recorded)), name)
            XCTAssertEqual(scan.generatedName, name)
            XCTAssertTrue(scan.result.exact, name)
            XCTAssertTrue(qualityClass.contains(scan.result.quality), name)
        }
    }

    func testElementPrefixFallsBackToTheLongestKnownName() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        XCTAssertEqual(Catalog.bundled.matches(name: "Angelic Arisen Qatvanga").map(\.id), ["arisen-qatvanga"])
        XCTAssertEqual(Catalog.bundled.matches(name: "Wild Swansong").map(\.id), ["swansong"])
        XCTAssertEqual(Catalog.bundled.matches(name: "No Such Thing"), [])
    }

    func testAdornedItemIsReportedAsNotExact() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        // The adorned Swansong: its stats include adornments that the screen does not show.
        let scan = try XCTUnwrap(Scan(lines: [
            "Godforged Wild Swansong", "Inventory", "Godforged Wild Swansong", "193% Swansong", "Level 13", "Anguished 3",
            "STATS", "Att: 1 654 (+1 641) Mag: 1 654 (+975) Def: 135 (+126)", "Res: 135 (+126) Dex: 96 (+83) Ward: 202% (+182)",
            "ABILITY",
        ]))
        XCTAssertEqual(scan.item.id, "swansong")
        XCTAssertFalse(scan.result.exact)
    }

    func testSmallStatIsNamedByItsLowestQuality() {
        let catalog = Catalog(items: [CatalogItem(id: "ring", name: "Ring", stats: ["defense": 7], boss: -1)])
        let scan = Scan(lines: ["Ornate Ring", "Inventory", "Ornate Ring", "STATS", "Def: 14 (+5)", "DETAILS"], catalog: catalog)
        XCTAssertEqual(scan?.generatedName, "186% Ring")
    }
}

final class AdornmentTests: XCTestCase {
    /// One adorned item, read with tools/ocr.swift from seven screenshots taken while scrolling down its
    /// screen. The frames hold the lines from `Adornments.readable`; descriptions and details are left out.
    static let top = "Godforged Wild Swansong | Inventory | Godforged Wild Swansong | 193% Swansong | Level 13 | Anguished 3 | Locked | * 10 | STATS | Att: 1 654 (+1 641) | Res: 135 (+126) | Mag: 1 654 (+975) Def: 135 (+126) | Dex: 96 (+83) Ward: 202% (+182) | Crit: 24% (+ 23) | Two handed | DRAGON | ABILITY | Swansong"
    static let frames = [
        "Att: 1 720 Mag: 1 720 Def: 135 Res: 135 Dex: 96 | +Def/Res Penetration: +6% | ANGUISHED CRUCIBLE | * DARKRIFT CRUCIBLE | HALLOWED CRUCIBLE | TITAN CRUCIBLE | YELMOGUS CRUCIBLE | YGGDRASIL CRUCIBLE | ADORNMENTS | Legendary Eye of the Morrigan | Att: 20 Mag: 20 Def: 13 Res: 13 Dex: 8 Crit: 2% | Legendary Eye of the Morrigan | Att: 19 Mag: 19 Def: 13 Res: 13 Dex: 8 Crit: 2% | Legendary Eye of the Morrigan",
        "Legendary Eye of the Morrigan | Att: 19 Mag: 19 Def: 13 Res: 13 Dex: 8 Crit: 2% | Legendary Eye of the Morrigan | Att: 19 Mag: 19 Def: 13 Res: 13 Dex: 8 Crit: 2% | * Legendary Eye of the Morrigan | Att: 19 Mag: 19 Def: 13 Res: 13 Dex: 8 Crit: 2% | Legendary Eye of the Morrigan | Att: 19 Mag: 19 Def: 13 Res: 13 Dex: 8 Crit: 2% | Famed Eye of the Morrigan | Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2%",
        "Att: 19 Mag: 19 Def: 13 Res: 13 Dex: 8 Crit: 2% | Legendary Eye of the Morrigan | Att: 19 Mag: 19 Def: 13 Res: 13 Dex: 8 Crit: 2% | Famed Eye of the Morrigan | Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2% | Famed Eye of the Morrigan | Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2% | Famed Eye of the Morrigan | Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2% | * Superior Eye of the Morrigan",
        "Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2% | Famed Eye of the Morrigan | Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2% | Famed Eye of the Morrigan | Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2% | * Superior Eye of the Morrigan | Att: 14 Mag: 14 Def: 10 Res: 10 Dex: 8 Crit: 2% | • Superior Eye of the Morrigan | Att: 14 Mag: 14 Def: 10 Res: 10 Dex: 8 Crit: 2% | • Superior Eye of the Morrigan",
        "Att: 16 Mag: 16 Def: 11 Res: 11 Dex: 8 Crit: 2% | • Superior Eye of the Morrigan | Att: 14 Mag: 14 Def: 10 Res: 10 Dex: 8 Crit: 2% | * Superior Eye of the Morrigan | Att: 14 Mag: 14 Def: 10 Res: 10 Dex: 8 Crit: 2% | * Superior Eye of the Morrigan | Att: 14 Mag: 14 Def: 9 Res: 9 Dex: 8 Crit: 2% | Eye of the Morrigan | Att: 12 Mag: 12 Def: 8 Res: 8 Dex: 8 Crit: 2% | DETAILS",
        "Att: 14 Mag: 14 Def: 9 Res: 9 Dex: 8 Crit: 2% | Eye of the Morrigan | Att: 12 Mag: 12 Def: 8 Res: 8 Dex: 8 Crit: 2% | DETAILS | Slots 12/12 | APPRAISER'S LOUPE | DEMONWORKING TOOLS",
    ]

    func testAdornedItemIsExactOnceTheSlotCountIsRead() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let screen = try XCTUnwrap(ItemScreen(lines: lines(Self.top)))
        XCTAssertFalse(try XCTUnwrap(Scan(screen: screen)).result.exact, "the stats as shown fit no quality")
        var adornments = Adornments()
        for frame in Self.frames.dropLast() { adornments.add(lines: lines(frame)) }
        XCTAssertEqual(adornments.kinds.count, 6)
        XCTAssertFalse(try XCTUnwrap(Scan(screen: screen, adornments: adornments)).result.exact, "no slot count yet")
        adornments.add(lines: lines(Self.frames.last!))
        XCTAssertEqual(adornments.used, 12)
        let scan = try XCTUnwrap(Scan(screen: screen, adornments: adornments))
        XCTAssertTrue(scan.result.exact)
        XCTAssertEqual(scan.generatedName, "195% Swansong")
        // The game's loupe rates this item 99.0 of 100: half of 195 plus 3 for Godforged.
        XCTAssertEqual(NameTemplate.render("{forged} {rating}", scan: scan), "198 99.0")
    }

    func testTheNamesOfWhatIsOnAreRead() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        var adornments = Adornments()
        for frame in Self.frames.dropLast() { adornments.add(lines: lines(frame)) }
        XCTAssertNil(adornments.wearing(sum: nil), "no slot count yet")
        adornments.add(lines: lines(Self.frames.last!))
        // Twelve slots, and twelve told apart by being in view together.
        let scan = try XCTUnwrap(Scan(screen: try XCTUnwrap(ItemScreen(lines: lines(Self.top))), adornments: adornments))
        XCTAssertEqual(scan.wearing?.unread, 0)
        XCTAssertEqual(scan.wearing?.worn.map { "\($0.count) \($0.quality ?? "plain")" }, ["1 plain", "3 famed", "5 legendary", "3 superior"])
    }

    /// Six alike never show at once: the stats tell how many there are.
    func testHowManyAlikeThereAreComesFromTheStats() {
        var adornments = Adornments()
        adornments.add(lines: lines("ADORNMENTS | Jewel of Creation | HP: 18 | Jewel of Creation | HP: 18 | DETAILS | Slots 6/6"))
        XCTAssertEqual(adornments.wearing(sum: nil)?.worn, [.init(name: "Jewel of Creation", count: 2)])
        XCTAssertEqual(adornments.wearing(sum: nil)?.unread, 4)
        XCTAssertEqual(adornments.wearing(sum: ["hp": 108])?.worn, [.init(name: "Jewel of Creation", count: 6)])
    }

    func testAPieceOfATitanIsNamedOverItsDescription() throws {
        try needCatalog("Steady Hands of Selene", "Arms of Selene")
        var adornments = Adornments()
        adornments.add(lines: lines("ADORNMENTS | • Ornate Steady Hands of Selene | A piece of a Titan themself. These pieces can be used | to augment celestial weapons at a Titan Workshop. | Att: 169 Mag: 169 | Legendary Steady Hands of Selene | to augment celestial weapons at a Titan Workshop. | Att: 142 Mag: 142 | Ornate Arms of Selene | This piece will make hybrid spells and skills more | effective. | Att: 46 Mag: 46 Crit: 1% | DETAILS | Slots 3/5"))
        XCTAssertEqual(adornments.wearing(sum: nil)?.worn, [.init(name: "Arms of Selene", quality: "ornate", count: 1),
                                                                  .init(name: "Steady Hands of Selene", quality: "legendary", count: 1),
                                                                  .init(name: "Steady Hands of Selene", quality: "ornate", count: 1)])
    }

    /// A second adorned item, from four screenshots: renamed by its owner, three of fifteen slots filled,
    /// and an adornment that adds ward. The item is found by the game's name in the header, not by the custom one.
    func testRenamedItemWithFewAdornments() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let screen = try XCTUnwrap(ItemScreen(lines: lines("Masterforged Bestial Ymir Brilliant Feathers | Inventory | Masterforged Bestial Ymir Brilliant Feathers | 188% Och omdöpt som test | Level 11 | Exotic | Locked | • 10 | STATS | Att: 1 238 (+1 225) Mag: 28 (-651) Def: 20 (+11) | Res: 20 (+11) Dex: 32 (+19) Ward: 132% (+112) | Crit: 8% (+ 7) Two handed | Faction Element Damage: +10% | DRAGON | ABILITY | Slice")))
        XCTAssertEqual(screen.name, "Bestial Ymir Brilliant Feathers")
        var adornments = Adornments()
        for frame in [
            "Masterforged Bestial Ymir Brilliant Feathers | Inventory | Masterforged Bestial Ymir Brilliant Feathers | 188% Och omdöpt som test | Level 11 | Exotic | Locked | • 10 | STATS | Att: 1 238 (+1 225) Mag: 28 (-651) Def: 20 (+11) | Res: 20 (+11) Dex: 32 (+19) Ward: 132% (+112) | Crit: 8% (+ 7) Two handed | Faction Element Damage: +10% | DRAGON | ABILITY | Slice",
            "STATS | Att: 1 238 (+1 225) Mag: 28 (-651) Def: 20 (+11) | Res: 20 (+11) Dex: 32 (+19) Ward: 132% (+112) | Crit: 8% (+ 7) Two handed | Faction Element Damage: +10% | DRAGON | ABILITY | Slice | ADORNMENTS | Eye of the Morrigan | Att: 12 Mag: 12 Def: 8 Res: 8 Dex: 8 Crit: 2% | Mammon's Teardrop",
            "ADORNMENTS | Eye of the Morrigan | Att: 12 Mag: 12 Def: 8 Res: 8 Dex: 8 Crit: 2% | * Mammon's Teardrop | Att: 8 Mag: 8 Def: 6 Res: 6 Dex: 12 Ward: 1% Crit: 1% | Mammon's Teardrop | Att: 8 Mag: 8 Def: 6 Res: 6 Dex: 12 Ward: 1% Crit: 1% | DETAILS | Slots 3/15",
            "Att: 8 Mag: 8 Def: 6 Res: 6 Dex: 12 Ward: 1% Crit: 1% | Mammon's Teardrop | Att: 8 Mag: 8 Def: 6 Res: 6 Dex: 12 Ward: 1% Crit: 1% | DETAILS | Slots 3/15",
        ] { adornments.add(lines: lines(frame)) }
        XCTAssertEqual(adornments.kinds.count, 2)
        XCTAssertEqual(adornments.used, 3)
        let scan = try XCTUnwrap(Scan(screen: screen, adornments: adornments))
        XCTAssertEqual(scan.item.name, "Ymir Brilliant Feathers")
        XCTAssertTrue(scan.result.exact)
        XCTAssertEqual(scan.result.quality, 172)
        // The game's loupe rates this item 86.5 of 100: half of 172 plus 1 for Masterforged.
        XCTAssertEqual(NameTemplate.render("{forged}% {base} {rating}", scan: scan), "173% Ymir Brilliant Feathers 86.5")
        XCTAssertEqual(NameTemplate.render("{quality}%", scan: scan), "172%")
    }

    /// Celestial weapons from a screen recording of the game: level 20, no forge bonus, and Titan pieces
    /// as adornments, some of which lower a stat.
    func testCelestialWeapons() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let staff = try XCTUnwrap(Scan(lines: lines("Celestial Staff | Inventory | 0000 | Celestial Staff | Celestial Staff of Oceanus | Level 20 | Locked | STATS | Att: 0 (-13) Mag: 1 230 (+551) Def: 0 (-9) | Res: 210 (+201) Dex: 0 (-13) Ward: 22% (+2) | Foresight: 120 (+120) Crit: 2% (+1) | DETAILS | Slots 0/5 g")))
        XCTAssertTrue(staff.result.exact)
        XCTAssertEqual(staff.result.quality, 100)
        XCTAssertEqual(staff.generatedName, "Celestial Staff")  // a celestial weapon has no quality to name

        var tracker = Tracker()
        let top = lines("Celestial Lute | Inventory | Celestial Lute | Celestial Lute of Prometheus | Level 20 | Equipped | STATS | HP: 180 (+180) Att: 1 567 (+1 554) Mag: 1 287 (+608) | Def: 210 (+201) Res: -345 (-354) Dex: 0 (-13) | Ward: 22% (+2) Crit: 32% (+31) | Follower Stats: +7% | ADORNMENTS | Legendary Steady Hands of Prometheus | Att: 65 Res: -129 Crit: 8%")
        XCTAssertEqual(tracker.read(lines: top, whole: top).scan?.result.exact, false)
        // The header slides under the status bar, where the clock stands in for the name: still the same item.
        let sliding = lines("07:00 | Inventory | 60 | Celestial Lute | Celestial Lute of Prometheus | Level 20 | STATS | HP: 180 (+180) Att: 1 567 (+1 554) Mag: 1 287 (+608)")
        XCTAssertNil(ItemScreen(lines: sliding))
        XCTAssertNil(tracker.read(lines: sliding, whole: sliding).scan)
        let rest = lines("Att: 65 Res: -129 Crit: 8% | Legendary Steady Hands of Prometheus | Att: 75 Res: -148 Crit: 8% | Legendary Steady Hands of Selene | Att: 147 Mag: 147 | Att: 69 Res: -137 Crit: 8% | Att: 71 Res: -141 Crit: 8% | DETAILS | Slots 5/5")
        let reading = tracker.read(lines: rest, whole: rest)
        XCTAssertTrue(reading.slotsRead)
        XCTAssertEqual(reading.scan?.result.exact, true)
        XCTAssertEqual(reading.scan?.result.quality, 100)
        XCTAssertEqual(reading.scan?.generatedName, "Celestial Lute")
    }

    /// From the app's log on 2026-12-27: the anguished row was read as two lines, and the second was taken
    /// for an adornment. The slot count then said that nothing was filled.
    func testASplitAnguishedRowIsNotAnAdornment() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        var tracker = Tracker()
        let top = lines("Ornate Arisen Deathbringer | Inventory | 000000 | Ornate Arisen Deathbringer | Anguished 4 | STATS | Att: 391 (+378) | Mag: 120 (-559) | Def: o (-9) Res: 0 (-9) | Dex: 15 (+2) Ward: 0% (-20) Crit: 0% (-1) | EXP Bonus: +29% | DARK | ANGUISHED STATS | Att: 417 Mag: 128 | Dex: 15 | EXP Bonus: +29% | + Faction Element Damage: +7% | This item receives alternate stats when equipped in its")
        let reading = tracker.read(lines: top, whole: top)
        XCTAssertTrue(tracker.adornments.kinds.isEmpty)
        XCTAssertEqual(reading.scan?.generatedName, "181% Arisen Deathbringer")
        // The header has scrolled away and only the second half of the row is left above the text.
        var rows = Adornments()
        rows.add(lines: lines("Dex: 15 | EXP Bonus: +29% | This item receives alternate stats when equipped in its | ANGUISHED CRUCIBLE"))
        XCTAssertTrue(rows.kinds.isEmpty)
        // A row taken by mistake does not count once the slots say that none is filled.
        var wrong = Adornments()
        wrong.add(lines: lines("Dex: 15 | DETAILS | Slots 0/6 3"))
        XCTAssertTrue(wrong.isEmpty)
    }

    /// From the app's log on 2026-12-27: a long row wraps, a row is cut off at the screen's edge, the header
    /// reads "STATS-", and a "Renamed" banner hides the next item's header.
    func testWrappedAndCutRowsAndAHiddenHeader() throws {
        var rows = Adornments()
        rows.add(lines: lines("Superior Contraption | of armour when adorned upon it. | HP: 9 Mana: 9 Att: 3 Mag: 3 Def: 3 Res: 3 Dex: 2 | Ward: 2% | Legendary Soul of Rhada | damage taken. | Def: 26 Res: 26 Ward: 2% | ken. | Def: 26 | DETAILS | Slots 2/6"), header: true)
        XCTAssertEqual(rows.kinds.count, 3)
        XCTAssertEqual(rows.totals(), [["hp": 9, "mana": 9, "attack": 3, "magic": 3, "defense": 29, "resistance": 29, "dexterity": 2, "ward": 4]])

        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        var tracker = Tracker()
        let cuirass = lines("Ornate Arisen Deathbringer | Inventory | Ornate Arisen Deathbringer | Anguished 4 | STATS- | Att: 391 (+378) | Mag: 120 (-559) | Dex: 15 (+2)")
        XCTAssertEqual(tracker.read(lines: cuirass, whole: cuirass).scan?.generatedName, "181% Arisen Deathbringer")
        let hidden = lines("Renamed: Ornate Arisen Deathbringer | Godforged Fey Yeti Coat | Level 13 | STATS | HP: 537 (+478) | Mag: 11 (-12) | Att: 11 (-12) | ADORNMENTS | Def: 18 Res: 18 Ward: 2%")
        // The name under the picture is read under the banner, so the new item takes the old one's place.
        XCTAssertEqual(tracker.read(lines: hidden, whole: hidden).screen?.displayName, "Godforged Fey Yeti Coat")
        XCTAssertEqual(tracker.held?.displayName, "Godforged Fey Yeti Coat")
        // With no name to read, another item's stats leave nothing held.
        _ = tracker.read(lines: cuirass, whole: cuirass)
        let nameless = lines("Renamed: Ornate Arisen Deathbringer | STATS | HP: 537 (+478) | Mag: 11 (-12) | Att: 11 (-12) | DETAILS")
        XCTAssertTrue(tracker.read(lines: nameless, whole: nameless).lost)
        XCTAssertNil(tracker.held)
        // An accessory with an empty STATS box must not leave the previous item's name to insert.
        _ = tracker.read(lines: cuirass, whole: cuirass)
        let pendant = lines("Ornate Stone Pendant | Inventory | Ornate Stone Pendant | Locked | 6 | STATS | DETAILS | Equip place Accessory")
        XCTAssertTrue(tracker.read(lines: pendant, whole: pendant).lost)
        // Behind the rename dialog nothing is collected.
        _ = tracker.read(lines: cuirass, whole: cuirass)
        let dialog = lines("HP: 9 | RENAME ITEM | Please enter a new name for this item: | Slots 8/8")
        _ = tracker.read(lines: dialog, whole: dialog)
        XCTAssertTrue(tracker.adornments.kinds.isEmpty)
        XCTAssertNil(tracker.adornments.used)
    }

    /// From the app's log on 2026-12-27: a name too long for one line above "Inventory", with the forge word
    /// misread where the name is repeated. The item has negative base stats and is at forge level 12.
    func testANameOnTwoLinesWithNegativeStats() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        var tracker = Tracker()
        let top = lines("Demonforged Arisen Plagued Cuirass | Diabolus | Inventory | Demontorged Arisen Plagued Cuirass Diabolus | Level 12 | Exotic | Locked | STATS | HP: -434 (-493) Mana: -482 (-559) Att: 6 (-17) | Mag: 6 (-17) Def: 1 547 (+1 110) Res: 591 (+154) | Dex: 48 (+48) Ward: 29% (+25) | ADORNMENTS | Red Pinion | upon it. | HP: 12 Def: 6 Res: 6 Dex: 12 Ward: 1%")
        XCTAssertEqual(tracker.read(lines: top, whole: top).scan?.screen.displayName, "Demonforged Arisen Plagued Cuirass Diabolus")
        let rest = lines("HP: 12 Def: 6 Res: 6 Dex: 12 Ward: 1% | Jewel of the End | It. | HP: 16 Mana: 16 Def: 8 Res: 8 Ward: 1% | Saturn's Eye | it. | HP: 8 Mana: 8 Att: 6 Mag: 6 Def: 6 Res: 6 Ward: 1% | DETAILS | Slots 6/6 g")
        let scan = try XCTUnwrap(tracker.read(lines: rest, whole: rest).scan)
        XCTAssertEqual(scan.generatedName, "174% Arisen Plagued Cuirass Diabolus")
        XCTAssertEqual(NameTemplate.render("{rating}", scan: scan), "88.0")  // the loupe gave 88.0
        // The loupe's result lists the stats in a row, and once solved nothing more is collected.
        let loupe = lines("HP: 8 Mana: 8 Att: 6 | You have found... | Rating: 88.0/100 | HP: -434 Mana: -482 Att: 6 Mag: 6 Def: 1 547 Res: 591 | Dex: 48 Ward: 29%")
        _ = tracker.read(lines: loupe, whole: loupe)
        let elsewhere = lines("Some other app | HP: 3 Def: 3")
        _ = tracker.read(lines: elsewhere, whole: elsewhere)
        XCTAssertEqual(tracker.adornments.kinds.count, 3)
    }

    /// From a screenshot on 2026-12-28: godforged, unadorned and appraised. 94.0 is (185 + 3) / 2, and magic and
    /// mana give the same on their own. "Att: o" is a stat the item does not have, shown for the comparison.
    func testAGodforgedItemsStatsAndRatingAgree() throws {
        let catalog = Catalog(items: [CatalogItem(id: "t", name: "Arisen Terror", stats: ["magic": 272, "mana": 160], boss: 1)])
        let screen = lines("Godforged Arisen Terror | Inventory | Godforged Arisen Terror | Level 13 | Locked | Rating: 94.0/100 | * 10 | STATS | Mana: 790 (+790) Att: o (-288) Mag: 1 343 (+1 055) | Gold Bonus: +58% Orn Bonus: +58% | DETAILS | Equip place Weapon | Slots 0/6 | Max: 6")
        let rated = try XCTUnwrap(Scan(lines: screen, catalog: catalog))
        XCTAssertEqual(rated.result.quality, 185)
        XCTAssertEqual(rated.ratingAgrees, true)
        let unrated = try XCTUnwrap(Scan(lines: screen.filter { !$0.hasPrefix("Rating") }, catalog: catalog))
        XCTAssertEqual(unrated.result, .init(quality: 185, range: 185...185, exact: true))
        for (stat, base, shown) in [("magic", 272, 1343), ("mana", 160, 790), ("attack", 0, 0)] {
            XCTAssertEqual(Assessment.value(of: stat, base: base, level: 13, quality: 185, bossScaling: true), shown, stat)
        }
    }

    /// From a screenshot on 2026-12-28, level 11, unadorned and appraised: 100.0 is (199 + 1) / 2. The picture was
    /// scrolled past "Inventory", so the app does not take it; the header is put back to assess what it shows.
    func testAMasterforgedItemsStatsAndRatingAgree() throws {
        let stats = ["defense": 158, "resistance": 158, "hp": 288, "dexterity": 108, "crit": 1, "foresight": 36]
        let catalog = Catalog(items: [CatalogItem(id: "g", name: "Psi Olympia Garb", stats: stats, boss: 1)])
        let shown = lines("Masterforged Psi Olympia Garb | Level 11 | Exotic ? | Rating: 100.0/100 | * 9 | STATS | HP: 1 368 (+1 309) | Mana: o (-77) Att: o (-23) | Mag: 0 (-23) | Def: 756 (+319) | Res: 756 (+319) | Dex: 262 (+262) Ward: 0% (-4) | Foresight: 182 (+182) | Crit: 1% (+1) | DETAILS | Equip place Torso | Slots 0/7 | Max: 7")
        XCTAssertNil(ItemScreen(lines: shown))
        let screen = ["Masterforged Psi Olympia Garb", "Inventory"] + shown
        let rated = try XCTUnwrap(Scan(lines: screen, catalog: catalog))
        XCTAssertEqual(rated.result.quality, 199)
        XCTAssertEqual(rated.ratingAgrees, true)
        let unrated = try XCTUnwrap(Scan(lines: screen.filter { !$0.hasPrefix("Rating") }, catalog: catalog))
        XCTAssertEqual(unrated.result, .init(quality: 199, range: 199...199, exact: true))
        for (stat, base) in stats {
            XCTAssertEqual(Assessment.value(of: stat, base: base, level: 11, quality: 199, bossScaling: true), unrated.screen.stats[stat], stat)
        }
    }

    /// From a screenshot on 2026-12-28: no level line and no forge word is level 1, and the dexterity is the base.
    func testALevelOneItemWithoutALevelLine() throws {
        let catalog = Catalog(items: [CatalogItem(id: "s", name: "Crooked Shotel", stats: ["attack": 178, "dexterity": 34], boss: 1)])
        let screen = lines("Superior Crooked Shotel | Inventory | Superior Crooked Shotel | Rating: 55.5/100 | * 8 | STATS | Att: 198 (-90) Mag: 0 (-288) Dex: 34 (+34) | Damage to Ward: +15% | DETAILS | Equip place Weapon | Slots 0/0 | Max: 3")
        let rated = try XCTUnwrap(Scan(lines: screen, catalog: catalog))
        XCTAssertEqual(rated.result.quality, 111)
        XCTAssertEqual(rated.ratingAgrees, true)
        XCTAssertEqual(rated.screen.level, 1)
        XCTAssertTrue(rated.screen.levelCertain)
        XCTAssertEqual(Assessment.value(of: "attack", base: 178, level: 1, quality: 111, bossScaling: true), 198)
        XCTAssertEqual(Assessment.value(of: "dexterity", base: 34, level: 1, quality: 111, bossScaling: true), 34)
    }

    /// From two screenshots on 2026-12-28, the same item before and after appraisal: 35.0 is 70 / 2, and 35 mana of
    /// 50 gives 70 too. A third, unrated, is 79: 316 HP of 400, and 143 is 180 x 0.79 = 142.2 rounded up.
    func testBrokenItems() throws {
        let catalog = Catalog(items: [
            CatalogItem(id: "c", name: "Blue Crystal", stats: ["mana": 50], boss: 0),
            CatalogItem(id: "h", name: "Immortal Hat", stats: ["defense": 180, "resistance": 180, "hp": 400], boss: -1),
        ])
        let crystal = lines("Broken Blue Crystal | Inventory | Broken Blue Crystal | Rating: 35.0/100 | STATS | Mana: 35 (+35) Att: 0 (-20) Mag: 0 (-20) Def: 0 (-20) | DETAILS")
        let rated = try XCTUnwrap(Scan(lines: crystal, catalog: catalog))
        XCTAssertEqual(rated.result.quality, 70)
        XCTAssertEqual(rated.ratingAgrees, true)
        XCTAssertEqual(Scan(lines: crystal.filter { !$0.hasPrefix("Rating") }, catalog: catalog)?.result.quality, 70)
        let hat = lines("Broken Gloomy Immortal Hat | Inventory | Broken Gloomy Immortal Hat | *9 | STATS | HP: 316 (+316) | Def: 143 (-1 243) Res: 143 (-580) | Dex: 0 (-140) Ward: 0% (-25) | DARK | DETAILS")
        XCTAssertEqual(Scan(lines: hat, catalog: catalog)?.result, .init(quality: 79, range: 79...79, exact: true))
    }

    /// Nothing in the code stops at a lowest quality: every one below 100 % is found again from what it gives.
    func testEveryBrokenQualityIsFoundFromItsStats() {
        for (base, boss) in [(["defense": 180, "resistance": 180, "hp": 400], false), (["defense": 323, "hp": -275, "mana": -275], true)] {
            for quality in 1...99 {
                let stats = base.mapValues { Assessment.stat(base: $0, level: 1, quality: quality, bossScaling: boss) }
                let found = Assessment.quality(stats: stats, baseStats: base, level: 1, bossScaling: boss)
                XCTAssertTrue(found?.exact == true && found?.range.contains(quality) == true, "\(quality) %")
            }
        }
    }

    /// From a screenshot on 2026-12-28: 97.0 is 194 / 2, and the negative HP and mana give 194 without it.
    /// The picture was scrolled past "Inventory"; the header is put back.
    func testNegativeBasesAtAHighQuality() throws {
        let catalog = Catalog(items: [CatalogItem(id: "b", name: "Arisen Fey Banshee Robe",
                                                  stats: ["defense": 323, "resistance": 335, "hp": -275, "mana": -275, "ward": 1], boss: 1)])
        let screen = lines("Ornate Arisen Fey Banshee Robe | Inventory | Ornate Arisen Fey Banshee Robe | Level 10 | Exotic | Rating: 97.0/100 | STATS | HP: -514 (-573) | Mana: -514 (-591) Att: o (-23) | Mag: 0 (-23) Def: 1 423 (+986) | Res: 1 465 (+1 028) | Ward: 22% (+18) | Def/Res Penetration: +3% | DETAILS")
        XCTAssertEqual(Scan(lines: screen, catalog: catalog)?.ratingAgrees, true)
        let unrated = try XCTUnwrap(Scan(lines: screen.filter { !$0.hasPrefix("Rating") }, catalog: catalog))
        XCTAssertEqual(unrated.result, .init(quality: 194, range: 194...194, exact: true))
        for (stat, shown) in unrated.screen.stats where stat != "attack" && stat != "magic" {
            XCTAssertEqual(Assessment.stat(base: unrated.item.stats[stat]!, level: 10, quality: 194, bossScaling: true), shown, stat)
        }
    }

    /// From a tall screenshot on 2026-12-28: the box of anguished stats under the item's own is not read, as the
    /// item's or as an adornment, also when a scroll has put the STATS header out of sight.
    func testAnguishedStatsAreNotTheItems() throws {
        let catalog = Catalog(items: [CatalogItem(id: "s", name: "Fey Surtr's Cuirass", stats: ["defense": 235, "resistance": 235, "ward": 9], boss: 1)])
        let anguished = lines("ANGUISHED STATS | Def: 1 220 Res: 1 220 | +Status Protection: +5% | This item receives alternate stats when equipped in its")
        let screen = lines("Ornate Fey Surtr's Cuirass | Inventory | Ornate Fey Surtr's Cuirass | Level 10 | Anguished 11 | Rating: 97.5/100 | STATS | HP: 0 (-59) | Def: 1 044 (+607) Res: 1 044 (+607) Ward: 57% (+53)") + anguished
        let scan = try XCTUnwrap(Scan(lines: screen, catalog: catalog))
        XCTAssertEqual(scan.screen.stats["defense"], 1044)
        XCTAssertEqual(scan.ratingAgrees, true)
        XCTAssertNil(ItemScreen.statBlock(anguished))
        var adornments = Adornments()
        adornments.add(lines: screen)
        adornments.add(lines: anguished)
        XCTAssertTrue(adornments.kinds.isEmpty)
    }

    /// Bonus lines the catalogue has no stat for, also read without their "+" or with a loss.
    func testABonusLineIsNotAStat() {
        for bonus in ["Def/Res Penetration: +3%", "+Status Protection: +5%", "Damage to Ward: +15%", "Damage to Ward: 15%",
                      "Damage to Ward: -15%", "Def/Res: -3%", "Gold Bonus: +58% Orn Bonus: +58%"] {
            XCTAssertEqual(ItemScreen.statBlock(["STATS", "Att: 198", bonus]), ["attack": 198], bonus)
        }
    }

    /// From the joined picture of an item, cut to 1206 x 4200: the last row and the slot count lie under 85 % of it.
    func testATallPagesLastRowsAreRead() {
        let page: [(Double, String)] = [
            (0.36, "ADORNMENTS"), (0.45, "HP: 26 Mana: 26 Def: 13 Res: 13 Ward: 2%"), (0.77, "Def: 26 Res: 26 Ward: 2%"),
            (0.983, "HP: 7 Mana: 7 Att: 5 Mag: 5 Def: 5 Res: 5 Ward: 2%"), (0.99, "Slots 3/3"),
        ]
        func worn(width: Double, height: Double) -> Adornments {
            let band = Adornments.readable(width: width, height: height)
            var adornments = Adornments()
            adornments.add(lines: page.filter { band.contains($0.0) }.map(\.1))
            return adornments
        }
        XCTAssertEqual(worn(width: 1206, height: 4200).kinds.count, 3)
        XCTAssertEqual(worn(width: 1206, height: 4200).used, 3)
        // A phone's screen keeps the band: what lies at its lower edge may be half a row.
        for (width, height) in [(1206.0, 2622.0), (1184, 2576)] {
            XCTAssertEqual(Adornments.readable(width: width, height: height), Adornments.readable)
            XCTAssertEqual(worn(width: width, height: height).kinds.count, 2)
            XCTAssertNil(worn(width: width, height: height).used)
        }
    }

    /// From a whole-page screenshot read at 1000 wide: the header lost a letter of the name, and the item was dropped.
    func testAHeaderReadOneLetterOffTheNameUnderThePicture() throws {
        let rest = "19 | Ornate Fey Surtr's Cuirass | Level 10 | Rating: 97.5/100 | STATS | Def: 1 044 (+607)"
        for header in ["Ornate Fey Surt's Cuirass", "Ornate Fey Surtr's Cuiras", "Ornate Fey Surtr's Cuiross"] {
            let screen = try XCTUnwrap(ItemScreen(lines: lines("\(header) | Inventory | \(rest)")), header)
            XCTAssertEqual(screen.displayName, "Ornate Fey Surtr's Cuirass", header)
        }
        // Two letters off, or another line altogether, is not the name.
        XCTAssertNil(ItemScreen(lines: lines("Ornate Fey Surt's Cuiras | Inventory | \(rest)")))
        XCTAssertNil(ItemScreen(lines: lines("07:00 | Inventory | \(rest)")))
    }

    /// From the app's log on 2027-01-01: a mark read in front of the name under the picture joined the header with
    /// the battery's level above it, and the item was not read.
    func testAMarkInFrontOfTheNameUnderThePicture() throws {
        let page = "09:13 1 | | 10 | Broken Ancient Fire Essence | Inventory | • Broken Ancient Fire Essence | * 10 | The ancient elves seldomly carried essences to ward off the | STATS | HP: 58 (+58) | Mana: 58 (+58) Att: 15 (-5) Mag: 15 (-5) | DETAILS"
        for underNotice in [false, true] {
            let screen = ItemScreen(lines: lines(page), underNotice: underNotice)
            XCTAssertEqual(screen?.displayName, "Broken Ancient Fire Essence", "under notice: \(underNotice)")
        }
        // The same where a toast hides the header, and where the mark is on the header.
        for other in [page.replacingOccurrences(of: "Broken Ancient Fire Essence | Inventory", with: "Used: Potion"),
                      page.replacingOccurrences(of: "Broken Ancient Fire Essence | Inventory", with: "• Broken Ancient Fire Essence | Inventory")] {
            XCTAssertEqual(ItemScreen(lines: lines(other))?.displayName, "Broken Ancient Fire Essence", other)
        }
    }

    /// The rating's point as two readings of one screenshot gave it: 97 alone is another quality, 194 for 195.
    func testARatingWhosePointIsReadAsAnotherMark() {
        for written in ["97.5", "97,5", "97•5", "97-5", "97·5"] {
            let screen = ItemScreen(lines: lines("Ornate Fey Surtr's Cuirass | Inventory | Ornate Fey Surtr's Cuirass | Rating: \(written)/100 | STATS | Def: 1 044"))
            XCTAssertEqual(screen?.rating, 97.5, written)
        }
    }

    /// From a screenshot of a hood: its two columns of stats were read as a line of the player record.
    func testAnItemsStatColumnsAreNoLineOfTheRecord() {
        let screen = PlayerScreen(rows: [(left: 0.05, right: 0.4, y: 0.5, text: "Def: 1 001 (-385)"),
                                         (left: 0.6, right: 0.9, y: 0.5, text: "Dex: 40 (-100)")])
        XCTAssertTrue(screen.stats.isEmpty)
    }

    /// From six screenshots on 2026-12-28, level 10: the formula at the quality the app gave, against each screen.
    func testHeadPiecesAndARobeForwards() throws {
        let items: [(name: String, level: Int, quality: Int, boss: Int, base: [String: Int], shown: [String: Int])] = [
            ("Taranis Hood", 10, 187, -1, ["defense": 265, "resistance": 265, "dexterity": 20], ["defense": 1001, "resistance": 1001, "dexterity": 40]),
            ("Fallen Sky Cowl", 10, 181, 1, ["defense": 230, "resistance": 230, "ward": 1], ["defense": 942, "resistance": 942, "ward": 20]),
            ("Lyonesse Crown", 10, 188, 1, ["defense": 265, "resistance": 235, "hp": 32, "mana": 44, "foresight": 40],
             ["defense": 1138, "resistance": 1006, "hp": 136, "mana": 196, "foresight": 170]),
            ("Fey Banshee Veil", 10, 188, 1, ["defense": 290, "resistance": 335, "hp": -250, "mana": -250, "ward": 1],
             ["defense": 1241, "resistance": 1420, "hp": -451, "mana": -451, "ward": 21]),
            ("Arisen Fey Plagued Helmet", 10, 192, 1, ["defense": 368, "resistance": 290, "hp": -275, "mana": -275, "ward": 3],
             ["defense": 1590, "resistance": 1268, "hp": -508, "mana": -508, "ward": 25]),
            ("Arisen Banshee Robe", 1, 192, 1, ["defense": 143, "resistance": 320, "mana": 52], ["defense": 275, "resistance": 615, "mana": 100]),
        ]
        for item in items {
            for (stat, shown) in item.shown {
                XCTAssertEqual(Assessment.value(of: stat, base: item.base[stat]!, level: item.level, quality: item.quality, bossScaling: item.boss > 0),
                               shown, "\(item.name) \(stat)")
            }
        }
        // Their bonus lines are no stats.
        for bonus in ["Apex Start: 12% / Apex Rate: +6%", "Crit Damage: +5%", "Collateral Chance: +5% / Collateral Damage: +3%", "Follower Stats: +7%"] {
            XCTAssertEqual(ItemScreen.statBlock(["STATS", "Def: 942", bonus]), ["defense": 942], bonus)
        }
    }

    /// From a recording on 2026-12-28: godforged with six adornments. What they add, taken off, leaves the formula's
    /// numbers at (194 + 3) / 2 = 98.5, and the stats find that on their own.
    func testAnAdornedGodforgedItemAsItIsScrolled() throws {
        try needCatalog("Jewel of the End", "Manticore Eye", "Soul of Rhada")
        let stats = "STATS | HP: 46 (-13) Mana: 46 (-31) Att: 15 (-8) Mag: 15 (-8) | Def: 1 202 (+765) Res: 1 202 (+765) Ward: 42% (+38) | Dragon Damage: +20% | DRAGON | ADORNMENTS | Legendary Jewel of the End | upon it. | HP: 26 Mana: 26 Def: 13 Res: 13 Ward: 2% | Legendary Manticore Eye | damage to you. | HP: 6 Mana: 6 Att: 5 Mag: 5 Def: 5 Res: 5 Ward: 2% | Legendary Manticore Eye | damage to you. | HP: 7 Mana: 7 Att: 5 Mag: 5 Def: 5 Res: 5 Ward: 2%"
        let rest = lines("HP: 7 Mana: 7 Att: 5 Mag: 5 Def: 5 Res: 5 Ward: 2% | Legendary Soul of Rhada | damage taken. | Def: 26 Res: 26 Ward: 2% | Legendary Soul of Rhada | damage taken. | Def: 25 Res: 25 Ward: 2% | Legendary Manticore Eye | damage to you. | HP: 7 Mana: 7 Att: 5 Mag: 5 Def: 5 Res: 5 Ward: 2% | DETAILS | Slots 6/6 | Max: 6")
        for rating in ["Rating: 98.5/100 | ", ""] {
            var tracker = Tracker()
            let top = lines("Godforged Bulwark | Inventory | Godforged Bulwark | Level 13 | \(rating)\(stats)")
            _ = tracker.read(lines: top, whole: top)
            let scan = try XCTUnwrap(tracker.read(lines: rest, whole: rest).scan)
            XCTAssertEqual(scan.result.quality, 194, rating)
            XCTAssertTrue(scan.result.exact, rating)
            XCTAssertEqual(scan.wearing?.unread, 0, rating)
            XCTAssertEqual(scan.wearing?.worn.map(\.count).reduce(0, +), 6, rating)
            XCTAssertEqual(scan.wearing?.qualityLines, ["Manticore Eye: Legendary 134–150%, 2 × 151–166%.",
                                                        "Soul of Rhada: Legendary 151–156%, 157–162%.", "Jewel of the End: Legendary 157–162%."], rating)
        }
        for (stat, base, shown, added) in [("defense", 245, 1202, 79), ("resistance", 245, 1202, 79), ("ward", 2, 42, 12)] {
            XCTAssertEqual(Assessment.value(of: stat, base: base, level: 13, quality: 194, bossScaling: false) + added, shown, stat)
        }
    }

    /// An item the loupe has been used on shows its rating, which gives the quality without any stats.
    func testTheGamesRatingGivesTheQuality() throws {
        let pendant = try XCTUnwrap(Scan(lines: lines("Ornate Stone Pendant | Inventory | Ornate Stone Pendant | Locked | Rating: 93.5/100 | 6 | STATS | DETAILS | Equip place Accessory"), catalog: Catalog(items: [])))
        XCTAssertEqual(pendant.generatedName, "187% Stone Pendant")
        XCTAssertNil(pendant.ratingAgrees)
        XCTAssertNil(ItemScreen(lines: lines("Ornate Stone Pendant | Inventory | Ornate Stone Pendant | Locked | 6 | STATS | DETAILS")))

        // From the app's log on 2026-12-27: the stats and the rating agree.
        let catalog = Catalog(items: [CatalogItem(id: "c", name: "Ymir Cliffside Cuirass", stats: ["defense": 305, "resistance": 305], boss: 1)])
        let cuirass = lines("Ornate Ymir Cliffside Cuirass | Inventory | 000000 | Ornate Ymir Cliffside Cuirass | 200% Ymir Cliffside Cuirass | Level 10 | Anguished 10 | Rating: 100.0/100 | STATS | HP: 0 (-59) | Mana: o (-77) Att: o (-23) | Mag: 0 (-23) | Def: 1 390 (+953) | Res: 1 390 (+953) | Ward: 0% (- 4) | ANGUISIED STATS | Def: 1 599 Res: 1 599")
        let scan = try XCTUnwrap(Scan(lines: cuirass, catalog: catalog))
        XCTAssertEqual(scan.result.quality, 200)
        XCTAssertEqual(scan.ratingAgrees, true)
        // A forged item's rating includes the forge bonus, and a rating the stats contradict shows as a disagreement.
        let forged = try XCTUnwrap(Scan(lines: cuirass.map { $0 == "Level 10" ? "Level 11" : $0 == "Rating: 100.0/100" ? "Rating: 90.5/100" : $0 }, catalog: catalog))
        XCTAssertEqual(forged.result.quality, 180)
        XCTAssertNil(forged.ratingAgrees)  // at level 11 these stats fit no quality, so they cannot say
        let wrong = try XCTUnwrap(Scan(lines: cuirass.map { $0 == "Rating: 100.0/100" ? "Rating: 99.0/100" : $0 }, catalog: catalog))
        XCTAssertEqual(wrong.result.quality, 198)
        XCTAssertEqual(wrong.ratingAgrees, false)

        // From the app's log on 2026-12-27: the stats allow 182 and 183, and the loupe's 91.0 says 182.
        let crowns = Catalog(items: [CatalogItem(id: "k", name: "Ring", stats: ["defense": 7], boss: -1)])
        let crown = try XCTUnwrap(Scan(lines: ["Ornate Ring", "Inventory", "Ornate Ring", "Rating: 95.0/100", "STATS", "Def: 14 (+5)", "DETAILS"], catalog: crowns))
        XCTAssertEqual(crown.result.quality, 190)
        XCTAssertEqual(crown.ratingAgrees, true)  // 190 lies in the 186–200 that the stats allow

        // From a screenshot on 2026-12-27: renamed, adorned and not scrolled, so only the rating can tell.
        let adorned = try XCTUnwrap(Scan(lines: lines("Demonforged Arisen Plagued Cuirass | Diabolus | Inventory | Demonforged Arisen Plagued Cuirass Diabolus | 174% Arisen Plagued Cuirass Diabolus | Level 12 | Exotic | Locked Rating: 88.0/100 | STATS | HP: -434 (-493) | Def: 1 547 (+1 110) Res: 591 (+154)"), catalog: Catalog(items: [])))
        XCTAssertEqual(adorned.generatedName, "174% Arisen Plagued Cuirass Diabolus")
    }

    func testAnguishedStatsAndTheItemsOwnStatsAreNotAdornments() {
        var adornments = Adornments()
        adornments.add(lines: lines(Self.top))
        adornments.add(lines: lines("ANGUISHED STATS | Att: 1 720 Mag: 1 720 Def: 135 | +Def/Res Penetration: +6%"))
        adornments.add(lines: lines("Att: 1 720 Mag: 1 720 Def: 135 | This item receives alternate stats"))
        adornments.add(lines: lines("STATS | Crit: 1% | DETAILS | Att: 5"))
        XCTAssertTrue(adornments.isEmpty)
    }

    func testOnlyALineOfNothingButStatsIsARow() {
        XCTAssertEqual(Adornments.row("Att: 14 Mag: 14 Def: 9 Res: 9 Dex: 8 Crit: 2%"),
                       ["attack": 14, "magic": 14, "defense": 9, "resistance": 9, "dexterity": 8, "crit": 2])
        XCTAssertNil(Adornments.row("\u{2022} 10 Dex: 8 Crit: 2%"))
        XCTAssertNil(Adornments.row("Dex: 96 (+83) Ward: 202% (+182)"))
        XCTAssertNil(Adornments.row("Legendary Eye of the Morrigan"))
    }

    /// A row that was never read leaves no way to fill the slots that a quality explains.
    func testALeftOutKindLeavesThisLargeStatItemInexact() throws {
        try XCTSkipIf(Catalog.bundled.items.isEmpty, "no catalog: run tools/import_yaco.py")
        let screen = try XCTUnwrap(ItemScreen(lines: lines(Self.top)))
        var adornments = Adornments()
        for frame in Self.frames where !frame.contains("Def: 9") { adornments.add(lines: lines(frame)) }
        adornments.add(lines: ["Slots 12/12"])
        XCTAssertEqual(adornments.kinds.count, 4)
        XCTAssertFalse(try XCTUnwrap(Scan(screen: screen, adornments: adornments)).result.exact)
    }
}

/// Replays recordings of the game through the tracker, as the app would see them. The recordings are not
/// in the repository: each is the output of tools/ocr.swift for the frames of a screen recording, in local/.
final class ReplayTests: XCTestCase {
    func names(in recording: String) throws -> [String] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("local/\(recording)/ocr.txt")
        try XCTSkipIf(!FileManager.default.fileExists(atPath: file.path) || Catalog.bundled.items.isEmpty, "no recording")
        let text = try String(contentsOf: file, encoding: .utf8)
        var tracker = Tracker(), all: [String] = [], names: [String] = []
        for line in text.split(separator: "\n") {
            if line.hasPrefix("all: ") { all = lines(String(line.dropFirst(5))) }
            guard line.hasPrefix("band: "), let scan = tracker.read(lines: all, whole: lines(String(line.dropFirst(6)))).scan
            else { continue }
            let name = "\(scan.generatedName) [\(scan.screen.stats["attack"] ?? 0)]"
            if names.last != name { names.append(name) }
        }
        return names
    }

    /// Replays a diagnostics log from the app (local/<folder>/log.txt). A line outside the readable band is
    /// marked "~"; logs from before 2026-12-27 have no marks, and all their lines count as inside it.
    func names(inLog folder: String, from start: String) throws -> [String] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("local/\(folder)/log.txt")
        try XCTSkipIf(!FileManager.default.fileExists(atPath: file.path) || Catalog.bundled.items.isEmpty, "no log")
        var tracker = Tracker(), names: [String] = [], started = false
        for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
            started = started || line.hasPrefix(start)
            guard started, let text = line.range(of: "]: ") else { continue }
            let read = lines(String(line[text.upperBound...]))
            let reading = tracker.read(
                lines: read.map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }, whole: read.filter { !$0.hasPrefix("~") })
            guard let name = reading.lost ? "" : reading.scan?.generatedName, names.last != name else { continue }
            names.append(name)
        }
        return names
    }

    /// Everything the phone has read in the logged runs. Only the raids listed here were started in them. The list of raids
    /// is among it, and the Gauntlet page, which says HOLD TO BATTLE as a started raid does.
    func testOnlyTheStartedRaidsAreCountedInTheLoggedRuns() throws {
        // What was started and what it cost, by run. The phone saved 9 650 for each Dracon (#114).
        let raided = ["diag-2027-01-01a-ge1e8cf9/screen.txt": ["DRACON 650", "DRACON 650", "DRACON 650", "ARIES 2300", "PERSEUS 2300"]]
        let local = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("local")
        let runs = ((try? FileManager.default.contentsOfDirectory(atPath: local.path)) ?? []).filter { $0.hasPrefix("diag-") }.sorted()
        // A later log holds the lines of the ones before it.
        var seen: Set<Substring> = [], lists = 0, battles = 0, events: [String] = [], starts: [String: [String]] = [:]
        for file in runs.flatMap({ ["\($0)/log.txt", "\($0)/screen.txt"] }) {
            guard let text = try? String(contentsOf: local.appendingPathComponent(file), encoding: .utf8) else { continue }
            var reader = RaidReader()
            for line in text.split(separator: "\n") where line.contains(" tick ") && seen.insert(line).inserted {
                guard let colon = line.range(of: "]: ") ?? line.range(of: " ms: ") else { continue }
                let clock = line.prefix { $0 != " " }.split(separator: ":").compactMap { Double($0) }
                guard clock.count == 3 else { continue }
                let read = lines(String(line[colon.upperBound...])).map { $0.hasPrefix("~") ? String($0.dropFirst()) : $0 }
                lists += read.contains { $0.contains("KINGDOM RAIDS") } ? 1 : 0
                battles += read.contains { $0.contains("HOLD TO BATTLE") } ? 1 : 0
                let time = Date(timeIntervalSince1970: clock[0] * 3600 + clock[1] * 60 + clock[2])
                for event in reader.read(read, at: time) {
                    if case .started(let start) = event { starts[file, default: []].append("\(start.raid) \(start.cost)") }
                    if raided[file] == nil { events.append("\(file): \(event.line)") }
                }
            }
        }
        try XCTSkipIf(seen.isEmpty, "no logs")
        print("\(seen.count) logged readings, \(lists) of the list of raids, \(battles) with HOLD TO BATTLE")
        XCTAssertEqual(events, [])
        // A checkout without the run has nothing to compare.
        XCTAssertEqual(starts, raided.filter { runs.contains(String($0.key.prefix { $0 != "/" })) })
    }

    func testAdornedCoatRecordedOn20261227() throws {
        let names = try names(in: "recording-2026-12-27b")
        XCTAssertEqual(names, ["?% Fey Yeti Coat [11]", "161% Fey Yeti Coat [11]"])
        // The loupe gave 82.0 for this coat: (161 + 3) / 2.
    }

    func testLongNameLoggedOn20261227() throws {
        let names = try names(inLog: "diag-2026-12-27e", from: "7:35:50")
        XCTAssertEqual(names,
                       ["?% Arisen Plagued Cuirass Diabolus", "174% Arisen Plagued Cuirass Diabolus"])
    }

    func testItemsLoggedOn20261227() throws {
        let names = try names(inLog: "diag-2026-12-27c", from: "7:19:01")
        XCTAssertEqual(names, [
            "180% Arisen Stone Dagger", "100% Grand Summoner's Robe", "100% Ortanite Armor", "?% Bulwark", "194% Bulwark",
            "200% Ymir Cliffside Cuirass", "173% Ymir Cliffside Cuirass", "?% Fey Yeti Coat", "161% Fey Yeti Coat",
        ])
    }

    func testCelestialWeaponsRecordedOn20261227() throws {
        // Three weapons in turn, with attack in brackets to tell the two lutes apart.
        let names = try names(in: "recording-2026-12-27")
        XCTAssertEqual(names, ["Celestial Lute [1625]", "Celestial Staff [0]", "Celestial Lute [1567]"])
    }
}

final class AmbiguityTests: XCTestCase {
    private let lines = ["Ornate Axe", "Inventory", "Ornate Axe", "Level 10", "STATS", "Att: 317", "DETAILS"]

    /// Base 80 at level 10 showing 317 is 198 % with normal scaling and 176 % with boss scaling.
    func testUnknownScalingWithTwoAnswersIsNotExact() {
        let scan = Scan(lines: lines, catalog: Catalog(items: [CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80], boss: 0)]))
        XCTAssertEqual(scan?.result.exact, false)
        XCTAssertEqual(scan?.result.range, 176...198)
    }

    func testKnownScalingIsExact() {
        let scan = Scan(lines: lines, catalog: Catalog(items: [CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80], boss: 1)]))
        XCTAssertEqual(scan?.result.quality, 176)
        XCTAssertEqual(scan?.result.exact, true)
    }

    func testTwoItemsWithTheSameNameAndDifferentAnswersAreNotExact() {
        let items = [CatalogItem(id: "a", name: "Axe", stats: ["attack": 80], boss: -1),
                     CatalogItem(id: "b", name: "Axe", stats: ["attack": 80], boss: 1)]
        XCTAssertEqual(Scan(lines: lines, catalog: Catalog(items: items))?.result.exact, false)
    }

    /// At level 1 the scaling does not matter, so unknown scaling still gives one answer.
    func testUnknownScalingAtLevelOneIsExact() {
        let lines = ["Ornate Axe", "Inventory", "Ornate Axe", "STATS", "Att: 141", "DETAILS"]
        let scan = Scan(lines: lines, catalog: Catalog(items: [CatalogItem(id: "axe", name: "Axe", stats: ["attack": 80], boss: 0)]))
        XCTAssertEqual(scan?.result.quality, 176)
        XCTAssertEqual(scan?.result.exact, true)
    }
}

final class QualityClassTests: XCTestCase {
    private let catalog = Catalog(items: [CatalogItem(id: "sword", name: "Sword", stats: ["attack": 100], boss: -1)])
    private func scan(_ shown: String, attack: Int) -> Scan? {
        Scan(lines: [shown, "Inventory", shown, "STATS", "Att: \(attack)", "DETAILS"], catalog: catalog)
    }

    func testQualityOutsideTheShownClassIsNotExact() {
        XCTAssertEqual(scan("Famed Sword", attack: 180)?.result.exact, false)
        XCTAssertEqual(scan("Sword", attack: 180)?.result.exact, false)
        XCTAssertEqual(scan("Poor Sword", attack: 100)?.result.exact, false)
        XCTAssertEqual(scan("Ornate Sword", attack: 205)?.result.exact, false)
    }

    func testQualityInsideTheShownClassIsExact() {
        for (shown, attack) in [("Famed Sword", 130), ("Sword", 100), ("Poor Sword", 90), ("Superior Sword", 101),
                                ("Legendary Sword", 169), ("Ornate Sword", 170), ("Ornate Sword", 200)] {
            XCTAssertEqual(scan(shown, attack: attack)?.result, .init(quality: attack, range: attack...attack, exact: true), shown)
        }
    }

    /// A small stat leaves a range; the shown class cuts it down.
    func testShownClassNarrowsTheRange() {
        let catalog = Catalog(items: [CatalogItem(id: "ring", name: "Ring", stats: ["defense": 7], boss: -1)])
        let scan = Scan(lines: ["Famed Ring", "Inventory", "Famed Ring", "STATS", "Def: 10", "DETAILS"], catalog: catalog)
        XCTAssertEqual(scan?.result.range, 129...139)
        XCTAssertEqual(scan?.result.exact, true)
    }
}

final class LevelTests: XCTestCase {
    private let catalog = Catalog(items: [CatalogItem(id: "sword", name: "Sword", stats: ["attack": 175], boss: -1)])
    private func scan(_ shown: String, level: String?, attack: Int) -> Scan? {
        Scan(lines: [shown, "Inventory", shown] + (level.map { [$0] } ?? []) + ["STATS", "Att: \(attack)", "DETAILS"],
             catalog: catalog)
    }
    /// What a Godforged sword at quality 190 shows.
    private let attack = Assessment.stat(base: 175, level: 13, quality: 190, bossScaling: false)

    func testForgedItemIsAssessedAtItsLevel() {
        for level in ["Level 13", "Level 13 Locked"] {
            let result = scan("Godforged Sword", level: level, attack: attack)?.result
            XCTAssertEqual(result?.exact, true, level)
            XCTAssertEqual(result?.range.contains(190), true, level)
        }
    }

    /// An accessory shows no level line, so the forge word alone does not say which level to assess at.
    func testForgedItemWithoutALevelLineIsNotExact() {
        for level in [nil, "Lv 13"] {
            XCTAssertEqual(scan("Godforged Sword", level: level, attack: attack)?.result.exact, false, level ?? "no level line")
        }
    }

    func testUnreadableOrContradictingLevelIsNotExact() {
        XCTAssertEqual(scan("Godforged Sword", level: "Level l3", attack: attack)?.result.exact, false)
        XCTAssertEqual(scan("Godforged Sword", level: "Level 1", attack: attack)?.result.exact, false)
        XCTAssertEqual(scan("Ornate Sword", level: "Level I0", attack: attack)?.result.exact, false)
    }

    /// Ward -10 has grown to 0 at level 10, so a ward of 5 does not belong to the item.
    func testStatThatGrowsToZeroMustReadZero() {
        let base = ["attack": 100, "ward": -10]
        let clean = Assessment.quality(stats: ["attack": 300, "ward": 0], baseStats: base, level: 10, bossScaling: false)
        XCTAssertEqual(clean, .init(quality: 150, range: 150...150, exact: true))
        let adorned = Assessment.quality(stats: ["attack": 300, "ward": 5], baseStats: base, level: 10, bossScaling: false)
        XCTAssertEqual(adorned?.exact, false)
    }

    /// With the level line missing, a level 10 sword reads as level 1 and far above the cap of 200.
    func testOrnateItemWithoutItsLevelLineIsNotExact() {
        let upgraded = Assessment.stat(base: 175, level: 10, quality: 180, bossScaling: false)
        XCTAssertEqual(scan("Ornate Sword", level: nil, attack: upgraded)?.result.exact, false)
        XCTAssertEqual(scan("Ornate Sword", level: "Level 10", attack: upgraded)?.result.exact, true)
    }

    /// The cap of 200 holds for forged items and for celestial weapons too.
    func testQualityAboveTheCapIsNotExactOnForgedAndCelestialItems() {
        let forged = Assessment.stat(base: 175, level: 13, quality: 230, bossScaling: false)
        XCTAssertEqual(scan("Godforged Sword", level: "Level 13", attack: forged)?.result.exact, false)
        let staff = Catalog(items: [CatalogItem(id: "staff", name: "Staff", stats: ["magic": 100], boss: 0, celestial: true)])
        func celestial(_ quality: Int) -> Bool? {
            let magic = Assessment.stat(base: 100, level: 20, quality: quality, bossScaling: false, celestial: true)
            return Scan(lines: ["Staff", "Inventory", "Staff", "Level 20", "STATS", "Mag: \(magic)", "DETAILS"], catalog: staff)?.result.exact
        }
        XCTAssertEqual(celestial(230), false)
        XCTAssertEqual(celestial(200), true)
    }

    func testLevelTheItemCannotHaveIsNotExact() {
        let misread = Assessment.stat(base: 175, level: 18, quality: 190, bossScaling: false)
        XCTAssertEqual(scan("Godforged Sword", level: "Level 18", attack: misread)?.result.exact, false)
    }

    /// The estimate is far off for a small stat on a forged item; the search must still find the quality.
    func testSmallNegativeStatOnForgedItemRecoversItsQuality() {
        for base in [-5, -8, -10, -12] {
            for level in [11, 12, 13] {
                for boss in [false, true] {
                    // Base -12 at level 12 grows to exactly 0: the stat says nothing and is skipped.
                    guard Assessment.stat(base: base, level: level, quality: 100, bossScaling: boss) != 0 else { continue }
                    for quality in stride(from: 70, through: 200, by: 5) {
                        let stat = Assessment.stat(base: base, level: level, quality: quality, bossScaling: boss)
                        let result = Assessment.quality(observed: stat, base: base, level: level, bossScaling: boss)
                        XCTAssertEqual(result?.exact, true, "base \(base) level \(level) boss \(boss) quality \(quality)")
                        XCTAssertEqual(result?.range.contains(quality), true)
                    }
                }
            }
        }
    }
}

final class CelestialTests: XCTestCase {
    /// A celestial weapon at level 20 and quality 100 shows base + 20 increments, with no forge bonus.
    func testCelestialWeaponGetsNoForgeBonus() {
        XCTAssertEqual(Assessment.stat(base: 100, level: 20, quality: 100, bossScaling: false, celestial: true), 300)
        let lines = ["Staff", "Inventory", "Staff", "Level 20", "STATS", "Mag: 300", "DETAILS"]
        let item = CatalogItem(id: "staff", name: "Staff", stats: ["magic": 100], boss: 0, celestial: true)
        let scan = Scan(lines: lines, catalog: Catalog(items: [item]))
        XCTAssertEqual(scan?.result.quality, 100)
        XCTAssertEqual(scan?.result.exact, true)
    }

    func testCatalogReadsTheCelestialFlagAndDefaultsToFalse() throws {
        let json = #"[{"id":"a","name":"A","stats":{"magic":1},"boss":0,"celestial":true},"# +
            #"{"id":"b","name":"B","stats":{"magic":1},"boss":-1}]"#
        let items = try JSONDecoder().decode([CatalogItem].self, from: Data(json.utf8))
        XCTAssertEqual(items.map(\.celestial), [true, false])
    }
}

final class YacoReferenceTests: XCTestCase {
    /// Every row was computed by YACO's own code (tools/yaco_reference.mjs). The port must give the
    /// same stat, and must recover a quality range that holds both the true quality and YACO's answer.
    func testPortMatchesYacoOnEveryReferenceRow() throws {
        struct Table: Decodable { let rows: [[Int]] }
        guard let url = Bundle.module.url(forResource: "yaco_reference", withExtension: "json") else {
            throw XCTSkip("no reference table: run tools/yaco_reference.mjs")
        }
        let rows = try JSONDecoder().decode(Table.self, from: Data(contentsOf: url)).rows
        XCTAssertGreaterThan(rows.count, 3000)
        var mismatches: [String] = []
        for row in rows {
            let (base, level, boss, quality, stat, yaco) = (row[0], row[1], row[2] == 1, row[3], row[4], row[5])
            let celestial = row[6] == 1
            let context = "base \(base) level \(level) boss \(boss) quality \(quality) celestial \(celestial)"
            func value(_ quality: Int) -> Int {
                Assessment.stat(base: base, level: level, quality: quality, bossScaling: boss, celestial: celestial)
            }
            if value(quality) != stat {
                mismatches.append("stat: \(context)")
                continue
            }
            // A stat that has grown to exactly 0 is 0 at every quality and cannot be assessed.
            if value(100) == 0 { continue }
            guard let result = Assessment.quality(
                observed: stat, base: base, level: level, bossScaling: boss, celestial: celestial),
                  result.exact, result.range.contains(quality)
            else { mismatches.append("quality: \(context)"); continue }
            // YACO returns one quality; where its answer reproduces the stat it must lie in our range.
            if value(yaco) == stat, !result.range.contains(yaco) {
                mismatches.append("yaco \(yaco) outside \(result.range): \(context)")
            }
        }
        XCTAssertEqual(mismatches, [])
    }
}

final class NameTemplateTests: XCTestCase {
    func testSampleScanIsExactSoPreviewsShowARealName() {
        XCTAssertTrue(Scan.sample.result.exact)
        XCTAssertEqual(Scan.sample.generatedName, "190% Arisen Qatvanga")
    }

    func testVariables() {
        let scan = Scan.sample
        XCTAssertEqual(NameTemplate.render("{name} {quality}%", scan: scan), "Angelic Arisen Qatvanga 190%")
        XCTAssertEqual(NameTemplate.render("{quality}% {base}", scan: scan), "190% Arisen Qatvanga")
        XCTAssertEqual(NameTemplate.render("{rarity} L{level} M{mag} W{ward}", scan: scan), "Ornate L10 M1245 W107")
    }

    func testMissingStatLeavesNoGapAndUnknownVariableStays() {
        XCTAssertEqual(NameTemplate.render("{quality}% {att} {name} {nope}", scan: .sample), "190% Angelic Arisen Qatvanga {nope}")
    }

    func testEveryListedVariableAndPresetRenders() {
        for (variable, _) in NameTemplate.variables {
            XCTAssertFalse(NameTemplate.render("{\(variable)}", scan: .sample).contains("{"), variable)
        }
        for preset in NameTemplate.presets {
            XCTAssertFalse(NameTemplate.render(preset, scan: .sample).contains("{"), preset)
        }
    }

    func testElementIsLeftOutUnlessAskedFor() {
        XCTAssertEqual(NameTemplate.render("{quality}% {element} {base}|{name}|{element}", scan: .sample),
                       "190% Angelic Arisen Qatvanga|Angelic Arisen Qatvanga|Angelic")
    }

    func testRangeAndUnknownQuality() throws {
        let catalog = Catalog(items: [CatalogItem(id: "ring", name: "Ring", stats: ["defense": 7], boss: -1)])
        let small = try XCTUnwrap(Scan(lines: ["Ornate Ring", "Inventory", "Ornate Ring", "STATS", "Def: 14 (+5)", "DETAILS"], catalog: catalog))
        XCTAssertEqual(NameTemplate.render("{quality}% {name}", scan: small), "186% Ring")
        XCTAssertEqual(NameTemplate.render("{quality.range} {quality.max} {rating}", scan: small), "186–200 200 93.0")
        // "Natural" is the prefix of an earthen item, like "Fey" or "Angelic": in {name}, not in {base}.
        // A quality word with one misread letter is still the quality word.
        let natural = try XCTUnwrap(Scan(lines: ["Demontorged Natural Ring", "Inventory", "Demontorged Natural Ring", "Level 10", "STATS", "Def: 26 (+5)", "DETAILS"], catalog: catalog))
        XCTAssertEqual(natural.screen.displayName, "Demonforged Natural Ring")
        XCTAssertEqual(NameTemplate.render("{name}|{base}", scan: natural), "Natural Ring|Ring")
        let adorned = try XCTUnwrap(Scan(lines: ["Ornate Ring", "Inventory", "Ornate Ring", "STATS", "Def: 14 (+5) Att: 50", "DETAILS"], catalog: catalog))
        XCTAssertEqual(NameTemplate.render("{quality}% {name}", scan: adorned), "?% Ring")
    }
}

final class QualityChoiceTests: XCTestCase {
    private let catalog = Catalog(items: [CatalogItem(id: "one", name: "Ring", stats: ["defense": 100], boss: -1),
                                          CatalogItem(id: "two", name: "Band", stats: ["defense": 50], boss: -1),
                                          CatalogItem(id: "three", name: "Loop", stats: ["defense": 34], boss: -1)])

    /// The quality word lets the stats give another quality than 100.
    private func scan(_ name: String, def: Int) throws -> Scan {
        try XCTUnwrap(Scan(lines: [name, "Inventory", name, "Level 1", "STATS", "Def: \(def) (+5)", "DETAILS"], catalog: catalog))
    }

    func testQualityFollowsTheChoice() throws {
        // lowest, middle, highest, range
        for (name, def, expected) in [("Legendary Ring", 150, ["150", "150", "150", "150"]), ("Ornate Band", 93, ["185", "185", "186", "185–186"]),
                                      ("Poor Loop", 32, ["92", "93", "94", "92–94"])] {
            let scan = try scan(name, def: def)
            XCTAssertEqual(QualityChoice.allCases.map { NameTemplate.render("{quality}", scan: scan, quality: $0) }, expected, name)
        }
    }

    func testARatingLeavesNothingToChoose() throws {
        // The stats alone allow 185 and 186; the rating says 186, which is not the lowest.
        let rated = try XCTUnwrap(Scan(lines: ["Ornate Band", "Inventory", "Ornate Band", "Level 1", "Rating: 93.0/100", "STATS", "Def: 93 (+5)", "DETAILS"], catalog: catalog))
        XCTAssertEqual(Set(QualityChoice.allCases.map { NameTemplate.render("{quality}", scan: rated, quality: $0) }), ["186"])
    }

    func testTheOtherBlocksStay() throws {
        let scan = try scan("Poor Loop", def: 32)
        XCTAssertEqual(NameTemplate.render("{quality.max} {quality.range} {forged}", scan: scan, quality: .highest), "94 92–94 92")
    }
}
