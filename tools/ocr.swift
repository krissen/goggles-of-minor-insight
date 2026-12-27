// Prints the text that Vision reads from images, with the same settings as the app.
// For each image: one row per text line with its vertical position (0 is the top of the image),
// then the lines joined with " | ", the form the recorded screens in the tests use: first all of
// them, then only those in the band where adornment rows are whole (Adornments.readable).
//
//   swift tools/ocr.swift local/screens-2026-12-27/*.jpg

import AppKit
import Vision

for path in CommandLine.arguments.dropFirst() {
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
    for (y, text) in read { print(String(format: "%.3f  %@", y, text)) }
    print("all: " + read.map(\.1).joined(separator: " | "))
    print("band: " + read.filter { (0.09...0.85).contains($0.0) }.map(\.1).joined(separator: " | "))
}
