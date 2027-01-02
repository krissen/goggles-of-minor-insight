import XCTest
@testable import GogglesCore

/// A whole page of the game in one picture, as a phone that takes scrolling screenshots makes it. Names are invented.
final class WholePageTests: XCTestCase {
    /// A War page four times as wide as it is tall, with places in parts of its height as Vision gives them.
    private func war() -> [War.Row] {
        let width = 1000, height = 5000
        func row(_ x: Double, _ y: Double, _ text: String, light: Double = 0.9) -> War.Row { (x: x, y: y / Double(height), light: light, text: text) }
        var rows = [row(0.22, 300, "KINGDOM WAR"), row(0.27, 570, "Our Hall"), row(0.75, 570, "Their Hall"), row(0.5, 900, "DEFEAT"),
                    row(0.28, 1180, "Attack"), row(0.72, 1180, "Defense"), row(0.19, 1300, "Our Hall")]
        let pairs = [("Alder", "Birchwood"), ("Cedarling", "Dogwood"), ("Elderberry", "Firwood"), ("Gorsewood", "Hawthorn"),
                     ("Ivywood", "Juniper"), ("Larchwood", "Maplewood")]
        for (at, pair) in pairs.enumerated() {
            let y = 1450 + Double(at) * 520
            rows += [row(0.2, y, pair.0), row(0.75, y, pair.1, light: 0.2), row(0.2, y + 29, "Level 250 Deity Ursa"),
                     row(0.75, y + 29, "Level 250 Deity Ara"), row(0.2, y + 55, "Ascension Level 40"), row(0.75, y + 55, "Ascension Level 42"),
                     row(0.5, y + 40, "REPLAY")]
        }
        return War.page(rows, width: width, height: height)
    }

    func testAWholeWarPageInOnePictureIsReadPairByPair() {
        var war = War()
        XCTAssertEqual(war.read(self.war()), 6)
        XCTAssertEqual(war.battles.map(\.attacker), ["Alder", "Cedarling", "Elderberry", "Gorsewood", "Ivywood", "Larchwood"])
        XCTAssertEqual(war.battles.map(\.winner), Array(repeating: .attacker, count: 6))
        XCTAssertEqual([war.ours, war.theirs, war.outcome], ["Our Hall", "Their Hall", "DEFEAT"])
    }

    func testAPhonesScreenIsLeftAsItIs() {
        XCTAssertEqual(War.screens(width: 1206, height: 2622), 1)
        XCTAssertEqual(War.screens(width: 1290, height: 2796), 1)
        XCTAssertEqual(War.screens(width: 750, height: 1334), 1)
    }

    func testALevelLineIsNeverAPlayerAndASavedOneGoes() {
        var war = War(of: [War.Battle(attacker: "Alder", defender: "Birchwood"), War.Battle(attacker: "Ascension Level 40", defender: "Ascension Level 42")])
        XCTAssertEqual(war.dropMisread(), 1)
        XCTAssertEqual(war.battles.map(\.attacker), ["Alder"])
    }

    func testAWholeRecordInOnePicturePairsEachValueWithItsOwnLabel() {
        func rows(_ y: Double, _ label: String, _ value: String) -> [(left: Double, right: Double, y: Double, text: String)] {
            [(0.05, 0.4, y / 5000, label), (0.8, 0.95, y / 5000, value)]
        }
        let heading = [(left: 0.05, right: 0.4, y: 200.0 / 5000, text: "GENERAL")]
        let screen = PlayerScreen(rows: heading + rows(1000, "Battles won", "12") + rows(1048, "Battles lost", "3"), screens: 5000 / (1000 * 2622.0 / 1206))
        XCTAssertEqual(screen.stats, ["Battles won": "12", "Battles lost": "3"])
    }
}
