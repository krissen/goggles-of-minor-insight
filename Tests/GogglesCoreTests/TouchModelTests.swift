import XCTest
@testable import GogglesCore

final class TouchModelTests: XCTestCase {
    private let keys = ["a": TouchModel.Key(x: 0, y: 0, width: 30, height: 40), "z": TouchModel.Key(x: 0, y: 50, width: 30, height: 40)]

    func testTouchesThatLandLowAreGivenTheKeyAbove() {
        // Every touch lands 27 points below the key it aims at: without a correction the ones aimed at "a" give "z".
        let touches = (0..<10).flatMap { _ in [TouchModel.Touch(aimed: "a", x: 0, y: 27), TouchModel.Touch(aimed: "z", x: 0, y: 77)] }
        XCTAssertEqual(TouchModel.wrong(touches, keys: keys, offsets: [:]), 10)
        let fitted = TouchModel.fit(touches, keys: keys)
        XCTAssertEqual(fitted[TouchModel.every], TouchModel.Offset(dx: 0, dy: 27))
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
}
