import XCTest
@testable import GogglesCore

/// The game's toast over the header, "Renamed: …", hides the name and "Inventory" above the item's picture.
/// The lines are a phone's of 2026-12-30.
final class ToastTests: XCTestCase {
    private func screen(_ text: String) -> ItemScreen? { ItemScreen(lines: text.components(separatedBy: " | ")) }

    private let boots = "* 9 | Exotic boots made of guivre skin. | STATS | Def: 92 (-933) | Res: 92 (-933) | Crit: 0% (- 4) | DRAGON | Dex: 20 (-112) | DETAILS | Equip place Legs"

    func testAnItemUnderTheRenamedToastIsReadAsTheSameItemAsWithoutIt() throws {
        let clean = try XCTUnwrap(screen("Poor Viper Mage's Boots | Inventory | Poor Viper Mage's Boots | \(boots)"))
        for top in ["Renamed: Superior Crooked Shotel", "45 829 3 Renamed: Superior Crooked Shotel", "• | 29 | Renamed: Superior Crooked Shotel",
                    "Renamed: Superior Crooked Shotel | 0•0•00000", "Renamed: Superior Crooked Shotel | Inventory", "Equipped: Superior Crooked Shotel"] {
            XCTAssertEqual(screen("\(top) | Poor Viper Mage's Boots | \(boots)"), clean, top)
        }
    }

    func testSaysForTheLogWhatLayOverAnItem() {
        func cover(_ top: String) -> String? {
            ItemScreen.cover(of: "\(top) | Poor Viper Mage's Boots | \(boots)".components(separatedBy: " | "),
                             notices: [(title: "91% Crystal Eye", body: "Poor Crystal Eye, level 1.")])
        }
        XCTAssertEqual(cover("Renamed: Superior Crooked Shotel"), "the game's toast")
        XCTAssertEqual(cover("91% Crystal Eye | nu | Poor Crystal Eye, level 1."), "the app's own notice")
        XCTAssertNil(cover("Poor Viper Mage's Boots | Inventory"))
    }

    func testTheNameIsTheLineUnderTheToastAndNotTheOneInIt() throws {
        let read = try XCTUnwrap(screen("Renamed: Ornate Arisen Sea Axe | Famed Annwn Rapier | * 9 | Sparring sword of Gwyn | STATS | Att: 268 (-20) | DETAILS"))
        XCTAssertEqual(read.displayName, "Famed Annwn Rapier")
        XCTAssertFalse(ItemScreen.isHeadless(["Renamed: Ornate Arisen Sea Axe", "Famed Annwn Rapier", "STATS", "Att: 268", "DETAILS"]))
    }

    func testAListOrAScrolledPageUnderTheToastIsNoItem() {
        // The inventory's list, which has no Stats box.
        XCTAssertNil(screen("Renamed: Ornate Arisen Sea Axe | Search... | Inventory | Runeshop | Weapons | Famed Annwn Rapier"))
        // A page scrolled past its name: what stands under the toast is no item's name.
        for first in ["Sparring sword of Gwyn, the former King of Annwn.", "follower or some equipment.", "Att: 268 (-20)"] {
            XCTAssertNil(screen("Renamed: Ornate Arisen Sea Axe | \(first) | STATS | Att: 268 (-20) | DETAILS"), first)
        }
        // Not the game's toast: the name above "Inventory" is still asked for.
        XCTAssertNil(screen("Wishlists: Verse 4 | Poor Viper Mage's Boots | \(boots)"))
        // The loupe's result and the rename dialog are left unread, as before.
        XCTAssertNil(screen("Used: Appraiser's Loupe | Poor Viper Mage's Boots | You have found... | \(boots)"))
    }
}
