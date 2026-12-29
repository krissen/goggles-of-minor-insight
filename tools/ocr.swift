// Prints the text that Vision reads from images, with the same settings as the app.
// For each image: one row per text line with its vertical position (0 is the top of the image),
// then the lines joined with " | ", the form the recorded screens in the tests use: first all of
// them, then only those in the band where adornment rows are whole (Adornments.readable); a picture of a whole page has all of them in it.
//
//   swift tools/ocr.swift local/screens-2026-12-27/*.jpg
//
// With --light first, each row instead gives the line's horizontal middle (0 is the left edge) and how
// light its text is (0 to 1: the mean of the lightest tenth of the pixels in its box), which is how the
// game's War page tells the loser of a battle: the name is dimmed.
//
//   swift tools/ocr.swift --light local/war/*.jpg
//
// With --boxes first, each row gives the left and right edge of the line (0 to 1), which is how the Player
// Record's labels are told from its values.
//
//   swift tools/ocr.swift --boxes local/rank/frames-clean/*.png

import AppKit
import Vision

// -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") && !["--light", "--boxes"].contains($0) }) {
    let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
    print("usage: swift tools/ocr.swift [--light | --boxes] IMAGE...")
    if !help { print("unknown argument \(flag)") }
    exit(help ? 0 : 2)
}

let light = CommandLine.arguments.dropFirst().first == "--light"
let boxes = CommandLine.arguments.dropFirst().first == "--boxes"

/// How light the text in a box is: the mean of the lightest tenth of its pixels, so that the dark ground does not count.
func lightness(of box: CGRect, in image: CGImage) -> Double {
    let width = image.width, height = image.height
    let rect = CGRect(x: box.minX * Double(width), y: (1 - box.maxY) * Double(height), width: box.width * Double(width), height: box.height * Double(height)).integral
    guard let part = image.cropping(to: rect), part.width > 0, part.height > 0 else { return 0 }
    var grey = [UInt8](repeating: 0, count: part.width * part.height)
    let context = CGContext(data: &grey, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
    context?.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
    let top = grey.sorted().suffix(max(grey.count / 10, 1))
    return Double(top.reduce(0) { $0 + Int($1) }) / Double(top.count) / 255
}

for path in CommandLine.arguments.dropFirst() where !path.hasPrefix("--") {
    guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        print("\(path): not an image")
        continue
    }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    try VNImageRequestHandler(cgImage: image).perform([request])
    let read = (request.results ?? []).compactMap { result in
        result.topCandidates(1).first.map { (1 - result.boundingBox.midY, $0.string) }
    }
    print("== \(path)")
    if light {
        for result in request.results ?? [] {
            guard let text = result.topCandidates(1).first?.string else { continue }
            print(String(format: "%.3f  %.2f  %.2f  %@", 1 - result.boundingBox.midY, result.boundingBox.midX, lightness(of: result.boundingBox, in: image), text))
            // The app gives War the height of these two words' text, in a line of its own: see War.textHeight.
            if text == "VS" || text == "REPLAY" {
                print(String(format: "%.3f  %.2f  %.4f  ↕", 1 - result.boundingBox.midY, result.boundingBox.midX, result.boundingBox.height))
            }
        }
        continue
    }
    if boxes {
        for result in request.results ?? [] {
            guard let text = result.topCandidates(1).first?.string else { continue }
            print(String(format: "%.3f  %.3f  %.3f  %@", 1 - result.boundingBox.midY, result.boundingBox.minX, result.boundingBox.maxX, text))
        }
        continue
    }
    for (y, text) in read { print(String(format: "%.3f  %@", y, text)) }
    print("all: " + read.map(\.1).joined(separator: " | "))
    let band = image.height * 2 > image.width * 5 ? 0...1 : 0.09...0.85
    print("band: " + read.filter { band.contains($0.0) }.map(\.1).joined(separator: " | "))
}
