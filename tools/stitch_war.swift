// Joins the frames of a screen recording of the game's Kingdom War page into one long picture of each list, or of an item
// screen scrolled to its end into one picture of the item.
//
//   swift tools/stitch_war.swift [--item] [--fps 10 [--thin]] [--frames] local/war/fought.mp4 local/stitch/fought
//   swift tools/stitch_war.swift --self-test
//
// The first argument is a recording, or a folder of frames in the order of their names. The second is the folder
// that gets attack.png and defence.png, each from the row with the tabs to the last line read, or with --item item.png,
// from the top of the screen it was scrolled from. The item mode has one list, no tabs, and a band that ends higher, at
// the edge the app reads adornment rows to (Adornments.readable). --self-test joins a drawn item screen and checks it.
//
// From a recording it takes one frame for each time the page stands still, from the middle of it, which ffmpeg's
// freezedetect finds (ffmpeg has to be installed). With --fps it takes that many frames a second instead, moving or not.
//
// How it works: Vision reads each frame. The shift between two frames is the median of how far the lines that both
// hold have moved, among the lines that agree, and is then set to the pixel where the overlap of the two differs
// least. Each frame is placed against the placed frame it shares the most lines with, so a jump in the scrolling does
// no harm when the lines it lands on have been seen. As few frames as will cover the list are then pasted, each seam at
// the row where the two frames differ least. A frame with fewer than three lines in common with the rest is left out.
//
// How to read the output (all lengths in pixels of the frame):
//   page       frames that show the page, and how many of them show only its top, where the lists are not told apart
//   next       of the frames that follow another of the same list: how many have a shift from that one by its lines
//   lines      the lines that gave each such shift: least and median number of them
//   spread     how far the lines of one shift lie from its median: median and largest over the frames
//   astray     frames where the median of all common lines is more than 10 off the median of those that agree
//   correction how far the pixels moved the shift that the lines gave: median and largest
//   closure    how far a placed frame is off by the pixels against another placed frame than its own: median and largest
//   lost       the frames that could not be placed, by their time in seconds or by their number in the folder: the rows
//              between them and the rest were in no frame, so the page was scrolled too far there, and a list may end early
// and for each list the size of the picture, the strips in it and what they take in memory at four bytes a pixel.
// With --frames, one row is also printed for each frame: its time, list, place on the page, lines and spread.
// With --thin, the reading of a recording is placed again with every 2nd, 3rd, 5th, 10th and 20th frame, once for each frame it can begin with:
// how many of the lists come out without a gap or a misplaced frame, and how many frames are lost or end up more than 10 off their place.

import Accelerate
import AppKit
import AVFoundation
import CoreImage
import Vision

/// The part of a screen that shows the page: under the status bar and above the round buttons, as in War.swift.
var band = 0.09...0.875
/// The pictures made: the two lists of a war, or with --item the one item screen.
var lists = ["attack", "defence"]

struct Line { var text: String; var x, y: Double }

/// How far the lines common to two frames have moved, as shares of the height.
struct Shift { var middle, all, spread: Double; var lines: Int }

struct Frame {
    var time: Double
    var height: Int
    var lines: [Line]
    /// The lines that are on the screen once, by the part of the page they are in and their text.
    var anchors: [String: Double]
    /// The frame in grey, with every row but only `columns` columns.
    var grey: [Float]
    var list: String?
    /// Where the top of the frame is on its list's page, in pixels.
    var place: Int?
    var note = ""
}
let columns = 150

func median(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.sorted()[values.count / 2] }

func tabs(in lines: [Line]) -> Double? { lines.filter { $0.text == "Attack" || $0.text == "Defense" }.map(\.y).max() }

