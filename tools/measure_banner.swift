// Is the banner at the top of the game's Player Record in its place? Says for each picture where the app would cut it out,
// or why not, and where the tabs stand that it goes by. With --swipe first, each picture is also moved and shrunk as iOS does when the
// player swipes to another app, in ten steps to the place of the picture that was once saved askew.
//
//   swiftc -O -parse-as-library Sources/GogglesCore/Banner.swift tools/measure_banner.swift -o local/replay/measure_banner
//   local/replay/measure_banner [--swipe] local/record/frames/*.png
//
// Standard output has a line per picture and step: file, step, the middle of the two outer tabs, how far apart they are, how wide the
// chosen tab's text is beside Leaderboards, and the verdict.

import CoreImage
import Foundation
import Vision

@main enum MeasureBanner {
    static func main() throws {
        var paths = Array(CommandLine.arguments.dropFirst())
        let swipe = paths.first == "--swipe"
        if swipe { paths.removeFirst() }
        if paths.isEmpty || paths.contains(where: { $0.hasPrefix("-") }) {
            print("usage: measure_banner [--swipe] PICTURE...")
            exit(paths == ["-h"] || paths == ["--help"] ? 0 : 2)
        }
        for path in paths {
            guard let picture = CIImage(contentsOf: URL(fileURLWithPath: path)) else { throw CocoaError(.fileReadCorruptFile) }
            for step in swipe ? Array(0...10) : [0] {
                let part = Double(step) / 10, scale = 1 - 0.09 * part, (width, height) = (picture.extent.width, picture.extent.height)
                let moved = picture.transformed(by: CGAffineTransform(translationX: -width / 2, y: -height / 2)
                    .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                    .concatenating(CGAffineTransform(translationX: width * (0.5 - 0.083 * part), y: height / 2)))
                    .composited(over: CIImage(color: .black)).cropped(to: picture.extent)
                let request = VNRecognizeTextRequest()
                request.recognitionLanguages = ["en-US"]
                try VNImageRequestHandler(ciImage: moved).perform([request])
                let rows = (request.results ?? []).compactMap { line in
                    line.topCandidates(1).first.map { (left: Double(line.boundingBox.minX), right: Double(line.boundingBox.maxX), y: Double(1 - line.boundingBox.midY), text: $0.string) }
                }
                let verdict = switch Banner.place(rows, width: width, height: height) {
                case .none: "no banner"
                case .askew: "not in its place"
                case let .at(place): "cut at \(Int(place.minX)),\(Int(place.minY)) \(Int(place.width))x\(Int(place.height))"
                }
                let tabs = ["Achievements", "Player Record", "Leaderboards"].compactMap { name in rows.first { $0.text == name } }
                let places = tabs.count < 3 ? "tabs: \(tabs.count)" : {
                    let (first, last) = ((tabs[0].left + tabs[0].right) / 2, (tabs[2].left + tabs[2].right) / 2)
                    return String(format: "%.4f\t%.4f\t%.3f", (first + last) / 2, last - first, (tabs[1].right - tabs[1].left) / (tabs[2].right - tabs[2].left))
                }()
                print("\(path)\t\(step)\t\(places)\t\(verdict)")
            }
        }
    }
}
