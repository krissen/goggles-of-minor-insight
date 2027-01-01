// Replays screen recordings of the War page through the app's stop detector, and counts the stops it finds against
// those of a reading of every frame. Run from the repository root; needs ffmpeg:
//
//   swiftc -O -parse-as-library -o /tmp/replay_stops Sources/GogglesCore/Stops.swift tools/replay_stops.swift
//   /tmp/replay_stops <folder of recordings> <folder of tracks>
//
// The recordings are <name>.mp4, and a track is <name>-10.txt as tools/stitch_war.swift writes it with --fps 10:
// With --clip instead it takes one recording of the phone and says, for each stop the detector takes, when it is, how
// much it differs from the stop kept before, and how far the page has moved since then: a stop with no movement is
// one the page did not call for (a banner, a lit button, a figure that moves). The last figure is what differs of the two
// pages laid over each other, as a part of how much they vary themselves: under 0.7 for a page that is scrolled.
//
//   /tmp/replay_stops --clip REC.mov
//
// seconds, list and place on the page. A true stop is at least 0.2 s at one place. For each limit, step between
// looks and hold it prints the stops found, the picks outside any stop, and picks that fell in a stop already hit.
// It also prints how much looks of a still page and of a moving one differ.

import Foundation

private let (width, height) = (150, 326)
/// The rows compared: under the notification banner and above the round buttons, as in the app.
private let rows = Int(0.18 * Double(height))..<Int(0.875 * Double(height))

