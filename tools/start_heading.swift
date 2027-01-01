// Draws the heading of Start with three ways to show the app's full name, on a narrow and a wide phone in the game's
// look, and the recommended one at the phone's larger text sizes. Goggles is set as the text size says and never made
// smaller; "of Minor Insight" gives way. Where Goggles alone does not fit beside the logo, the text goes under it.
// Prints, for every variant, width and text size, where the text and the second part of the name end up, and, measured
// in the pixels, how far below the logo's top the text beside it begins. Without a simulator:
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

private let rest = "of Minor Insight"
/// The longest fixed status there is; what was read from screenshots can be longer still.
private let longest = "Det här bygget saknar föremålskatalog. Se Building i README."

private enum Variant: String, CaseIterable {
    case a = "A. Under Goggles, heading typeface, one line, smaller when it must be"
    case b = "B. Beside Goggles when it fits, else under it as in A"
    case c = "C. Under Goggles, body typeface, dimmed, wraps when it must"
}
private let recommended = Variant.a

private func wide(_ text: String, _ size: CGFloat) -> CGFloat {
    (text as NSString).size(withAttributes: [.font: NSFont(name: "CinzelDecorative-Bold", size: size)!]).width.rounded(.up)
}

private struct Heading: View {
    let variant: Variant
    let phone: Screen
    var size = usual
    var status = "Idle"

    /// Goggles alone decides it.
    var under: Bool { wide("Goggles", size.title) > phone.room }
    var beside: Bool { variant == .b && !under && wide("Goggles", size.title) + 6 + wide(rest, size.status) <= phone.room }

    var body: some View {
        let layout = under ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            Image(nsImage: NSImage(contentsOfFile: "App/Assets.xcassets/Logo.imageset/logo-dark.png") ?? NSImage())
                .interpolation(.none).resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
            // Centred beside the logo when no taller than it, else from its top. Lines closer than the typefaces set them.
            VStack(alignment: .leading, spacing: -2) {
                if beside {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { name; Text(rest).font(Game.heading(size.status)).fixedSize() }
                } else {
                    name
                    if variant == .c {
                        Text(rest).font(Game.text(size.small)).foregroundStyle(.secondary)
                    } else {
                        Text(rest).font(Game.heading(size.small)).lineLimit(1).minimumScaleFactor(0.4)
                    }
                }
                Text(status).font(Game.text(size.status)).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: under ? nil : 56)
        }
        .padding(.horizontal, phone.margin).padding(.vertical, 12).frame(width: phone.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true).background(.black)
    }

    private var name: some View { Text("Goggles").font(Game.heading(size.title)).fixedSize() }

    /// Where things ended up, in words.
    var placed: String {
        let second = beside ? "beside Goggles, \(Int(size.status)) pt"
            : variant == .c ? "under it, \(Int(size.small)) pt"
            : "under it, \(Int(min(size.small, size.small * (under ? phone.width - 2 * phone.margin : phone.room) / wide(rest, size.small)))) pt"
        return "Goggles \(Int(size.title)) pt, \(Int(wide("Goggles", size.title))) of \(Int(phone.room)) pt, text \(under ? "UNDER the logo" : "beside the logo"); \(rest) \(second)"
    }
}

private struct Sheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                ForEach(phones, id: \.name) { Text("\($0.name), \(Int($0.width)) points").frame(width: $0.width, alignment: .leading) }
            }
            ForEach(Variant.allCases, id: \.self) { row($0.rawValue, $0) }
            let letter = String(recommended.rawValue.prefix(1))
            row("\(letter), recommended: the longest status in Swedish", recommended, status: longest)
            row("\(letter): a line at the top of the logo", recommended, status: longest, line: true)
            ForEach(large, id: \.name) { row("\(letter) at text size \($0.name)", recommended, size: $0) }
        }
        .font(.system(size: 17, weight: .semibold))
    }

    private func row(_ caption: String, _ variant: Variant, size: Size = usual, status: String = "Idle", line: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(caption).padding(.top, 10)
            HStack(alignment: .top, spacing: 16) {
                ForEach(phones, id: \.name) { phone in
                    Heading(variant: variant, phone: phone, size: size, status: status)
                        .overlay(alignment: .top) { if line { Color.red.frame(height: 1).offset(y: 12) } }
                }
            }
        }
    }
}

/// How far below the logo's top the first row with anything drawn beside it is, in points.
@MainActor private func below(_ heading: Heading) -> CGFloat {
    let renderer = ImageRenderer(content: heading.foregroundStyle(.white).environment(\.colorScheme, .dark))
    renderer.scale = 4
    let picture = NSBitmapImageRep(cgImage: renderer.cgImage!)
    func top(_ from: CGFloat, _ to: CGFloat) -> Int {
        (0..<picture.pixelsHigh).first { y in
            (Int(from * 4)..<Int(to * 4)).contains { x in (picture.colorAt(x: x, y: y)?.brightnessComponent ?? 0) > 0.03 }
        }!
    }
    let margin = heading.phone.margin
    return CGFloat(top(margin + 68, heading.phone.width) - top(margin, margin + 56)) / 4
}

@main struct StartHeading {
    @MainActor static func main() {
        draw("start_heading") {
            for variant in Variant.allCases {
                for phone in phones {
                    for size in sizes {
                        let heading = Heading(variant: variant, phone: phone, size: size)
                        let top = heading.under ? "" : "; text begins \(below(heading)) pt below the logo's top"
                        print("\(variant.rawValue.prefix(1)) \(Int(phone.width)) \(size.name): \(heading.placed)\(top)")
                    }
                }
            }
            return Sheet()
        }
    }
}
