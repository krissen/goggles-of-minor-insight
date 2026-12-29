// What would reading only the top of a frame save? Times Vision on whole frames against their top third and top
// fifth, at both levels, and says what the top parts read. Run it on frames named by kind:
//
//   swiftc -O -o local/replay/measure_top tools/measure_top.swift
//   local/replay/measure_top item=a.jpg item=b.jpg war=c.jpg record=d.png > local/replay/measure_top.tsv
//
// Standard output has a line per frame, level and part: kind, file, level, part, milliseconds, lines read (joined
// by " | "). Standard error has the median and the 90th percentile by kind, level and part. Each time is the
// middle one of three, after one reading to warm Vision up. The times are this Mac's, not a phone's.

import CoreImage
import Foundation
import Vision

// -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }) {
    let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
    print("usage: swift tools/measure_top.swift KIND=IMAGE...")
    if !help { print("unknown argument \(flag)") }
    exit(help ? 0 : 2)
}

let parts: [(name: String, share: Double)] = [("whole", 1), ("third", 1.0 / 3), ("fifth", 0.2)]
let levels: [(name: String, level: VNRequestTextRecognitionLevel)] = [("accurate", .accurate), ("fast", .fast)]

func read(_ image: CIImage, _ level: VNRequestTextRecognitionLevel, share: Double) -> (ms: Double, lines: [String]) {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = level
    // Vision counts from the foot.
    request.regionOfInterest = CGRect(x: 0, y: 1 - share, width: 1, height: share)
    let started = DispatchTime.now()
    try? VNImageRequestHandler(ciImage: image).perform([request])
    let ms = Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1e6
    return (ms, (request.results ?? []).compactMap { $0.topCandidates(1).first?.string })
}

var times: [String: [Double]] = [:]
for argument in CommandLine.arguments.dropFirst() {
    let halves = argument.split(separator: "=", maxSplits: 1).map(String.init)
    guard halves.count == 2, let image = CIImage(contentsOf: URL(fileURLWithPath: halves[1])) else { fatalError("not kind=image: \(argument)") }
    for level in levels {
        _ = read(image, level.level, share: 1)
        for part in parts {
            let runs = (0..<3).map { _ in read(image, level.level, share: part.share) }.sorted { $0.ms < $1.ms }
            times["\(halves[0]) \(level.name) \(part.name)", default: []].append(runs[1].ms)
            print([halves[0], URL(fileURLWithPath: halves[1]).lastPathComponent, level.name, part.name, String(Int(runs[1].ms)), runs[1].lines.joined(separator: " | ")].joined(separator: "\t"))
        }
    }
}
for (key, all) in times.sorted(by: { $0.key < $1.key }) {
    let sorted = all.sorted()
    let line = "\(key): n \(sorted.count), median \(Int(sorted[sorted.count / 2])) ms, p90 \(Int(sorted[Int(Double(sorted.count - 1) * 0.9)])) ms\n"
    FileHandle.standardError.write(Data(line.utf8))
}