func frame(_ image: CGImage, at time: Double) throws -> Frame {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    try VNImageRequestHandler(cgImage: image).perform([request])
    let lines = (request.results ?? []).compactMap { result in
        result.topCandidates(1).first.map { Line(text: $0.string, x: result.boundingBox.midX, y: 1 - result.boundingBox.midY) }
    }
    // The player's own match stands above the tabs and once more in the list, with the same lines, so that the two
    // would give a shift that is false: a line above the tabs is only the same as another above the tabs.
    let tabs = tabs(in: lines) ?? 0
    let seen = Dictionary(grouping: lines.filter { band.contains($0.y) && $0.text.count > 2 }) { ($0.y < tabs - 0.02 ? "^" : "") + ($0.x < 0.5 ? "<" : ">") + $0.text }
    var bytes = [UInt8](repeating: 0, count: columns * image.height)
    let context = CGContext(data: &bytes, width: columns, height: image.height, bitsPerComponent: 8, bytesPerRow: columns,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
    context?.interpolationQuality = .medium
    context?.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: image.height))
    return Frame(time: time, height: image.height, lines: lines, anchors: seen.filter { $0.value.count == 1 }.mapValues { $0[0].y },
                 grey: vDSP.integerToFloatingPoint(bytes, floatingPointType: Float.self))
}

/// The shift from one frame to another by the lines both hold, or nil when fewer than three of them agree.
func shift(from a: Frame, to b: Frame) -> Shift? {
    let moved = a.anchors.compactMap { key, y in b.anchors[key].map { y - $0 } }.sorted()
    // The lines that agree: the most that lie within a hundredth of the height.
    let groups = moved.map { low in moved.filter { $0 >= low && $0 <= low + 0.01 } }
    guard let group = groups.max(by: { $0.count < $1.count }), group.count >= 3, group.count * 2 > moved.count else { return nil }
    let middle = median(group)
    return Shift(middle: middle, all: median(moved), spread: group.map { abs($0 - middle) }.max() ?? 0, lines: group.count)
}

/// How much two frames differ in the rows from `top` on the page and `rows` down: the mean square of the difference in grey.
func difference(_ a: Frame, _ aPlace: Int, _ b: Frame, _ bPlace: Int, top: Int, rows: Int) -> Float {
    let from = (top - aPlace) * columns, other = (top - bPlace) * columns, count = rows * columns
    return vDSP.distanceSquared(a.grey[from..<from + count], b.grey[other..<other + count]) / Float(count)
}

/// The rows of the page that both frames show in the band.
func overlap(_ a: Frame, _ aPlace: Int, _ b: Frame, _ bPlace: Int) -> Range<Int> {
    let top = max(aPlace, bPlace) + Int(band.lowerBound * Double(a.height)), end = min(aPlace, bPlace) + Int(band.upperBound * Double(a.height))
    return top..<max(top, end)
}

/// The place near a first guess where the pixels of a frame fit those of a placed one best, or nil when they share too little.
func settle(_ b: Frame, near guess: Int, on a: Frame, _ aPlace: Int) -> Int? {
    let reach = max(a.height / 160, 4)
    return (guess - reach...guess + reach).compactMap { place -> (Int, Float)? in
        let rows = overlap(a, aPlace, b, place)
        return rows.count < a.height / 20 ? nil : (place, difference(a, aPlace, b, place, top: rows.lowerBound, rows: rows.count))
    }.min { $0.1 < $1.1 }?.0
}

let context = CIContext()
/// A frame of an HDR recording as light as the game draws it. The phone records the game's white at 100 nits, while the
/// conversion to SDR counts 203 nits as white, so that everything comes out at half the light. Measured against
/// screenshots of the same page: white and the green of the chosen tab both come out right with this.
func lightened(_ image: CGImage) -> CGImage? {
    let light = CIImage(cgImage: image).applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: log2(203.0 / 100)])
    return context.createCGImage(light, from: light.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
}

