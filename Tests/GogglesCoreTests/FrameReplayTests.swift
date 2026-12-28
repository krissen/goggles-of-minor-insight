import Foundation
import XCTest
@testable import GogglesCore

/// Shows what the app reads from a row of frames, one line per frame:
///
///     swift tools/ocr.swift local/stills/*.png > local/stills.txt
///     GOGGLES_FRAMES=local/stills.txt swift test --filter FrameReplayTests
final class FrameReplayTests: XCTestCase {
    func testReplayOfReadFrames() throws {
        let path = ProcessInfo.processInfo.environment["GOGGLES_FRAMES"]
        try XCTSkipIf(path == nil, "set GOGGLES_FRAMES to a file written by tools/ocr.swift")
        var tracker = Tracker()
        for frame in try String(contentsOf: URL(fileURLWithPath: path!), encoding: .utf8).components(separatedBy: "== ").dropFirst() {
            var lines: [String] = [], whole: [String] = []
            for row in frame.split(separator: "\n") {
                let parts = row.components(separatedBy: "  ")
                guard parts.count > 1, let y = Double(parts[0]) else { continue }
                lines.append(parts.dropFirst().joined(separator: "  "))
                if Adornments.readable.contains(y) { whole.append(lines[lines.count - 1]) }
            }
            let reading = tracker.read(lines: lines, whole: whole)
            let held = tracker.held.map {
                "\($0.displayName), level \($0.level), \(tracker.adornments.kinds.count) kinds, slots \(tracker.adornments.used.map(String.init) ?? "unread")\(tracker.adornments.gap ? ", gap" : "")\(tracker.adornments.wearing(sum: nil).map { on in ", on: " + on.worn.map { "\($0.count) \($0.quality ?? "") \($0.name)" }.joined(separator: ", ") + ", \(on.unread) unread" } ?? "")"
            }
            print("\((frame.prefix { $0 != "\n" } as Substring).split(separator: "/").last ?? ""): \(held ?? "no item")\(reading.scan.map { " -> \($0.generatedName)" } ?? "")")
        }
    }
}
