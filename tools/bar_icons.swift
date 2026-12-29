// Draws the keyboard's name key with its icon, as it is and in variants, light and dark, and every outcome's icon
// with what VoiceOver says, to one picture:
//
//   swiftc -parse-as-library -o local/bar_icons Sources/GogglesCore/KeyboardText.swift tools/bar_icons.swift
//   local/bar_icons local/bar-icons.png
//
// The symbols are the system's, the same that the keyboard draws; the bar around them is only a sketch.

import AppKit

@main enum BarIcons {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: bar_icons PICTURE.png"
        if arguments.contains("-h") || arguments.contains("--help") { return print(usage) }
        guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
            print(usage)
            exit(2)
        }
        // Names as the phone showed them, one for each of the icons that were hard to tell from the name.
        let names: [(String, ItemOutcome)] = [("190% Arisen Qatvanga", .assessed), ("Celestial Lute", .celestial),
                                              ("Enchanted Heimdall's Shield", .random), ("Broken Bag of Tricks", .unassessable)]
        let variants = ["today: icon beside the name", "a: a field of its own, a line between, outside the key",
                        "b: a field of its own, a badge", "c: icon at the key's left edge, name centred"]
        let others = ["minus", "circle.slash", "nosign", "circle.dashed"]
        // A phone's width in points for each look, light and dark.
        let (width, bar, block) = (402.0, 46.0, 30.0 + 4 * 46.0)
        let size = NSSize(width: 2 * width, height: block * Double(variants.count) + 90 + 46 * Double(ItemOutcome.allCases.count))
        let picture = NSImage(size: size, flipped: true) { all in
            NSColor.white.setFill()
            all.fill()
            func text(_ string: String, at point: NSPoint, size: CGFloat, _ colour: NSColor, centredIn key: NSRect? = nil) {
                let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size), .foregroundColor: colour]
                let long = (string as NSString).size(withAttributes: attributes)
                let at = key.map { NSPoint(x: $0.midX - long.width / 2, y: $0.midY - long.height / 2) } ?? point
                (string as NSString).draw(at: at, withAttributes: attributes)
            }
            func icon(_ name: String, centre: NSPoint, _ colour: NSColor) {
                let look = NSImage.SymbolConfiguration(pointSize: 17, weight: .regular).applying(.init(hierarchicalColor: colour))
                guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
                symbol.draw(in: NSRect(x: centre.x - symbol.size.width / 2, y: centre.y - symbol.size.height / 2, width: symbol.size.width, height: symbol.size.height),
                            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            func box(_ rect: NSRect, _ colour: NSColor) {
                colour.setFill()
                NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            }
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
                        let clear = NSRect(x: left + 4, y: y, width: 70, height: 38)
                        box(clear, key)
                        text("Clear", at: .zero, size: 16, ink, centredIn: clear)
                        var field = NSRect(x: left + 80, y: y, width: width - 84, height: 38)
                        switch number {
                        case 0:
                            box(field, key)
                            let long = (name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 16)]).width
                            icon(outcome.symbol, centre: NSPoint(x: field.midX - long / 2 - 8, y: field.midY), ink)
                            text(name, at: .zero, size: 16, ink, centredIn: field.offsetBy(dx: 12, dy: 0))
                            continue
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
                text("for \"nothing to assess\": " + others.joined(separator: ", "), at: NSPoint(x: left + 8, y: y), size: 13, faint)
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
        guard let tiff = picture.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { exit(1) }
        let check = Process(), answer = Pipe()
        check.executableURL = URL(fileURLWithPath: "/bin/sh")
        check.arguments = [URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("guard_write.sh").path, arguments[0]]
        check.standardOutput = answer
        try check.run()
        let printed = answer.fileHandleForReading.readDataToEndOfFile()
        check.waitUntilExit()
        if check.terminationStatus != 0 { exit(1) }
        try png.write(to: URL(fileURLWithPath: String(decoding: printed.dropLast(), as: UTF8.self)))
    }
}
