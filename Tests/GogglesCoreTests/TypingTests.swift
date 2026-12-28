import XCTest
@testable import GogglesCore

final class TypingTests: XCTestCase {
    func testOnlyWholeWordsAreCorrected() {
        XCTAssertEqual(Typing.wordToCorrect(before: "teh"), "teh")
        XCTAssertEqual(Typing.wordToCorrect(before: "so (teh"), "teh")
        XCTAssertNil(Typing.wordToCorrect(before: "you've"))
        XCTAssertNil(Typing.wordToCorrect(before: "2nd"))
        XCTAssertNil(Typing.wordToCorrect(before: "orna.guide"))
        XCTAssertNil(Typing.wordToCorrect(before: "well-known"))
    }

    func testNamesAndGameWordsAreLeftAlone() {
        XCTAssertNil(Typing.wordToCorrect(before: "a Qatvanga"))
        XCTAssertNil(Typing.wordToCorrect(before: "HP"))
        XCTAssertNil(Typing.wordToCorrect(before: "a"))
        // The first word of a search field starts a sentence, so only the game's own words protect it.
        XCTAssertEqual(Typing.wordToCorrect(before: "Aaru"), "Aaru")
        XCTAssertNil(Typing.wordToCorrect(before: "Aaru", known: ["aaru"]))
        XCTAssertNil(Typing.wordToCorrect(before: "an aaru", known: ["aaru"]))
    }

    func testClearingGoesToTheEndAndThenDeletes() {
        XCTAssertTrue(Typing.clearStep(before: "ab", after: "cde") == (3, 0))
        XCTAssertTrue(Typing.clearStep(before: "ab", after: nil) == (0, 2))
        XCTAssertTrue(Typing.clearStep(before: nil, after: "") == (1, 1))
    }

    func testARestingFingerDoesNotChoose() {
        XCTAssertFalse(Typing.hasSlid(from: 100, to: 109))
        XCTAssertTrue(Typing.hasSlid(from: 100, to: 90))
    }

    func testAStillFingerTypesTheKeyItPressed() {
        // Every key position on the widths of the phones, with as many places as the longest list has.
        for width in [375.0, 393, 402, 440] {
            for places in 2...9 {
                for x in stride(from: 10.0, through: width - 10, by: 3) {
                    let row = Typing.row(overKeyAt: x, places: places, placeWidth: 36, within: width)
                    XCTAssertEqual(min(max(Int((x - row.minX) / 36), 0), places - 1), row.own)
                    XCTAssertGreaterThanOrEqual(row.minX, min(2, width - Double(places) * 36 - 2))
                }
            }
        }
    }

    func testKeysTypeAtTheTouchStaysOnOnlyWhereTheAppWasUsed() {
        XCTAssertFalse(Typing.typesOnTouch(stored: nil, usedBefore: false))
        XCTAssertTrue(Typing.typesOnTouch(stored: nil, usedBefore: true))
        XCTAssertFalse(Typing.typesOnTouch(stored: "off", usedBefore: true))
        XCTAssertTrue(Typing.typesOnTouch(stored: "on", usedBefore: false))
    }
}
