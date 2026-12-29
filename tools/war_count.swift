// Replays readings of the game's Kingdom War page and prints how each list and the whole war count, to hold
// against the game's own counter under the kingdoms' names. Run from the repository root:
//
//   swift tools/ocr.swift --light local/war/*.jpg > /tmp/war.txt
//   swiftc -parse-as-library -o /tmp/war_count Sources/GogglesCore/War.swift tools/war_count.swift && /tmp/war_count /tmp/war.txt
//
// Each file is one war: its screens are read in the order they stand. It prints no names.

import Foundation

@main
struct WarCount {
    static func main() throws {
        // -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }) {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print("usage: war_count WAR.txt...   (built as the head of tools/war_count.swift says)")
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        for path in CommandLine.arguments.dropFirst() {
            var war = War(), rows: [War.Row] = []
            for line in (try String(contentsOfFile: path, encoding: .utf8) + "\n== end").split(separator: "\n") {
                if line.hasPrefix("== ") {
                    // Only the screens the app reads: another picture may hold what looks like a pair.
                    if rows.contains(where: { $0.text == "KINGDOM WAR" }) || rows.filter({ $0.text == "VS" }).count > 1 { war.read(rows) }
                    rows = []
                    continue
                }
                let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
                guard parts.count == 4, let y = Double(parts[0]), let x = Double(parts[1]), let light = Double(parts[2]) else { continue }
                rows.append((x, y, light, parts[3].trimmingCharacters(in: .whitespaces)))
            }
            let score = war.score
            func said(_ tally: War.Tally) -> String { "won \(tally.won) lost \(tally.lost) no action \(tally.idle)" }
            print("\((path as NSString).lastPathComponent): \(war.outcome ?? "running"), pairs \(war.lines.count), list unknown \(war.lines.filter { $0.list == nil }.count)")
            print("  attack \(said(score.attack)); defence \(said(score.defence)); score \(score.ours) - \(score.theirs)")
        }
    }
}