/// The middle of each time the picture stands still, in seconds. The limits are measured on four recordings, by where the page
/// was in every tenth of a second: they find all 36 stops. With freezedetect's usual limit of 0.001 the moving characters
/// of the page count as movement and half the stops are lost; from 0.01 two stops can run together into one.
/// Measured with tools/measure_stills.py.
func stills(in source: URL, length: Double) throws -> [Double] {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["ffmpeg", "-hide_banner", "-nostdin", "-nostats", "-i", source.path, "-an", "-vf", "freezedetect=n=0.003:d=0.25", "-f", "null", "-"]
    process.standardError = pipe
    try process.run()
    let log = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        print("ffmpeg could not read the recording:\n\(log.suffix(500))")
        exit(1)
    }
    func times(_ name: String) -> [Double] { log.matches(of: #/freeze_(start|end): ([0-9.]+)/#).filter { $0.1 == name }.compactMap { Double($0.2) } }
    // A picture that stands still to the end of the recording has no end of its own.
    return zip(times("start"), times("end") + [length]).map { ($0 + $1) / 2 }
}

// The frames.

/// Draws an item screen taller than the phone, with the same adornment text three times as on a real one, cuts it into the
/// frames of a scroll, joins them by running this tool on them, and checks that the picture is as tall as what was drawn.
func selfTest() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stitch-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let (width, high, page) = (600, 2000, 2800)
    let about = ["Eye of a test beast", "Sharp when adorned upon a piece", "of cloth, it makes the wearer keen", "and hard to surprise at night"]
    let adornments = [("Oak Gem", "HP: 6 Def: 5"), ("Elm Gem", "HP: 7 Def: 8"), ("Ash Gem", "HP: 9 Def: 4")]
    let rows = ["Oak Cloak", "Inventory", "Level 10", "STATS", "Def: 90 Res: 90"] + adornments.flatMap { [$0.0] + about + [$0.1] }
        + ["DETAILS", "Equip place Torso", "Acquired yesterday", "Slots 3/3"]
    let color = CGColorSpaceCreateDeviceRGB()
    let whole = CGContext(data: nil, width: width, height: page, bitsPerComponent: 8, bytesPerRow: 0, space: color, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: whole, flipped: false)
    for (number, text) in rows.enumerated() {
        (text as NSString).draw(at: CGPoint(x: 100, y: page - 210 - number * 80), withAttributes: [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.white])
    }
    let drawn = whole.makeImage()!
    for (number, top) in stride(from: 0, through: page - high, by: 200).enumerated() {
        let part = drawn.cropping(to: CGRect(x: 0, y: top, width: width, height: high))!
        try NSBitmapImageRep(cgImage: part).representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("\(number).png"))
    }
    let run = Process(), pipe = Pipe()
    run.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    run.arguments = ["swift", #filePath, "--item", folder.path, folder.appendingPathComponent("out").path]
    run.standardOutput = pipe
    try run.run()
    let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    run.waitUntilExit()
    guard let size = said.firstMatch(of: #/item: 600 x (\d+)/#).flatMap({ Int($0.1) }), said.contains("lost       0") else {
        print(said)
        exit(1)
    }
    // From under the status bar of the first frame to a little under the last line.
    let last = 210 + (rows.count - 1) * 80
    let expected = last + high / 22 - Int(0.09 * Double(high))
    guard abs(size - expected) < 60 else {
        print("\(said)\nthe picture is \(size) rows, expected about \(expected)")
        exit(1)
    }
    print("ok")
}

// -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") && !["--fps", "--thin", "--frames", "--item", "--self-test"].contains($0) }) {
    let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
    print("usage: swift tools/stitch_war.swift [--item] [--fps N [--thin]] [--frames] RECORDING|FOLDER OUTPUT | --self-test")
    if !help { print("unknown argument \(flag)") }
    exit(help ? 0 : 2)
}

var arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["--self-test"] {
    try selfTest()
    exit(0)
}
var item = false
if let at = arguments.firstIndex(of: "--item") {
    arguments.remove(at: at)
    (item, band, lists) = (true, 0.08...0.85, ["item"])
}
var fps: Double?, each = false, thin = false
if let at = arguments.firstIndex(of: "--fps"), at + 1 < arguments.count, let value = Double(arguments[at + 1]), value > 0 {
    fps = value
    arguments.removeSubrange(at...at + 1)
}
if let at = arguments.firstIndex(of: "--frames") { each = true; arguments.remove(at: at) }
if let at = arguments.firstIndex(of: "--thin") { thin = true; arguments.remove(at: at) }
guard arguments.count == 2, !thin || fps != nil else {
    print("usage: swift tools/stitch_war.swift [--item] [--fps 10 [--thin]] [--frames] <recording or folder of frames> <folder for the pictures>")
    exit(2)
}
/// The path to write to, as tools/guard_write.sh answers it; the run ends if it refuses.
func guarded(_ path: String) throws -> URL {
    let check = Process(), answer = Pipe()
    check.executableURL = URL(fileURLWithPath: "/bin/sh")
    check.arguments = [URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("guard_write.sh").path, path]
    check.standardOutput = answer
    try check.run()
    let printed = answer.fileHandleForReading.readDataToEndOfFile()
    check.waitUntilExit()
    if check.terminationStatus != 0 { exit(1) }
    return URL(fileURLWithPath: String(decoding: printed.dropLast(), as: UTF8.self))
}
let source = URL(fileURLWithPath: arguments[0]), target = try guarded(arguments[1])
var frames: [Frame] = []
let picture: (Double) async throws -> CGImage?

