// Measures, frame by frame, what a recording of a kingdom raid being started shows: the figures behind what the
// app could take as the mark of a start.
//
//   swiftc -O tools/measure_raid.swift Sources/GogglesCore/RaidHold.swift -parse-as-library -o local/raid-measure/measure_raid
//   local/raid-measure/measure_raid local/raid/recording.mp4 [recording.grey] > local/raid-measure/recording.tsv
//   local/raid-measure/measure_raid --fill old.tsv local/raid/recording.mp4 > local/raid-measure/recording.tsv
//
// --fill measures only the column "fill" anew and copies the rest of the rows, which takes a minute and not an hour.
// A recording that "cannot be opened" is made over first: ffmpeg -i REC -an -fps_mode passthrough -c:v h264_videotoolbox -b:v 12M NEW.mov
//
// With a second argument the shrunk grey looks behind "differ" are written there, one after another in the order of
// the rows, 150 by 227 bytes each, for tools/raid_rules.py.
//
// A header row and then one row per frame of the recording, separated by tabs:
//   t       the frame's time in seconds
//   light   the mean brightness of the screen under the status bar and above the round buttons, 0 to 1
//   differ  the mean difference of that part from the frame before, 0 to 1, shrunk and grey. Under 0.005 the two
//           looks count as the same still page to a detector of stops that compares 150 pixels wide looks
//   button  the text of the raid's button as read in this frame, or "-"
//   box     where the colour was measured: "text" around the button's text, "cost" beside the cost line, "held"
//           where it last was, or "-" before the button has been seen
//   y       the middle of that box, as a share of the height from the top
//   r g b   the mean colour of the box, 0 to 255, and hue its hue in degrees
//   head    "H" when the heading "Kingdom Raid" is read
//   battle  "B" when the screen of a fight is read
//   stop    "S" where a detector of stops would keep a frame: still for 0.2 s under 0.005, and not as the frame kept
//           before it. The rule of StopDetector on the branch feat/capture-stops, applied to every frame
//   fill    how much of START RAID is orange from its left end, 0 to 1, as the app measures it (RaidHold), or "-"
//   text    all the lines read, from the top, joined with " | "
//
// An HDR recording is converted to SDR, which darkens it, so brightness and colour compare between the frames of
// HDR recordings and not with a screenshot. The hue is not changed by much.

import AVFoundation
import AppKit
import CoreImage
import Vision

@main struct MeasureRaid {
    static let context = CIContext()

    /// The path to write to, as tools/guard_write.sh answers it; the run ends if it refuses.
    static func guarded(_ path: String) throws -> String {
        let check = Process(), answer = Pipe()
        check.executableURL = URL(fileURLWithPath: "/bin/sh")
        check.arguments = [URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("guard_write.sh").path, path]
        check.standardOutput = answer
        try check.run()
        let printed = answer.fileHandleForReading.readDataToEndOfFile()
        check.waitUntilExit()
        if check.terminationStatus != 0 { exit(1) }
        return String(decoding: printed.dropLast(), as: UTF8.self)
    }

    static func pixels(_ image: CIImage, _ rect: CGRect) -> [UInt8] {
        var rgba = [UInt8](repeating: 0, count: Int(rect.width) * Int(rect.height) * 4)
        context.render(image, toBitmap: &rgba, rowBytes: Int(rect.width) * 4, bounds: rect, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        return rgba
    }

    /// The same shrunken grey part of the screen as the app's detector of stops looks at (branch feat/capture-stops).
    static func small(_ image: CIImage) -> [UInt8] {
        let (width, height) = (150, 326)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: Double(width) / image.extent.width, y: Double(height) / image.extent.height),
                                       highQualityDownsample: true)
        var grey = [UInt8](repeating: 0, count: width * 227)
        context.render(scaled, toBitmap: &grey, rowBytes: width, bounds: CGRect(x: 0, y: height / 8, width: width, height: 227), format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
        return grey
    }

    static func fill(_ image: CIImage, at y: Double) -> String {
        let (size, area) = (image.extent.size, RaidHold.area)
        let part = image.transformed(by: CGAffineTransform(translationX: -area.minX * size.width, y: -(1 - area.maxY) * size.height)
            .concatenating(CGAffineTransform(scaleX: Double(RaidHold.width) / (area.width * size.width), y: Double(RaidHold.height) / (area.height * size.height))))
        return String(format: "%.3f", RaidHold.filled(RaidHold.rows(pixels(part, CGRect(x: 0, y: 0, width: RaidHold.width, height: RaidHold.height))), at: y))
    }

    /// The rows of an earlier run with their fill measured anew.
    static func refill(_ old: String, _ generator: AVAssetImageGenerator, _ times: [CMTime]) async throws {
        let lines = try String(contentsOfFile: old, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.isEmpty }
        let head = lines[0].split(separator: "\t").map(String.init), y = head.firstIndex(of: "y")!, known = head.firstIndex(of: "fill")
        print((head.filter { $0 != "fill" }.dropLast() + ["fill", "text"]).joined(separator: "\t"))
        for line in lines.dropFirst() {
            var row = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if let known { row.remove(at: known) }
            let time = times.min { abs($0.seconds - Double(row[0])!) < abs($1.seconds - Double(row[0])!) }!
            let filled = if let y = Double(row[y]) { fill(CIImage(cgImage: try await generator.image(at: time).image), at: y) } else { "-" }
            print((row.dropLast() + [filled, row.last!]).joined(separator: "\t"))
        }
    }

