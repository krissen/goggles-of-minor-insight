import XCTest
@testable import GogglesCore

final class TouchModelTests: XCTestCase {
    private let keys = ["a": TouchModel.Key(x: 0, y: 0, width: 30, height: 40), "z": TouchModel.Key(x: 0, y: 50, width: 30, height: 40)]

    func testTouchesThatLandLowAreGivenTheKeyAbove() {
        // Every touch lands 27 points below the key it aims at: without a correction the ones aimed at "a" give "z".
        let touches = (0..<10).flatMap { _ in [TouchModel.Touch(aimed: "a", x: 0, y: 27), TouchModel.Touch(aimed: "z", x: 0, y: 77)] }
        XCTAssertEqual(TouchModel.wrong(touches, keys: keys, offsets: [:]), 10)
        let fitted = TouchModel.fit(touches, keys: keys)
        // The mean stops at half a key's height.
        XCTAssertEqual(fitted[TouchModel.every], TouchModel.Offset(dx: 0, dy: 20))
        XCTAssertEqual(TouchModel.wrong(touches, keys: keys, offsets: fitted), 0)
        XCTAssertEqual(TouchModel.wrongCrossChecked(touches, keys: keys), 0)
    }

    func testAKeyWithFewTouchesLeansOnTheOthers() {
        let touches = (0..<20).map { _ in TouchModel.Touch(aimed: "a", x: 0, y: 0) } + [TouchModel.Touch(aimed: "z", x: 12, y: 50)]
        let fitted = TouchModel.fit(touches, keys: keys)
        // One touch 12 to the right, against the weight of five at the mean of all (12 / 21): far less than 12.
        XCTAssertEqual(fitted["z"]!.dx, (12 + 5 * 12.0 / 21) / 6, accuracy: 0.001)
        XCTAssertTrue(TouchModel.fit([], keys: keys).isEmpty)
    }

    func testOverlappingKeysGoToTheNearerCentre() {
        let keys = ["a": TouchModel.Key(x: 20, y: 20, width: 30, height: 40), "s": TouchModel.Key(x: 56, y: 20, width: 30, height: 40)]
        let offsets = ["a": TouchModel.Offset(dx: 10, dy: 0), "s": TouchModel.Offset(dx: -6, dy: 0)]
        // Both moved keys cover x 35...45; the touch at 43 is nearer the centre of s (50) than of a (30).
        XCTAssertEqual(TouchModel.key(atX: 43, y: 20, keys: keys, offsets: offsets), "s")
        XCTAssertEqual(TouchModel.key(atX: 37, y: 20, keys: keys, offsets: offsets), "a")
    }

    func testATouchFarFromTheOthersIsLeftOut() {
        let near = (0..<6).map { TouchModel.Touch(aimed: "a", x: Double($0), y: 0) }
        let stray = TouchModel.Touch(aimed: "a", x: 2, y: 30)
        // With three touches or fewer none can be called the odd one.
        let few = [near[0], near[1], TouchModel.Touch(aimed: "z", x: 0, y: 90), stray]
        XCTAssertEqual(TouchModel.withoutStrays(near + [stray]), near)
        XCTAssertEqual(TouchModel.withoutStrays(few), few)
        XCTAssertEqual(TouchModel.fit(near + [stray], keys: keys), TouchModel.fit(near, keys: keys))
    }

    func testEachTextUsesEveryLetterOfItsKeyboard() {
        // The letters of the layouts in Shared, which the package does not build.
        let english = "abcdefghijklmnopqrstuvwxyz"
        for (language, extra) in [("en", ""), ("sv", "åäö"), ("fi", "åäö"), ("nb", "åæø"), ("da", "åæø"), ("de", "äöü")] {
            XCTAssertEqual(Set(CalibrationText.text(for: language)), Set(english + extra + " "), language)
        }
    }

    func testAStrayTouchCannotMoveAKeyFar() {
        let keys = ["a": TouchModel.Key(x: 20, y: 20, width: 30, height: 40)]
        let fitted = TouchModel.fit([.init(aimed: "a", x: 120, y: 20)], keys: keys, weight: 0)
        XCTAssertEqual(fitted["a"], TouchModel.Offset(dx: 15, dy: 0))
        XCTAssertEqual(fitted[TouchModel.every], TouchModel.Offset(dx: 15, dy: 0))
    }

    func testRemovingTheTouchesFileLeavesTheOthers() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for name in [TouchModel.touchesFile, "log.txt"] { try Data().write(to: directory.appendingPathComponent(name)) }
        TouchModel.removeTouchesFile(in: directory)
        TouchModel.removeTouchesFile(in: directory)  // none left to remove
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["log.txt"])
    }
}
