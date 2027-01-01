// Draws the keyboard's name key with its icon, as it is and in variants, light and dark, and every outcome's icon
// with what VoiceOver says, to one picture:
//
//   swiftc -parse-as-library -o local/bar_icons Sources/GogglesCore/KeyboardText.swift tools/bar_icons.swift
//   local/bar_icons local/bar-icons.png
//
//   local/bar_icons --corner SHOT.png TOP NAMES.txt FOLDER
//
// The second draws the bar's ends against the keyboard's rounded background (#130): a screenshot of the keyboard beside
// the mock of it, the variants four to a picture, and the corner enlarged. TOP is the pixel row in the screenshot where
// the background begins, NAMES.txt the names to measure, one to a line. It prints how far the mock is from the screenshot,
// and for each variant the distance to the curve and how much of the names the key holds.
//
// The symbols are the system's, the same that the keyboard draws; the bar around them is only a sketch.

import AppKit
import SwiftUI

@main enum BarIcons {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: bar_icons PICTURE.png\n       bar_icons --corner SHOT.png TOP NAMES.txt FOLDER"
        if arguments.contains("-h") || arguments.contains("--help") { return print(usage) }
        if arguments.first == "--corner", arguments.count == 5, let top = Double(arguments[2]) {
            return try Corner.run(shot: arguments[1], top: top, names: arguments[3], folder: arguments[4])
        }
        guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
            print(usage)
            exit(2)
        }
        // Names as the phone showed them, one for each of the icons that were hard to tell from the name.
        let names: [(String, ItemOutcome)] = [("190% Arisen Qatvanga", .assessed), ("Celestial Lute", .celestial),
                                              ("Enchanted Heimdall's Shield", .random), ("Broken Bag of Tricks", .unassessable)]
        let variants = ["today: a field of its own, outside the key", "a: a field of its own, a line between, outside the key",
                        "b: a field of its own, a badge", "c: icon at the key's left edge, name centred"]
        let others = ["minus", "circle.slash", "nosign", "circle.dashed"]
        // A phone's width in points for each look, light and dark.
        let (width, bar, block) = (402.0, 46.0, 30.0 + 4 * 46.0)
        let size = NSSize(width: 2 * width, height: block * Double(variants.count) + 90 + 46 * Double(ItemOutcome.allCases.count))
        let picture = NSImage(size: size, flipped: true) { all in
            NSColor.white.setFill()
            all.fill()
            for (side, dark) in [false, true].enumerated() {
                let left = Double(side) * width
                let ground = NSColor(white: dark ? 0.17 : 0.82, alpha: 1), key = NSColor(white: dark ? 0.27 : 1, alpha: 1)
                let ink: NSColor = dark ? .white : .black, faint = NSColor(white: dark ? 0.55 : 0.45, alpha: 1)
                ground.setFill()
                NSRect(x: left, y: 0, width: width, height: size.height).fill()
                for (number, variant) in variants.enumerated() {
                    let top = Double(number) * block
                    text(variant, at: NSPoint(x: left + 8, y: top + 8), size: 13, faint)
                    for (line, (name, outcome)) in names.enumerated() {
                        let y = top + 30 + Double(line) * bar
                        let clear = NSRect(x: left + 12, y: y, width: 70, height: 38)
                        box(clear, key)
                        text("Clear", at: .zero, size: 16, ink, centredIn: clear)
                        var field = NSRect(x: left + 88, y: y, width: width - 100, height: 38)
                        switch number {
                        case 0:
                            // As built: a field 30 wide and 6 from the key.
                            icon(outcome.symbol, centre: NSPoint(x: field.minX + 15, y: field.midY), ink)
                            field = NSRect(x: field.minX + 36, y: y, width: field.width - 36, height: 38)
                            box(field, key)
                        case 1:
                            icon(outcome.symbol, centre: NSPoint(x: field.minX + 15, y: field.midY), ink)
                            faint.setFill()
                            NSRect(x: field.minX + 32, y: y + 6, width: 1, height: 26).fill()
                            field = NSRect(x: field.minX + 39, y: y, width: field.width - 39, height: 38)
                            box(field, key)
                        case 2:
                            box(NSRect(x: field.minX, y: y, width: 38, height: 38), NSColor(white: dark ? 0.45 : 0.68, alpha: 1))
                            icon(outcome.symbol, centre: NSPoint(x: field.minX + 19, y: field.midY), ink)
                            field = NSRect(x: field.minX + 44, y: y, width: field.width - 44, height: 38)
                            box(field, key)
                        default:
                            box(field, key)
                            icon(outcome.symbol, centre: NSPoint(x: field.minX + 18, y: field.midY), faint)
                        }
                        text(name, at: .zero, size: 16, ink, centredIn: field)
                    }
                }
                var y = block * Double(variants.count) + 8
                text("nothing to assess: " + others.joined(separator: ", "), at: NSPoint(x: left + 8, y: y), size: 13, faint)
                for (number, symbol) in others.enumerated() { icon(symbol, centre: NSPoint(x: left + 30 + Double(number) * 60, y: y + 40), ink) }
                y += 70
                for outcome in ItemOutcome.allCases {
                    icon(outcome.symbol, centre: NSPoint(x: left + 22, y: y + 19), ink)
                    text("\(outcome.spoken)  (\(outcome.symbol))", at: NSPoint(x: left + 44, y: y + 10), size: 14, ink)
                    y += 46
                }
            }
            return true
        }
        try write(picture, to: arguments[0])
    }
}