@main
struct Replay {
    static func main() throws {
        // -h and --help say how to run it; any other argument with "-" that is not known is refused, before anything is read or written.
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--clip" { return try clip(CommandLine.arguments[2]) }
        if let flag = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("-") }) {
            let help = !Set(CommandLine.arguments).isDisjoint(with: ["-h", "--help"])
            print("usage: replay_stops RECORDINGS TRACKS | --clip RECORDING")
            if !help { print("unknown argument \(flag)") }
            exit(help ? 0 : 2)
        }
        let args = CommandLine.arguments
        guard args.count == 3 else { fatalError("usage: replay_stops <recordings> <tracks>") }
        var found: [String: (hit: Int, stops: Int, outside: Int, again: Int)] = [:]
        for name in ["paused", "fought", "ongoing", "missed"] {
            let frames = try decode("\(args[1])/\(name).mp4")
            let track = try String(contentsOfFile: "\(args[2])/\(name)-10.txt", encoding: .utf8).split(separator: "\n").compactMap { line -> (t: Double, list: Substring, y: Int)? in
                let part = line.split(separator: " ")
                guard part.count > 2, let t = Double(part[0]), let y = Int(part[2]), part[1] == "attack" || part[1] == "defence" else { return nil }
                return (t, part[1], y)
            }
            var stops: [(from: Double, to: Double)] = [], i = 0
            while i < track.count {
                var j = i
                while j + 1 < track.count, track[j + 1].list == track[i].list, abs(track[j + 1].y - track[i].y) <= 1, track[j + 1].t - track[j].t < 0.15 { j += 1 }
                if track[j].t - track[i].t >= 0.19 { stops.append((track[i].t, track[j].t)); i = j + 1 } else { i += 1 }
            }
            differences(frames, stops: stops, name: name)
            for step in [0.1, 0.15, 0.25] {
                for limit in [0.003, 0.005, 0.01] {
                    for hold in [0.2, 0.25] {
                        let k = Int((step * 60).rounded())
                        var detector = StopDetector(limit: limit, hold: hold)
                        var hit = Set<Int>(), outside = 0, again = 0
                        for index in Swift.stride(from: 0, to: frames.count, by: k) {
                            let time = Double(index) / 60
                            guard detector.take(frames[index], at: time), time <= (track.last?.t ?? 0) else { continue }
                            if let s = stops.firstIndex(where: { time >= $0.from - 0.08 && time <= $0.to + 0.12 }) {
                                if !hit.insert(s).inserted { again += 1 }
                            } else {
                                outside += 1
                            }
                        }
                        let key = "step \(step) hold \(hold) limit \(limit)"
                        let was = found[key] ?? (0, 0, 0, 0)
                        found[key] = (was.hit + hit.count, was.stops + stops.count, was.outside + outside, was.again + again)
                    }
                }
            }
        }
        for (key, n) in found.sorted(by: { $0.key < $1.key }) {
            print("\(key): \(n.hit) of \(n.stops) stops, \(n.outside) picks outside a stop, \(n.again) second picks of a stop")
        }
    }

    /// The stops of one recording, looked at ten times a second as the app looks.
    private static func clip(_ path: String) throws {
        let frames = try decode(path)
        var detector = StopDetector(), before: (time: Double, grey: [UInt8])?
        var count = 0, unmoved = 0
        for index in Swift.stride(from: 0, to: frames.count, by: 6) {
            let time = Double(index) / 60, grey = frames[index]
            guard detector.take(grey, at: time) else { continue }
            count += 1
            guard let last = before else { print(String(format: "%6.1f s: first", time)); before = (time, grey); continue }
            // The page's movement: the shift up or down that makes the two pictures most alike, the top quarter left out.
            let skip = rows.count / 4
            func apart(_ shift: Int) -> Double {
                let from = max(skip, skip - shift), to = min(rows.count, rows.count - shift)
                return StopDetector.difference(Array(grey[(from * width)..<(to * width)]), Array(last.grey[((from + shift) * width)..<((to + shift) * width)]))
            }
            let best = (-150...150).min { apart($0) < apart($1) }!
            if best == 0 { unmoved += 1 }
            print(String(format: "%6.1f s: %.2f %% from the stop kept at %.1f s; the page moved %d of %d rows (%.2f %% left), %.2f %% unmoved; %.2f of its own variation", time,
                         StopDetector.difference(grey, last.grey) * 100, last.time, best, height, apart(best) * 100, apart(0) * 100,
                         StopDetector.change(from: last.grey, to: grey, width: width)))
            before = (time, grey)
        }
        print("\(count) stops, \(unmoved) with the page where it was")
    }

    /// Percentiles of the difference between frames a quarter of a second apart, inside one stop and across a scroll.
    private static func differences(_ frames: [[UInt8]], stops: [(from: Double, to: Double)], name: String) {
        var still: [Double] = [], moving: [Double] = []
        for index in 15..<frames.count {
            let (a, b) = (Double(index - 15) / 60, Double(index) / 60)
            let value = StopDetector.difference(frames[index - 15], frames[index]) * 100
            if stops.contains(where: { a >= $0.from && b <= $0.to }) { still.append(value) }
            else if !stops.contains(where: { b >= $0.from && a <= $0.to }) { moving.append(value) }
        }
        func at(_ values: [Double], _ part: Double) -> String {
            values.isEmpty ? "-" : String(format: "%.2f", values.sorted()[Int(Double(values.count - 1) * part)])
        }
        print("\(name): \(stops.count) stops; % of full scale at 0.25 s, still median \(at(still, 0.5)) p95 \(at(still, 0.95)) max \(at(still, 1)); between stops p5 \(at(moving, 0.05)) median \(at(moving, 0.5))")
    }

    private static func decode(_ path: String) throws -> [[UInt8]] {
        let ffmpeg = Process(), pipe = Pipe()
        ffmpeg.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        ffmpeg.arguments = ["ffmpeg", "-v", "error", "-i", path, "-an", "-vf", "fps=60,scale=\(width):\(height):flags=area,format=gray", "-f", "rawvideo", "-"]
        ffmpeg.standardOutput = pipe
        try ffmpeg.run()
        let data = try pipe.fileHandleForReading.readToEnd() ?? Data()
        ffmpeg.waitUntilExit()
        guard ffmpeg.terminationStatus == 0 else { fatalError("ffmpeg failed on \(path)") }
        return Swift.stride(from: 0, to: data.count - width * height + 1, by: width * height).map {
            [UInt8](data[($0 + rows.lowerBound * width)..<($0 + rows.upperBound * width)])
        }
    }
}
