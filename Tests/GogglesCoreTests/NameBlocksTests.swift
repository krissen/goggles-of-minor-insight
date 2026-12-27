import XCTest
@testable import GogglesCore

final class NameBlocksTests: XCTestCase {
    func testTemplateSurvivesTheBlocks() {
        XCTAssertTrue(NameTemplate.fits(String(repeating: "a", count: 64)))
        XCTAssertFalse(NameTemplate.fits(String(repeating: "a", count: 65)))
        // An emoji is two units, so 32 fit and 33 do not.
        XCTAssertTrue(NameTemplate.fits(String(repeating: "\u{1F44D}", count: 32)))
        XCTAssertFalse(NameTemplate.fits(String(repeating: "\u{1F44D}", count: 33)))
        for template in NameTemplate.presets + ["", "  {base}  ", "{nope} {quality}%{", "{{base}}", "my {base}, {quality.range}%"] {
            XCTAssertEqual(NameBlocks(template).template, template)
        }
    }

    func testKinds() {
        let blocks = NameBlocks("{quality}% {nope}x{base}").blocks
        XCTAssertEqual(blocks.map(\.text), ["{quality}", "%", " ", "{nope}x", "{base}"])
        XCTAssertEqual(blocks.map(\.kind), [.variable, .text, .space, .text, .variable])
    }

    func testAddMoveAndRemove() {
        var name = NameBlocks("{quality}% {base}")
        name.add(" ", as: .space)
        name.add("{element}", as: .variable)
        XCTAssertEqual(name.template, "{quality}% {base} {element}")
        name.move(fromOffsets: [4, 5], toOffset: 3)
        XCTAssertEqual(name.template, "{quality}%  {element}{base}")
        name.move(fromOffsets: [0], toOffset: 2)
        XCTAssertEqual(name.template, "%{quality}  {element}{base}")
        name.remove(atOffsets: [0, 2])
        XCTAssertEqual(name.template, "{quality} {element}{base}")
        XCTAssertEqual(Set(name.blocks.map(\.id)).count, name.blocks.count)
    }
}
