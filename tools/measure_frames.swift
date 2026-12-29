// Measures two things about the frames of a screen recording of the game, both behind choices in tools/stitch_war.swift.
//
//   swift tools/measure_frames.swift light local/war/shot.jpg local/war/paused.mp4@0.36
//   swift tools/measure_frames.swift shift local/war/paused.mp4 0.36 1.99 4.24
//
// light  how light each picture, or frame of a recording (file@seconds), comes out: the white of its lightest pixels
//        (the 99.95th percentile of the smallest of red, green and blue) and its green pixels (the chosen tab), as
//        extended sRGB and as linear light, where 1 is SDR white. A frame is measured as recorded (source) and as converted
//        to SDR (sdr). An HDR recording is right when its frames match a screenshot of the same page.
// shift  what Apple's translational registration says between each moment and the next one given, over the page between
//        the status bar and the round buttons: the movement in pixels and its confidence. Hold it against the places
//        that tools/stitch_war.swift --frames prints for the same moments. Include pairs that share nothing: a wrong
//        distance with high confidence there is why the tool places frames by their lines instead.

import AVFoundation
import CoreImage
import Vision

let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, .workingFormat: CIFormat.RGBAf])

func light(_ image: CIImage, _ name: String) {
    for (space, id) in [("sRGB", CGColorSpace.extendedSRGB), ("linear", CGColorSpace.extendedLinearSRGB)] {
        let width = Int(image.extent.width), height = Int(image.extent.height)
        var pixels = [Float](repeating: 0, count: width * height * 4)
        context.render(image, toBitmap: &pixels, rowBytes: width * 16, bounds: image.extent, format: .RGBAf, colorSpace: CGColorSpace(name: id)!)
        var whites: [Float] = [], greens: [String: (count: Int, red: Float, green: Float, blue: Float)] = [:]
        for at in stride(from: 0, to: pixels.count, by: 4) {
            let red = pixels[at], green = pixels[at + 1], blue = pixels[at + 2]
            whites.append(min(red, green, blue))
            guard green > red * 1.1, green > blue * 1.05, green > 0.01 else { continue }
            let key = String(format: "%.2f", green), old = greens[key] ?? (0, 0, 0, 0)
            greens[key] = (old.count + 1, old.red + red, old.green + green, old.blue + blue)
        }
        whites.sort()
        let tab = greens.values.max { $0.count < $1.count }.map { found in
            [found.red, found.green, found.blue].map { String(format: "%.3f", $0 / Float(found.count)) }.joined(separator: " ")
        } ?? "-"
        print("\(name)  \(space)  white \(String(format: "%.3f", whites[whites.count * 9995 / 10000]))  green \(tab)")
    }
}

func frame(_ recording: String, at seconds: Double, _ range: AVAssetImageGenerator.DynamicRangePolicy) async throws -> CGImage {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: recording)))
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    generator.dynamicRangePolicy = range
    return try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 6000)).image
}

func page(_ recording: String, at seconds: Double) async throws -> CGImage {
    let image = try await frame(recording, at: seconds, .forceSDR), height = Double(image.height)
    // The same part of the screen as `band` in tools/stitch_war.swift.
    return image.cropping(to: CGRect(x: 0, y: Int(height * 0.09), width: image.width, height: Int(height * 0.785)))!
}

// -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }) {
    let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
    print("usage: swift tools/measure_frames.swift light PICTURE|FILE@SECONDS... | shift FILE SECONDS SECONDS...")
    if !help { print("unknown argument \(flag)") }
    exit(help ? 0 : 2)
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "light" where arguments.count > 1:
    for argument in arguments.dropFirst() {
        let parts = argument.split(separator: "@").map(String.init), name = (argument as NSString).lastPathComponent
        if parts.count == 2, let seconds = Double(parts[1]) {
            for (label, range) in [("source", AVAssetImageGenerator.DynamicRangePolicy.matchSource), ("sdr", .forceSDR)] {
                light(CIImage(cgImage: try await frame(parts[0], at: seconds, range)), "\(name) \(label)")
            }
        } else if let image = CIImage(contentsOf: URL(fileURLWithPath: argument)) {
            light(image, name)
        } else {
            print("\(name): not a picture")
        }
    }
case "shift" where arguments.count > 3:
    let recording = arguments[1], times = arguments.dropFirst(2).compactMap(Double.init)
    for (first, second) in zip(times, times.dropFirst()) {
        let request = VNTranslationalImageRegistrationRequest(targetedCGImage: try await page(recording, at: second), options: [:])
        try VNImageRequestHandler(cgImage: try await page(recording, at: first), options: [:]).perform([request])
        let found = request.results?.first as? VNImageTranslationAlignmentObservation
        print("\(first) to \(second) s:", found.map { "x \($0.alignmentTransform.tx) y \($0.alignmentTransform.ty) confidence \($0.confidence)" } ?? "nothing")
    }
default:
    print("usage: measure_frames.swift light picture|recording@seconds ...\n       measure_frames.swift shift recording seconds seconds ...")
    exit(64)
}
