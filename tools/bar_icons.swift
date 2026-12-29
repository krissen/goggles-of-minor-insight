// Draws the keyboard's bar for each outcome of an item, with the icon and what VoiceOver says, to one picture:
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
        let rows = ItemOutcome.allCases
        let (width, row) = (760.0, 64.0)
        let size = NSSize(width: width, height: row * Double(rows.count))
        let picture = NSImage(size: size, flipped: true) { all in
            NSColor.white.setFill()
            all.fill()
            for (number, outcome) in rows.enumerated() {
                let top = Double(number) * row
                NSColor(white: 0.9, alpha: 1).setFill()
                NSBezierPath(roundedRect: NSRect(x: 12, y: top + 8, width: 420, height: row - 16), xRadius: 10, yRadius: 10).fill()
                let symbol = NSImage(systemSymbolName: outcome.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 24, weight: .regular))
                if let symbol {
                    symbol.draw(in: NSRect(x: 30, y: top + (row - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height),
                                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
                let name = outcome == .unread ? "Item not read" : "Arisen Qatvanga"
                (name as NSString).draw(at: NSPoint(x: 90, y: top + 20), withAttributes: [.font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.black])
                ("\(outcome.spoken)  (\(outcome.symbol))" as NSString).draw(at: NSPoint(x: 450, y: top + 22), withAttributes: [.font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.darkGray])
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