    /// The mean difference of two pictures of the same size, 0 to 1.
    static func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        var sum = 0
        for i in a.indices { sum += abs(Int(a[i]) - Int(b[i])) }
        return Double(sum) / Double(a.count) / 255
    }

    /// The time of every frame, in order.
    static func times(_ asset: AVAsset) async throws -> [CMTime] {
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        guard let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder() else { return [] }
        var times: [CMTime] = []
        repeat { times.append(cursor.presentationTimeStamp) } while cursor.stepInDecodeOrder(byCount: 1) == 1
        return times.sorted { $0 < $1 }
    }

    static func main() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        // -h and --help say how to run it; any other argument with "-" is refused, before anything is read or written.
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }), flag != "--fill" {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print("usage: measure_raid recording [greys] | --fill rows.tsv recording > rows.tsv   (built as the head of tools/measure_raid.swift says)")
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        let refills = CommandLine.arguments[1...].first == "--fill"
        guard refills ? CommandLine.arguments.count == 4 : (2...3).contains(CommandLine.arguments.count) else {
            print("usage: measure_raid recording [greys] | --fill rows.tsv recording > rows.tsv")
            exit(64)
        }
        var greys: FileHandle?
        if !refills, CommandLine.arguments.count == 3 {
            let target = try guarded(CommandLine.arguments[2])
            guard FileManager.default.createFile(atPath: target, contents: nil),
                  let handle = FileHandle(forWritingAtPath: target) else {
                print("\(CommandLine.arguments[2]): cannot be written")
                exit(1)
            }
            greys = handle
        }
        let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[refills ? 3 : 1]))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.dynamicRangePolicy = .forceSDR
        if refills { return try await refill(CommandLine.arguments[2], generator, times(asset)) }
        print("t\tlight\tdiffer\tbutton\tbox\ty\tr\tg\tb\thue\thead\tbattle\tstop\tfill\ttext")
        var still: Double?, told = false, kept: [UInt8]?
        var last: (time: Double, grey: [UInt8])?
        var held: (x: Double, y: Double)?
        for time in try await times(asset) {
            let image = CIImage(cgImage: try await generator.image(at: time).image)
            let grey = small(image)
            try greys?.write(contentsOf: grey)
            let light = Double(grey.reduce(0) { $0 + Int($1) }) / Double(grey.count) / 255
            let differ = last.map { difference($0.grey, grey) } ?? 1
            var stop = false
            if let last, differ < 0.005 {
                let since = still ?? last.time
                still = since
                if !told, time.seconds - since >= 0.199 {
                    told = true
                    stop = kept.map { difference($0, grey) >= 0.005 } ?? true
                    if stop { kept = grey }
                }
            } else {
                (still, told) = (nil, false)
            }
            last = (time.seconds, grey)

            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(ciImage: image).perform([request])
            // x and y are the middle of the line's box, y from the top.
            let lines = (request.results ?? []).compactMap { result in
                result.topCandidates(1).first.map { (x: result.boundingBox.midX, y: 1 - result.boundingBox.midY, text: $0.string) }
            }.sorted { $0.y < $1.y }
            let button = lines.first { ["START RAID", "HOLD TO BATTLE"].contains($0.text.uppercased()) }
            // While the button is held it fills with colour and its text is not read: the cost line stands beside it.
            let cost = lines.first { $0.text.hasPrefix("Costs") }
            let from: String
            if let button { (from, held) = ("text", (button.x, button.y)) }
            else if let cost { (from, held) = ("cost", (0.74, cost.y)) }
            else { from = held == nil ? "-" : "held" }

            var colour = "-\t-\t-\t-\t-"
            if let held {
                let (width, height) = (image.extent.width, image.extent.height)
                let rect = CGRect(x: (held.x - 0.17) * width, y: (1 - held.y - 0.022) * height, width: 0.34 * width, height: 0.044 * height).integral.intersection(image.extent)
                let rgba = pixels(image, rect)
                var sum = [0.0, 0.0, 0.0]
                for at in stride(from: 0, to: rgba.count, by: 4) { for part in 0..<3 { sum[part] += Double(rgba[at + part]) } }
                let mean = sum.map { $0 / Double(rgba.count / 4) }
                var hue: CGFloat = 0
                NSColor(srgbRed: mean[0] / 255, green: mean[1] / 255, blue: mean[2] / 255, alpha: 1).getHue(&hue, saturation: nil, brightness: nil, alpha: nil)
                colour = String(format: "%.3f\t%.0f\t%.0f\t%.0f\t%.0f", held.y, mean[0], mean[1], mean[2], hue * 360)
            }
            let head = lines.contains { $0.text.caseInsensitiveCompare("Kingdom Raid") == .orderedSame }
            let battle = lines.filter { ["ATTACK", "DEFEND", "SPELL", "ITEM", "FLEE"].contains($0.text.uppercased()) }.count > 1
            print([String(format: "%.3f", time.seconds), String(format: "%.3f", light), String(format: "%.4f", differ), button?.text ?? "-", from,
                   colour, head ? "H" : "-", battle ? "B" : "-", stop ? "S" : "-", held.map { fill(image, at: $0.y) } ?? "-", lines.map(\.text).joined(separator: " | ")].joined(separator: "\t"))
        }
    }
}
