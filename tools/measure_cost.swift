// Where Vision puts the words of the line that says what a kingdom raid costs, to tell the coin from the number's first
// digit. One row for each image where a line says "orns", tab-separated: the image, the line as read, then each word of
// the row as text@left,right in heights of "Costs:", counted from the right edge of "Costs:".
//
// The last column is what the app takes the line for, by CostLine.
//
//   swiftc -O -parse-as-library tools/measure_cost.swift Sources/GogglesCore/CostLine.swift -o local/measure_cost
//   local/measure_cost local/raid-prices/*.jpg > local/raid-prices/words.tsv

import AppKit
import Vision

@main struct MeasureCost {
    static func main() throws {
        // -h and --help print the comment at the head of this file; any other argument with "-" that is not known is refused, before anything is read.
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }) {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print(try String(contentsOfFile: #filePath, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
                .prefix { $0.hasPrefix("//") }.joined(separator: "\n"))
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        for path in CommandLine.arguments.dropFirst() {
            guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: image).perform([request])
            let size = (x: Double(image.width), y: Double(image.height))
            var words: [(text: String, box: CGRect, line: String)] = []
            for result in request.results ?? [] {
                guard let best = result.topCandidates(1).first else { continue }
                for word in best.string.split(separator: " ") {
                    let box = try best.boundingBox(for: word.startIndex..<word.endIndex)?.boundingBox ?? .zero
                    words.append((String(word), box, best.string))
                }
            }
            let taken = CostLine.texts(of: request.results ?? [], size: CGSize(width: size.x, height: size.y))
                .map(\.text).filter { $0.contains("orns") }.joined(separator: " / ")
            for label in words where label.text == "Costs:" {
                let height = label.box.height * size.y
                // The button beside it says START RAID, which is no part of the line.
                let row = words.filter { abs($0.box.midY - label.box.midY) < label.box.height * 0.8 && $0.box.minX > label.box.minX && $0.box.minX < 0.58 }
                    .sorted { $0.box.minX < $1.box.minX }
                guard row.contains(where: { $0.text.contains("orns") }) else { continue }
                let cells = row.map {
                    String(format: "%@@%.2f,%.2f", $0.text, ($0.box.minX - label.box.maxX) * size.x / height, ($0.box.maxX - label.box.maxX) * size.x / height)
                }
                print(([path, row.map(\.text).joined(separator: " "), String(format: "h=%.0f", height)] + cells + ["taken: " + taken]).joined(separator: "\t"))
            }
        }
    }
}
