import XCTest
@testable import GogglesCore

/// Which frames are of the page of the item that is held, for the signal at its stops.
final class ScrolledItemTests: XCTestCase {
    private let top = ["Godforged Bulwark", "Inventory", "Godforged Bulwark", "Level 13", "STATS", "Def: 1 202 (+765) Res: 1 202 (+765) Ward: 42% (+38)", "ADORNMENTS"]

    func testThePageIsKnownAllTheWayDownAndAnotherIsNot() {
        let frames: [([String], Bool)] = [
            (["Achievements", "Gladiator VIII", "Defeat 25 000 players"], false),
            (top, true),
            (["Legendary Manticore Eye", "HP: 6 Mana: 6 Att: 5 Mag: 5 Def: 5 Res: 5 Ward: 2%"], true),
            (["DETAILS", "Slots 6/6", "Max: 6"], true),
            (["Achievements", "Gladiator VIII", "Defeat 25 000 players"], false),
        ]
        var tracker = Tracker()
        for (number, (lines, onPage)) in frames.enumerated() {
            XCTAssertEqual(tracker.read(lines: lines, whole: lines).onPage, onPage, "frame \(number)")
        }
    }
}
