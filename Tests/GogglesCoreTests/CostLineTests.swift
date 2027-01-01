import XCTest
@testable import GogglesCore

final class CostLineTests: XCTestCase {
    /// Boxes as tools/measure_cost.swift gave them, in heights of "Costs:" from its right edge.
    func testADigitWhereTheCoinStandsIsTheCoin() {
        let size = CGSize(width: 1206, height: 2622), label = CGRect(x: 0.2, y: 0.5, width: 0.1, height: 0.018)
        func isCoin(_ left: Double, _ right: Double) -> Bool {
            let unit = label.height * size.height / size.width
            let digit = CGRect(x: label.maxX + left * unit, y: label.minY, width: (right - left) * unit, height: label.height)
            return CostLine.isCoin(digit, after: label, size: size)
        }
        XCTAssertTrue(isCoin(0.09, 1.35)) // 9 1 300
        XCTAssertTrue(isCoin(0.44, 1.54)) // 4 10 300
        XCTAssertFalse(isCoin(0.09, 2.2)) // 1 300, the coin not read and its place taken into the digit's box
        XCTAssertFalse(isCoin(0.35, 1.81)) // 3 300, the same
        XCTAssertFalse(isCoin(0.84, 1.69)) // 2 300, the coin not read
    }
}