if (try? source.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
    let files = try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
        .filter { ["jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    picture = { NSImage(contentsOf: files[Int($0)])?.cgImage(forProposedRect: nil, context: nil, hints: nil) }
    for number in files.indices {
        guard let image = try await picture(Double(number)) else { continue }
        frames.append(try frame(image, at: Double(number)))
    }
} else {
    let asset = AVURLAsset(url: source)
    let generator = AVAssetImageGenerator(asset: asset)
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    generator.dynamicRangePolicy = .forceSDR
    let hdr = try await !asset.loadTracks(withMediaCharacteristic: .containsHDRVideo).isEmpty
    picture = {
        let image = try await generator.image(at: CMTime(seconds: $0, preferredTimescale: 6000)).image
        return hdr ? lightened(image) : image
    }
    let length = try await asset.load(.duration).seconds
    for time in try fps.map({ Array(stride(from: 0, to: length - 0.05, by: 1 / $0)) }) ?? stills(in: source, length: length) {
        guard let image = try await picture(time) else { continue }
        frames.append(try frame(image, at: time))
    }
}
guard let height = frames.first?.height, frames.allSatisfy({ $0.height == height }) else {
    print("no frames, or frames of more than one size")
    exit(1)
}

// Which list each frame shows: by the heading under the tabs, against the kingdoms that the top of the page names.

func letters(_ text: String) -> String { text.folding(options: .diacriticInsensitive, locale: nil).uppercased().filter(\.isLetter) }
func shared(_ a: String, _ b: String) -> Int { zip(letters(a), letters(b)).prefix { $0 == $1 }.count }
var page: [Int] = [], tops = 0
if item {
    page = Array(frames.indices)
    for at in page { frames[at].list = "item" }
} else {
var ours: String?, theirs: String?
for frame in frames where ours == nil || theirs == nil {
    // Not by the "VS" between them, as in War.swift: in a small picture it is not read, and the next "VS" is between players.
    guard let top = frame.lines.first(where: { $0.text == "KINGDOM WAR" }) else { continue }
    let names = frame.lines.filter { $0.y > top.y + 0.1 && $0.y < top.y + 0.135 && letters($0.text).count > 2 }
    ours = names.first { $0.x < 0.5 }?.text
    theirs = names.first { $0.x >= 0.5 }?.text
}
guard let ours, let theirs else {
    print("no frame shows the top of the page, which names the kingdoms, so the lists cannot be told apart")
    exit(1)
}
for at in frames.indices {
    let lines = frames[at].lines
    let tabs = tabs(in: lines)
    guard tabs != nil || lines.contains(where: { $0.text == "VS" || $0.text == "KINGDOM WAR" }) else { continue }
    page.append(at)
    if let tabs, let title = lines.first(where: { $0.y > tabs + 0.01 && $0.y < tabs + 0.1 && band.contains($0.y) && max(shared($0.text, ours), shared($0.text, theirs)) > 2 })?.text {
        frames[at].list = shared(title, ours) > shared(title, theirs) ? "attack" : "defence"
    } else if tabs != nil || lines.contains(where: { $0.text == "KINGDOM WAR" || $0.text == "YOUR MATCH" }) {
        frames[at].note = "top"
        tops += 1
    }
}
}

// Where each frame is on its page: against the placed frame it shares the most lines with, until no more can be placed.

var corrections: [Double] = []
/// The list and the place of those of the frames that can be placed among themselves, and what the lines and the pixels said.
func placement(of page: [Int], byPixels: Bool = true) -> [Int: (list: String, place: Int, note: String)] {
    var found: [Int: (list: String, place: Int, note: String)] = [:]
    for list in lists {
        if let first = page.first(where: { frames[$0].list == list }) { found[first] = (list, 0, "first") }
    }
    var more = true
    while more {
        more = false
        for at in page where found[at] == nil && frames[at].note != "top" {
            let near = found.filter { frames[at].list == nil || $0.value.list == frames[at].list }
                .compactMap { other, known in shift(from: frames[other], to: frames[at]).map { (other, known, $0) } }
                .max { ($0.2.lines, -abs($0.0 - at), $0.0) < ($1.2.lines, -abs($1.0 - at), $1.0) }
            guard let (other, known, shift) = near else { continue }
            var place = known.place + Int((shift.middle * Double(height)).rounded())
            if byPixels {
                guard let settled = settle(frames[at], near: place, on: frames[other], known.place) else { continue }
                corrections.append(Double(abs(settled - place)))
                place = settled
            }
            found[at] = (known.list, place, String(format: "%d lines, spread %.1f", shift.lines, shift.spread * Double(height)))
            more = true
        }
    }
    return found
}
let headed = frames.map(\.list)
for (at, known) in placement(of: page) { (frames[at].list, frames[at].place, frames[at].note) = known }

// The measurements.

func pair(_ values: [Double]) -> String { String(format: "%.1f / %.1f", median(values), values.max() ?? 0) }
var next: [Shift] = [], without = 0
for (a, b) in zip(page, page.dropFirst()) where b == a + 1 && frames[a].note != "top" && frames[b].note != "top" {
    // A change of list is no movement, but a frame that could not be placed counts as one without a shift.
    if let one = frames[a].list, let other = frames[b].list, one != other { continue }
    if let shift = shift(from: frames[a], to: frames[b]) { next.append(shift) } else { without += 1 }
}
var closures: [Double] = []
for at in page {
    guard let place = frames[at].place else { continue }
    // The frame farthest off in time that still shows a fifth of a screen of the same rows.
    let other = page.filter { frames[$0].list == frames[at].list && $0 != at }
        .filter { frames[$0].place.map { overlap(frames[at], place, frames[at], $0).count > height / 5 } ?? false }.max { abs($0 - at) < abs($1 - at) }
    if let other, let there = frames[other].place, let settled = settle(frames[at], near: place, on: frames[other], there) { closures.append(Double(abs(settled - place))) }
}
let lost = page.filter { frames[$0].place == nil && frames[$0].note != "top" }
print("== \(source.lastPathComponent), \(frames.count) frames")
print("page       \(page.count), only the top \(tops)")
print("next       \(next.count) with a shift, \(without) without")
print("lines      \(next.map(\.lines).min() ?? 0) / \(Int(median(next.map { Double($0.lines) })))")
print("spread     " + pair(next.map { $0.spread * Double(height) }))
print("astray     \(next.filter { abs($0.all - $0.middle) * Double(height) > 10 }.count)")
print("correction " + pair(corrections))
print("closure    " + pair(closures))
print("lost       \(lost.count)" + lost.map { String(format: " %.2f", frames[$0].time) }.joined())
if each {
    for at in page { print(String(format: "%7.2f  %@  %@  %@", frames[at].time, frames[at].list ?? "-", frames[at].place.map(String.init) ?? "-", frames[at].note)) }
}

// The same reading with fewer frames, from each frame it can begin with.

let upper = Int(band.lowerBound * Double(height)), lower = Int(band.upperBound * Double(height))
/// The rows of a list's page that the frames show.
func shown(_ list: String, by those: [Int]) -> IndexSet {
    those.filter { frames[$0].list == list }.compactMap { frames[$0].place }.reduce(into: IndexSet()) { $0.insert(integersIn: $1 + upper..<$1 + lower) }
}
if thin {
    let full = frames
    for at in frames.indices { frames[at].list = headed[at] }
    let read = page.filter { full[$0].place != nil }
    let runs = [1, 2, 3, 5, 10, 20].map { step in (step, (0..<step).map { phase in placement(of: read.filter { $0 % step == phase }, byPixels: false) }) }
    frames = full
    for (step, phases) in runs {
        var whole = 0, astray = 0, lost = 0, all = 0
        for (phase, found) in phases.enumerated() {
            for list in lists {
                let own = found.filter { $0.value.list == list }
                // Places are counted from the first frame of the list, so they are compared after taking its place away.
                let first = own.first { $0.value.note == "first" }.flatMap { frames[$0.key].place } ?? 0
                let wrong = own.filter { frames[$0.key].list != list || abs(frames[$0.key].place! - first - $0.value.place) > 10 }.count
                astray += wrong
                // The list has to be shown without a gap, from its first screen to its last line.
                let page = shown(list, by: read), lines = read.filter { frames[$0].list == list }.flatMap { at in frames[at].lines.filter { band.contains($0.y) }.map { frames[at].place! + Int($0.y * Double(height)) } }
                guard let last = lines.max(), let start = page.first else { continue }
                all += 1
                if wrong == 0, shown(list, by: Array(own.keys)).contains(integersIn: max(start, first + upper)..<last) { whole += 1 }
            }
            lost += read.filter { $0 % step == phase }.count - found.count
        }
        print(String(format: "thinned    %5.2f a second: %d of %d lists whole, %d frames lost, %d misplaced", (fps ?? 1) / Double(step), whole, all, lost, astray))
    }
}

// The pictures.

try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
for list in lists {
    let own = page.filter { frames[$0].list == list && frames[$0].place != nil }
    func rows(_ at: Int) -> [Int] { frames[at].lines.filter { band.contains($0.y) }.map { frames[at].place! + Int($0.y * Double(height)) } }
    let rowsOfTabs = own.flatMap { at in frames[at].lines.filter { ($0.text == "Attack" || $0.text == "Defense") && band.contains($0.y) }.map { frames[at].place! + Int($0.y * Double(height)) } }
    // An item screen has no tabs: it begins where the frame highest up begins.
    let top = item ? own.compactMap { frames[$0].place }.min().map { $0 + upper } : rowsOfTabs.min().map { $0 - height / 32 }
    guard let start = top, let last = own.flatMap(rows).max() else { print("\(list): not in the frames"); continue }
    let end = last + height / 22
    // Each strip: the frame, and the row of the page where it begins.
    var strips: [(at: Int, from: Int)] = []
    var reached = start
    while reached < end {
        // The phone's notifications come down over the top fifth of the screen, so a frame is used from below it when
        // others show those rows. Under it, a tenth of the height is left to find a good seam in.
        let usable = strips.isEmpty && !item ? own.filter { tabs(in: frames[$0].lines).map(band.contains) ?? false } : own
        let fits = [height * 3 / 10, height / 5, upper].lazy.map { clear in
            usable.filter { frames[$0].place! + (strips.isEmpty ? min(clear, height / 5) : clear) <= reached && frames[$0].place! + lower > reached }
        }.first { !$0.isEmpty }
        guard let at = fits?.max(by: { frames[$0].place! < frames[$1].place! }) else { break }
        let place = frames[at].place!
        var from = start
        if let before = strips.last {
            let thick = height / 300, clear = place + height / 5
            let rows = max(before.from + 1, clear < reached - thick ? clear : place + upper)..<reached
            from = stride(from: rows.lowerBound, to: max(rows.upperBound - thick, rows.lowerBound + 1), by: 1).min {
                difference(frames[before.at], frames[before.at].place!, frames[at], place, top: $0, rows: thick)
                    < difference(frames[before.at], frames[before.at].place!, frames[at], place, top: $1, rows: thick)
            } ?? reached
        }
        strips.append((at, from))
        reached = place + lower
    }
    let total = min(reached, end) - start
    guard let first = try await picture(frames[own[0]].time),
          let context = CGContext(data: nil, width: first.width, height: total, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { continue }
    for (number, strip) in strips.enumerated() {
        let until = number + 1 < strips.count ? strips[number + 1].from : start + total
        guard let image = try await picture(frames[strip.at].time),
              let part = image.cropping(to: CGRect(x: 0, y: strip.from - frames[strip.at].place!, width: image.width, height: until - strip.from)) else { continue }
        context.draw(part, in: CGRect(x: 0, y: start + total - until, width: part.width, height: part.height))
    }
    let file = try guarded(target.appendingPathComponent("\(list).png").path)
    guard let whole = context.makeImage(), let data = NSBitmapImageRep(cgImage: whole).representation(using: .png, properties: [:]) else { continue }
    try data.write(to: file)
    print("\(list): \(first.width) x \(total), \(strips.count) strips from " + strips.map { String(format: "%.2f", frames[$0.at].time) }.joined(separator: " ")
        + ", seams at " + strips.dropFirst().map { String($0.from - start) }.joined(separator: " ")
        + String(format: ", %.1f MB in memory, %.1f MB as a file", Double(first.width * total * 4) / 1e6, Double(data.count) / 1e6))
}
