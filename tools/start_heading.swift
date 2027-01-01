// Draws the heading of Start as App/Start.swift has it, the app's full name beside the logo, on a narrow and a wide
// phone in both looks and at the phone's larger text sizes. Goggles is set as the text size says and never made
// smaller; "of Minor Insight" gives way. Where Goggles alone does not fit beside the logo, the text goes under it.
// Prints, measured in the pixels, where the text ends up at every width and text size. Without a simulator:
//
//   swiftc -parse-as-library -o local/start_heading tools/mock_kit.swift tools/start_heading.swift
//   local/start_heading local/start-heading.png                             (run from the repository root)
//
// The margins are this tool's: 16 points on each side of a plain list's row on the narrow phone, 20 on the wide one.
// The sizes are the points of title2, footnote and caption2 in Apple's table, not read from a phone.

import AppKit
import SwiftUI

private struct Screen {
    let name: String
    let width, margin: CGFloat
    /// Beside the logo, which is 56 points wide with 12 to the text.
    var room: CGFloat { width - 2 * margin - 68 }
}
private let phones = [Screen(name: "iPhone SE", width: 375, margin: 16), Screen(name: "iPhone 17 Pro Max", width: 440, margin: 20)]

private struct Size {
    let name: String
    let title, status, small: CGFloat
}
private let sizes: [Size] = zip(["xSmall", "small", "medium", "large", "xLarge", "xxLarge", "xxxLarge", "accessibility1", "accessibility2", "accessibility3", "accessibility4", "accessibility5"],
    [(19, 12, 11), (20, 12, 11), (21, 12, 11), (22, 13, 11), (24, 15, 13), (26, 17, 15), (28, 19, 17), (34, 23, 20), (39, 27, 24), (44, 33, 29), (50, 38, 34), (56, 44, 40)])
    .map { Size(name: $0, title: CGFloat($1.0), status: CGFloat($1.1), small: CGFloat($1.2)) }
private let usual = sizes[3], large = [sizes[6], sizes[9], sizes[11]]

/// The longest fixed status there is; what was read from screenshots can be longer still.
private let longest = "Det här bygget saknar föremålskatalog. Se Building i README."

/// The layout of App/Start.swift, kept like it by hand.
private struct Heading: View {
    let phone: Screen
    var size = usual
    var status = "Idle"
    var game = true

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                logo
                titles.frame(minHeight: 56)
            }
            VStack(alignment: .leading, spacing: 8) {
                logo
                titles
            }
        }
        .padding(.horizontal, phone.margin).padding(.vertical, 12).frame(width: phone.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true).background(.black)
    }

    private var logo: some View {
        Image(nsImage: NSImage(contentsOfFile: "App/Assets.xcassets/Logo.imageset/logo-dark.png") ?? NSImage())
            .interpolation(.none).resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: -2) {
            Text("Goggles").font(game ? Game.heading(size.title) : .system(size: size.title))
            Text(verbatim: "of Minor Insight").font(game ? Game.heading(size.small) : .system(size: size.small))
                .lineLimit(1).minimumScaleFactor(0.4).frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
            Text(status).font(game ? Game.text(size.status) : .system(size: size.status)).foregroundStyle(.secondary)
                .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Sheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                ForEach(phones, id: \.name) { Text("\($0.name), \(Int($0.width)) points").frame(width: $0.width, alignment: .leading) }
            }
            row("The game's look")
            row("The system's look", game: false)
            row("The longest status in Swedish", status: longest)
            row("A line at the top of the logo", status: longest, line: true)
            ForEach(large, id: \.name) { row("Text size \($0.name)", size: $0) }
        }
        .font(.system(size: 17, weight: .semibold))
    }

    private func row(_ caption: String, size: Size = usual, status: String = "Idle", game: Bool = true, line: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(caption).padding(.top, 10)
            HStack(alignment: .top, spacing: 16) {
                ForEach(phones, id: \.name) { phone in
                    Heading(phone: phone, size: size, status: status, game: game)
                        .overlay(alignment: .top) { if line { Color.red.frame(height: 1).offset(y: 12) } }
                }
            }
        }
    }
}

/// The first row with anything drawn beside the logo, in points below the logo's top; nil when the text is under it.
@MainActor private func below(_ heading: Heading) -> CGFloat? {
    let renderer = ImageRenderer(content: heading.foregroundStyle(.white).environment(\.colorScheme, .dark))
    renderer.scale = 4
    let picture = NSBitmapImageRep(cgImage: renderer.cgImage!)
    func top(_ from: CGFloat, _ to: CGFloat) -> Int? {
        (0..<picture.pixelsHigh).first { y in
            (Int(from * 4)..<Int(to * 4)).contains { x in (picture.colorAt(x: x, y: y)?.brightnessComponent ?? 0) > 0.03 }
        }
    }
    let margin = heading.phone.margin, logo = top(margin, margin + 56)!
    // Nothing of the text is beside the logo's own rows when it is under it.
    guard let text = top(margin + 68, heading.phone.width), text < logo + 56 * 4 else { return nil }
    return CGFloat(text - logo) / 4
}

@main struct StartHeading {
    @MainActor static func main() {
        draw("start_heading") {
            for phone in phones {
                for size in sizes {
                    let found = below(Heading(phone: phone, size: size))
                    print("\(Int(phone.width)) \(size.name): " + (found.map { "text beside the logo, \($0) pt below its top" } ?? "text under the logo"))
                }
            }
            return Sheet()
        }
    }
}
