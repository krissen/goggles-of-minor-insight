// What the app makes of one item screen given as one or more readings of it, in order: the frames of a scroll, or one
// joined picture from tools/stitch_war.swift --item. Each reading goes through the app's tracker.
//
//   swiftc -parse-as-library -o local/read_item tools/read_item.swift Sources/GogglesCore/*.swift
//   swift tools/ocr.swift FRAMES... > local/item.txt && local/read_item local/item.txt     (run from the repository root)
//
// Of each image ocr.swift printed, the "band:" lines are what adornment rows are read from and "all:" the whole screen;
// a joined picture has no edges to cut rows at, so give --whole to use "all:" for both.

import Foundation

// The package gives the catalogue its bundle; compiled by hand there is none, and the tracker reads the one given here.
extension Bundle { static var module: Bundle { Bundle(path: "Sources/GogglesCore/Resources") ?? .main } }

@main struct ReadItem {
    static func main() throws {
        // -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") && !["--whole"].contains($0) }) {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print("usage: read_item [--whole] FRAME.TXT...")
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        var paths = Array(CommandLine.arguments.dropFirst())
        let whole = paths.first == "--whole"
        if whole { paths.removeFirst() }
        var tracker = Tracker()
        var scan: Scan?
        var all: [String] = []
        for text in try String(contentsOfFile: paths[0], encoding: .utf8).split(separator: "\n") {
            if text.hasPrefix("all: ") { all = text.dropFirst(5).components(separatedBy: " | ") }
            guard text.hasPrefix("band: ") else { continue }
            let band = text.dropFirst(6).components(separatedBy: " | ")
            scan = tracker.read(lines: all, whole: whole ? all : band).scan ?? scan
        }
        guard let scan else { return print("no item") }
        print("\(scan.screen.displayName) | level \(scan.screen.level) | stats \(scan.screen.stats.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        print("quality \(scan.result.quality) exact \(scan.result.exact), slots \(tracker.adornments.used.map(String.init) ?? "-"), kinds of row \(tracker.adornments.kinds.count), gap \(tracker.adornments.gap)")
        for worn in scan.wearing?.worn ?? [] { print("  \(worn.count) x \(worn.quality.map { $0 + " " } ?? "")\(worn.name)") }
        print("  unread \(scan.wearing?.unread ?? -1)")
    }
}
