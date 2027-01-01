import XCTest
@testable import GogglesCore

/// The notice about an item is put together from parts: in every form it takes, each part is a sentence of its own.
final class NoticeSentenceTests: XCTestCase {
    private func lists(_ count: Int) -> [Wishlist] {
        // A name that ends with a stop, a stat wanted low and wanted adornments: every kind of line.
        let names = ["Verse v.2.", "Low Test Def ", "Slot Trial"]
        return (0..<count).map { at in
            var list = Wishlist(format: 1, name: names[at], entries: [])
            list.entries = [.init(slot: "weapon", item: "lute", name: "Lute", adornments: at == 0 ? [
                .init(name: "Steady Hands of Selene", count: 2), .init(name: "Crimson Pinion", count: 8)] : nil)]
            list.statPriority = at == 1 || count == 1 ? ["defense:low"] : nil
            return list
        }
    }

    private let wearing = Adornments.Wearing(worn: [.init(name: "Steady Hands of Selene", quality: "ornate", count: 2)], pieces: [
        .init(name: "Steady Hands of Selene", quality: "ornate", percent: 187...187, count: 2),
        .init(name: "Arms of Selene", quality: "ornate", percent: 181...184)], unread: 1)

    func testEveryFormIsMadeOfWholeSentences() {
        // Without a stop as an item's name and level come, with one as the longer texts do, in both languages.
        let details = ["", "Godforged Bulwark, level 13", "Level 20. Celestial-vapen har ingen kvalitet.",
                       "The adornments were read. The stats give 243%, more than any item has, so it is adorned. A row may have been missed: scroll through them again, slowly."]
        var forms = 0
        for count in [0, 1, 3] {
            for detail in details {
                for qualities in [false, true] {
                    for limit in [220, 10_000] {
                        let lists = lists(count)
                        let told = lists.marked(.init(title: "Lute", detail: detail), item: "lute", mark: "🥳",
                                                wearing: wearing, qualities: qualities, limit: limit)
                        let text = told.notice.detail, form = "\(count) lists, \(qualities), \(limit): \(text)"
                        forms += 1
                        XCTAssertLessThanOrEqual(text.count, limit, form)
                        XCTAssertTrue(text.isEmpty || text.hasSuffix("."), form)
                        for two in ["..", ". .", "  ", " ."] { XCTAssertFalse(text.contains(two), form) }
                        if !detail.isEmpty { XCTAssertTrue(text.contains(detail.hasSuffix(".") ? detail : detail + "."), form) }
                        // A line starts the text or follows a stop.
                        let lines = lists.itemLines(item: "lute", wearing: wearing).flatMap(\.lines) + wearing.qualityLines
                        for line in lines {
                            XCTAssertTrue(line.hasSuffix("."), line)
                            guard let at = text.range(of: line) else { continue }
                            let before = text[..<at.lowerBound]
                            XCTAssertTrue(before.isEmpty || before.hasSuffix(". "), form)
                        }
                    }
                }
            }
        }
        XCTAssertEqual(forms, 48)
    }

    func testAListNameOfAHundredCharactersKeepsTheNoticeWithinTheBanner() {
        let name = String(repeating: "Prov ", count: 20)
        for count in [1, 3] {
            for detail in ["", "The adornments were read. The stats give 243%, more than any item has, so it is adorned. A row may have been missed: scroll through them again, slowly."] {
                var lists = lists(count)
                lists[0].name = name
                let told = lists.marked(.init(title: "Lute", detail: detail), item: "lute", mark: "🥳", wearing: wearing, qualities: true)
                XCTAssertLessThanOrEqual(told.notice.detail.count, 220, told.notice.detail)
                XCTAssertTrue(told.notice.detail.contains("Prov Prov"), told.notice.detail)
                XCTAssertTrue(detail.isEmpty || told.notice.detail.contains(detail) && told.notice.detail.contains("…"), told.notice.detail)
            }
        }
    }

    /// `swift test` has no string catalog, so the Swedish of the parts is held against the English here.
    func testTheSwedishPartsStopWhereTheEnglishDo() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("App/Localizable.xcstrings"))
        let strings = try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any])
        let keys = [
            "Wishlist: %@. %@", "Wishlists: %@. %@", "%@ and 1 more list", "%@ and %lld more lists", "%lld more in the app.",
            "%@: low %@.", "On the item in lower quality: %@.", "%lld of %lld %@.", "%lld of %lld %@, %lld missing.", "At least %lld of %lld %@.",
            "%lld of %lld %@ on this piece, for the whole armor.", "%lld adornments were not read.", "%@, level %@",
            "Level %@. Celestial weapons have no quality.", ", from the game's rating", ", from the game's rating. The stats give another quality.",
            "The adornments were read. %@ A row may have been missed: scroll through them again, slowly.",
            "%@ Scroll slowly down to Slots under DETAILS.", "%@ If it is adorned, scroll slowly down to Slots under DETAILS.",
            "The stats give %@, more than any item has, so it is adorned.", "The quality is not certain (found %@).", "No single quality fits (%@).",
        ]
        for key in keys {
            let entry = (strings[key] as? [String: Any])?["localizations"] as? [String: Any]
            let swedish = try XCTUnwrap(((entry?["sv"] as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String, key)
            XCTAssertEqual(swedish.hasSuffix("."), key.hasSuffix("."), key)
            XCTAssertFalse(swedish.contains("..") || swedish.contains("  "), key)
        }
    }
}