private func text(_ string: String, at point: NSPoint, size: CGFloat, _ colour: NSColor, centredIn key: NSRect? = nil) {
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size), .foregroundColor: colour]
    let long = (string as NSString).size(withAttributes: attributes)
    let at = key.map { NSPoint(x: $0.midX - long.width / 2, y: $0.midY - long.height / 2) } ?? point
    (string as NSString).draw(at: at, withAttributes: attributes)
}

private func icon(_ name: String, centre: NSPoint, _ colour: NSColor) {
    let look = NSImage.SymbolConfiguration(pointSize: 17, weight: .regular).applying(.init(hierarchicalColor: colour))
    guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
    symbol.draw(in: NSRect(x: centre.x - symbol.size.width / 2, y: centre.y - symbol.size.height / 2, width: symbol.size.width, height: symbol.size.height),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

private func box(_ rect: NSRect, _ colour: NSColor) {
    colour.setFill()
    NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
}

/// The picture at `scale` pixels to a point, whatever screen the Mac has.
private func bitmap(_ picture: NSImage, scale: Double) -> NSBitmapImageRep {
    let size = picture.size
    let made = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int((size.width * scale).rounded()), pixelsHigh: Int((size.height * scale).rounded()),
                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    made.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: made)
    picture.draw(in: NSRect(origin: .zero, size: size))
    NSGraphicsContext.restoreGraphicsState()
    return made
}

private func write(_ picture: NSImage, to path: String, scale: Double = 2) throws {
    guard let png = bitmap(picture, scale: scale).representation(using: .png, properties: [:]) else { exit(1) }
    let check = Process(), answer = Pipe()
    check.executableURL = URL(fileURLWithPath: "/bin/sh")
    check.arguments = [URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("guard_write.sh").path, path]
    check.standardOutput = answer
    try check.run()
    let printed = answer.fileHandleForReading.readDataToEndOfFile()
    check.waitUntilExit()
    if check.terminationStatus != 0 { exit(1) }
    try png.write(to: URL(fileURLWithPath: String(decoding: printed.dropLast(), as: UTF8.self)))
}

/// The bar's ends against the rounded background, which the system draws: #130.
private enum Corner {
    /// How the bar is laid out: its distance from the sides, its outer upper corners and how far it is moved down.
    struct Bar {
        var name: String, inset = 12.0, radius = 6.0, down = 0.0
    }
    // The system's background begins this far above the keyboard's own view; read from the screenshot of an iPhone 16 Pro.
    static let above = 16.7
    static let variants = [Bar(name: "today"), Bar(name: "a: as wide as the keys", inset: 4),
                           Bar(name: "b: outer corners rounded", inset: 4, radius: 16), Bar(name: "c: lower", inset: 4, down: 5)]
    static let (height, gap, key) = (38.0, 11.0, 43.0)
    static func top(_ bar: Bar) -> Double { above + 8 + bar.down }
    static var rows: Double { above + 8 + height + gap }

    /// The background, its top edge at `y`.
    static func ground(_ width: Double, radius: Double, y: Double = 0) -> CGPath {
        RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: CGRect(x: 0, y: y, width: width, height: 340)).cgPath
    }

    /// How far in from the side the background begins at each tenth of a point from its top.
    static func curve(radius: Double) -> [(x: Double, y: Double)] {
        let path = ground(400, radius: radius)
        return (1...600).map { step in
            let y = Double(step) / 10
            var (out, inside) = (-0.01, 200.0)
            while inside - out > 0.005 {
                let middle = (out + inside) / 2
                if path.contains(CGPoint(x: middle, y: y)) { inside = middle } else { out = middle }
            }
            return (inside, y)
        }
    }

    /// The name key and Clear. The outer upper corner of each end is the bar's own.
    static func parts(_ bar: Bar, width: Double, clear: Bool) -> (clear: NSRect?, icon: NSPoint, name: NSRect) {
        let y = top(bar), left = bar.inset + (clear ? 76 : 0)
        return (clear ? NSRect(x: bar.inset, y: y, width: 70, height: height) : nil, NSPoint(x: left + 15, y: y + height / 2),
                NSRect(x: left + 36, y: y, width: width - bar.inset - left - 36, height: height))
    }

    static func end(_ rect: NSRect, left: Double, right: Double) -> NSBezierPath {
        NSBezierPath(cgPath: UnevenRoundedRectangle(topLeadingRadius: left, bottomLeadingRadius: 6, bottomTrailingRadius: 6, topTrailingRadius: right,
                                                    style: .circular).path(in: rect).cgPath)
    }

    static func draw(_ bar: Bar, width: Double, clear: Bool, dark: Bool, radius: Double, name: String, at origin: NSPoint) {
        NSGraphicsContext.saveGraphicsState()
        let move = NSAffineTransform()
        move.translateX(by: origin.x, yBy: origin.y)
        move.concat()
        // The colours of KeyboardViewController. The light background is a guess: the screenshot is of the dark one.
        let acting = NSColor(white: dark ? 0.27 : 1, alpha: 1), typing = NSColor(white: dark ? 0.42 : 1, alpha: 1)
        let ink: NSColor = dark ? .white : .black
        NSColor(white: dark ? 0.133 : 0.82, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: -12, width: width, height: rows + key + 20)).addClip()
        NSBezierPath(cgPath: ground(width, radius: radius)).fill()
        let parts = Self.parts(bar, width: width, clear: clear)
        acting.setFill()
        if let clear = parts.clear {
            end(clear, left: bar.radius, right: 6).fill()
            text("Clear", at: .zero, size: 16, ink, centredIn: clear)
        }
        icon(ItemOutcome.assessed.symbol, centre: parts.icon, ink)
        acting.setFill()
        end(parts.name, left: 6, right: bar.radius).fill()
        text(held(name, in: parts.name.width), at: .zero, size: 16, ink, centredIn: parts.name)
        let letters = "qwertyuiopå", each = (width - 8 - 60) / 11
        for (number, letter) in letters.enumerated() {
            let rect = NSRect(x: 4 + Double(number) * (each + 6), y: rows, width: each, height: key)
            box(rect, typing)
            text(String(letter), at: .zero, size: 24, ink, centredIn: rect)
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// The name as the key shows it: whole, or with its middle cut out.
    static func held(_ name: String, in width: Double) -> String {
        func fits(_ string: String) -> Bool { (string as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 16)]).width <= width }
        guard !fits(name) else { return name }
        let most = (0..<name.count).last { fits(name.prefix(($0 + 1) / 2) + "…" + name.suffix($0 / 2)) } ?? 0
        return name.prefix((most + 1) / 2) + "…" + name.suffix(most / 2)
    }

    /// The shortest way from the key's outer upper corner, and from the middle of its rounding, to the curve.
    static func distances(_ bar: Bar, _ curve: [(x: Double, y: Double)]) -> (corner: Double, middle: Double) {
        func way(_ angle: Double) -> Double {
            let x = bar.inset + bar.radius * (1 - cos(angle)), y = top(bar) + bar.radius * (1 - sin(angle))
            return curve.map { hypot($0.x - x, $0.y - y) }.min()!
        }
        return ((0...90).map { way(Double($0) * .pi / 180) }.min()!, way(.pi / 4))
    }

    /// How far in from the right side the background begins, for each row from its top; in points. Read in green, since
    /// what the game shows beside the curve is red.
    static func trace(_ image: NSBitmapImageRep, top: Double, scale: Double) -> [(x: Double, y: Double)] {
        (1...40).map { y in
            let row = Int((top + Double(y) * scale).rounded())
            let first = (0..<image.pixelsWide).first { (image.colorAt(x: image.pixelsWide - 1 - $0, y: row)?.greenComponent ?? 0) > 0.08 }
            return (Double(first ?? 0) / scale, (Double(row) - top) / scale)
        }
    }

    /// Where the bar's key and the first row of keys begin and end, down a column where there are no letters; in points.
    static func edges(_ image: NSBitmapImageRep, top: Double, scale: Double) -> [Double] {
        let column = Int(372 * scale)
        func light(_ row: Int) -> Bool { (image.colorAt(x: column, y: row)?.brightnessComponent ?? 0) > 0.2 }
        let first = Int(top + 12 * scale)
        return (first..<min(Int(top + (rows + key + 4) * scale), image.pixelsHigh)).filter { light($0) != light($0 - 1) }.map { (Double($0) - top) / scale }
    }

    static func sheet(_ width: Double, _ height: Double, _ body: @escaping () -> Void) -> NSImage {
        NSImage(size: NSSize(width: width, height: height), flipped: true) { all in
            NSColor.black.setFill()
            all.fill()
            body()
            return true
        }
    }

    static func run(shot: String, top: Double, names: String, folder: String) throws {
        guard let data = FileManager.default.contents(atPath: shot), let image = NSBitmapImageRep(data: data) else {
            print("not a picture: \(shot)")
            exit(1)
        }
        let names = try String(contentsOfFile: names, encoding: .utf8).split(separator: "\n").map(String.init)
        guard let longest = names.max(by: { $0.count < $1.count }) else {
            print("no names")
            exit(1)
        }
        // The one phone that there is a screenshot of, in points.
        let phone = 402.0, scale = Double(image.pixelsWide) / phone
        func places(_ value: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", value) }

        let seen = trace(image, top: top, scale: scale)
        func off(_ radius: Double) -> Double {
            let curve = Self.curve(radius: radius)
            return (seen.map { point in pow(curve[min(max(Int((point.y * 10).rounded()) - 1, 0), 599)].x - point.x, 2) }.reduce(0, +) / Double(seen.count)).squareRoot()
        }
        let fits = stride(from: 20.0, through: 36, by: 0.5).map { ($0, off($0)) }
        let radius = fits.min { $0.1 < $1.1 }!.0
        print("curve: radius \(places(radius)) pt, \(places(off(radius), 2)) pt from the screenshot (root mean square over \(seen.count) rows)")
        let curve = Self.curve(radius: radius)

        let strip = rows + key + 20
        let mock = sheet(phone, strip) { draw(variants[0], width: phone, clear: false, dark: true, radius: radius, name: "96% Thor's Arc", at: NSPoint(x: 0, y: 12)) }
        let drawn = bitmap(mock, scale: scale)
        let pairs = zip(seen, trace(drawn, top: 12 * scale, scale: scale)).map { abs($0.x - $1.x) }
        print("background, mock against screenshot: at most \(places(pairs.max()!)) pt apart")
        print("bar and first row, screenshot: \(edges(image, top: top, scale: scale).map { places($0) })")
        print("bar and first row, mock:       \(edges(drawn, top: 12 * scale, scale: scale).map { places($0) })")
        try write(sheet(phone, 2 * strip + 60) {
            text("Screenshot, iPhone 16 Pro", at: NSPoint(x: 8, y: 4), size: 15, .white)
            let whole = NSImage(size: NSSize(width: phone, height: Double(image.pixelsHigh) / scale))
            whole.addRepresentation(image)
            let from = NSRect(x: 0, y: whole.size.height - (top / scale - 12 + strip), width: phone, height: strip)
            whole.draw(in: NSRect(x: 0, y: 26, width: phone, height: strip), from: from, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
            text("Mock of the same", at: NSPoint(x: 8, y: strip + 34), size: 15, .white)
            mock.draw(in: NSRect(x: 0, y: strip + 56, width: phone, height: strip), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        }, to: "\(folder)/shot-and-mock.png", scale: 3)

        print("\nvariant                       corner to curve   middle of corner to curve")
        let tried = variants + [2, 4, 6, 12].map { Bar(name: "\($0) in from the keys", inset: 4 + $0) }
            + [10, 19, 23].map { Bar(name: "b, radius \($0)", inset: 4, radius: $0) } + [2, 3].map { Bar(name: "c, \($0) lower", inset: 4, down: $0) }
        for bar in tried {
            let way = distances(bar, curve)
            print(bar.name.padding(toLength: 30, withPad: " ", startingAt: 0) + places(way.corner).padding(toLength: 18, withPad: " ", startingAt: 0) + places(way.middle))
        }

        print("\n\(names.count) names; the longest \(longest.count) characters: \(longest)")
        print("width  Clear  variant                      key pt  names cut  characters of the longest")
        for width in [375, 402, 440.0] {
            for clear in [false, true] {
                for bar in variants + [Bar(name: "4 in from the keys", inset: 8)] {
                    let room = parts(bar, width: width, clear: clear).name.width
                    let cut = names.filter { held($0, in: room) != $0 }.count, kept = held(longest, in: room)
                    print("\(Int(width))    \(clear ? "yes" : "no ")    " + bar.name.padding(toLength: 29, withPad: " ", startingAt: 0)
                        + places(room, 0).padding(toLength: 8, withPad: " ", startingAt: 0) + "\(cut)".padding(toLength: 11, withPad: " ", startingAt: 0)
                        + "\(kept == longest ? longest.count : kept.count - 1)")
                }
            }
        }

        for width in [375, phone] {
            for dark in [true, false] {
                for clear in [false, true] {
                    let each = strip + 26
                    let picture = sheet(width, each * Double(variants.count) + 24) {
                        text("\(Int(width)) pt, \(dark ? "dark" : "light"), \(clear ? "with" : "without") Clear", at: NSPoint(x: 8, y: 4), size: 13, .lightGray)
                        for (number, bar) in variants.enumerated() {
                            let y = 24 + Double(number) * each
                            text(bar.name, at: NSPoint(x: 8, y: y + 2), size: 15, .white)
                            draw(bar, width: width, clear: clear, dark: dark, radius: radius, name: clear ? longest : "96% Thor's Arc", at: NSPoint(x: 0, y: y + 36))
                        }
                    }
                    try write(picture, to: "\(folder)/variants-\(Int(width))-\(dark ? "dark" : "light")\(clear ? "-clear" : "").png", scale: 3)
                }
            }
        }
        // The upper right corner of each, three times as large.
        try write(sheet(phone, 2 * 246) {
            for (number, bar) in variants.enumerated() {
                let x = Double(number % 2) * 203, y = Double(number / 2) * 246
                text(bar.name, at: NSPoint(x: x + 6, y: y + 6), size: 14, .white)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: NSRect(x: x, y: y + 28, width: 199, height: 210)).addClip()
                let large = NSAffineTransform()
                large.translateX(by: x + 199 - 3 * phone, yBy: y + 34)
                large.scale(by: 3)
                large.concat()
                draw(bar, width: phone, clear: false, dark: true, radius: radius, name: "96% Thor's Arc", at: .zero)
                NSGraphicsContext.restoreGraphicsState()
            }
        }, to: "\(folder)/corners.png", scale: 3)
    }
}
