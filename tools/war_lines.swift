// Says what the app makes of pictures of the Kingdom War page: the frame lines found (War.lines), the pairs
// read from each picture by itself, how far under the lowest pair each line is, in shares of the height, and
// the notices a capture would give. A folder stands for the pictures in it, in the order of their names, and
// each argument is one capture. The app's own code is compiled in:
//
//   swiftc -O Sources/GogglesCore/War.swift tools/war_lines.swift -parse-as-library -o local/war_lines
//   local/war_lines local/war/shots local/war/ongoing
//
// PAIRS=1 in the environment adds each picture's pairs, with their winners, and text lines with their lightness.
// Each argument ends with what a capture of its pictures would have saved.
// Frames of a recording: ffmpeg -i recording.mp4 -vf fps=4 -q:v 2 local/war/ongoing/%03d.jpg
//
// One row per picture: heading (H), number of "VS" read, tabs, "YOUR MATCH" (M), pairs, the lowest pair's
// height and left name, each line's height and in brackets its distance under that pair. A "NOTICE" row follows
// the picture that brought one, with the war it was read into. A list has been read to its end where the
// bracket is between +0.04 and +0.08.

import CoreImage
import Foundation
import Vision

@main struct WarLines {
    static let context = CIContext()

    static func grey(_ image: CIImage, _ rect: CGRect) -> [UInt8] {
        var grey = [UInt8](repeating: 0, count: Int(rect.width) * Int(rect.height))
        context.render(image, toBitmap: &grey, rowBytes: Int(rect.width), bounds: rect, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
        return grey
    }

    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let files = FileManager.default
        // -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }) {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print("usage: war_lines FOLDER|PICTURE...   (built as the head of tools/war_lines.swift says)")
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        for argument in CommandLine.arguments.dropFirst() {
            // Each argument is replayed as one capture, so that the notices it would give are said as well.
            var (log, teller) = (WarLog(), WarTeller())
            let paths = (try? files.contentsOfDirectory(atPath: argument))?.sorted().filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".png") }.map { "\(argument)/\($0)" } ?? [argument]
            for (index, path) in paths.enumerated() {
                guard let image = CIImage(contentsOf: URL(fileURLWithPath: path)) else { print("\(path): not an image"); continue }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                do { try VNImageRequestHandler(ciImage: image).perform([request]) } catch { print("\(path): text not read: \(error)"); continue }
                let extent = image.extent
                let rows: [War.Row] = (request.results ?? []).compactMap { result -> War.Row? in
                    guard let text = result.topCandidates(1).first?.string else { return nil }
                    let box = result.boundingBox
                    let rect = CGRect(x: box.minX * extent.width, y: box.minY * extent.height, width: box.width * extent.width, height: box.height * extent.height).integral.intersection(extent)
                    let top = grey(image, rect).sorted().suffix(max(Int(rect.width * rect.height) / 10, 1))
                    return (x: box.midX, y: 1 - box.midY, light: Double(top.reduce(0) { $0 + Int($1) }) / Double(top.count) / 255, text: text)
                }
                var war = War()
                let pairs = war.read(rows)
                let low = war.battles.compactMap { battle in rows.last { $0.text == battle.attacker } }.max { $0.y < $1.y }
                let lowest = low?.y
                let lines = War.lines(in: grey(image, extent), width: Int(extent.width), height: Int(extent.height))
                let marks = [rows.contains { War.isHeading($0.text) } ? "H" : "-",
                             "VS\(rows.filter { $0.text == "VS" }.count)",
                             rows.first { $0.text == "Attack" || $0.text == "Defense" }.map { String(format: "tabs=%.3f", $0.y) } ?? "tabs=-",
                             rows.contains { $0.text == "YOUR MATCH" } ? "M" : "-",
                             "pairs=\(pairs)", low.map { String(format: "low=%.3f", $0.y) + "(\($0.text))" } ?? "low=-"]
                let found = lines.map { line in String(format: "%.3f", line) + (lowest.map { String(format: "[%+.3f]", line - $0) } ?? "") }
                print("\(path) \(marks.joined(separator: " ")) lines: \(found.joined(separator: " "))")
                // PAIRS=1: each pair with the lines about it, to see why one is taken or left.
                if ProcessInfo.processInfo.environment["PAIRS"] != nil {
                    for battle in war.battles { print("  PAIR \(battle.attacker) | \(battle.defender) winner=\(battle.winner.map { "\($0)" } ?? "-") fought=\(battle.fought)") }
                    for row in rows.sorted(by: { $0.y < $1.y }) { print(String(format: "  ROW %.3f %.3f %.2f ", row.y, row.x, row.light) + row.text) }
                }
                // As in the app: only screens that look like the war page are read.
                guard rows.contains(where: { War.isHeading($0.text) }) || rows.filter({ $0.text == "VS" }).count > 1 else { continue }
                let all = rows + lines.map(War.frameLine)
                // Four frames a second, so that the countdown gives the same end in every frame.
                let shown = Date(timeIntervalSince1970: Double(index) / 4)
                let before = log.wars
                let taken = log.read(all, at: shown, day: "", taken: shown)
                if let entry = log.wars.last, taken > 0 || rows.contains(where: { War.isHeading($0.text) }),
                   let notice = teller.notice(for: entry, end: log.end(of: all), before: before, now: shown, quiet: 0) {
                    print("\(path) NOTICE \(notice), war \(log.wars.count) against \(entry.war.theirs ?? "?"), \(entry.war.battles.count) pairs")
                }
            }
            print("TOTAL \(argument): pairs per war \(log.wars.map { $0.war.battles.count })")
            // What a capture would have saved: each pair's winner, to hold against what the recording shows.
            for battle in log.wars.flatMap(\.war.battles) { print("  SAVED \(battle.attacker) | \(battle.defender) winner=\(battle.winner.map { "\($0)" } ?? "-")") }
        }
    }
}
