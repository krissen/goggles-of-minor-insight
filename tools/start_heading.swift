// Draws the heading of Start with the three ways to set the rest of the app's full name under or beside Goggles, on a
// narrow and a wide phone in the game's look, and the recommended one with the longest status text in Swedish and with
// larger text sizes of the phone. The text block is centred beside the logo when it is no taller, else starts at the
// logo's top. Prints, measured in each heading's pixels, how far below the logo's top the first letter begins and how
// far the last line ends below it, and how wide the one-line variant is. Without a simulator:
//
//   swiftc -parse-as-library -o local/start_heading tools/mock_kit.swift tools/start_heading.swift
//   local/start_heading local/start-heading.png                             (run from the repository root)
//
// The margins are this tool's: 16 points on each side of a plain list's row on the narrow phone, 20 on the wide one.

import AppKit
import SwiftUI

private let phones: [(name: String, width: CGFloat, margin: CGFloat)] = [("iPhone SE", 375, 16), ("iPhone 17 Pro Max", 440, 20)]
private let rest = "of Minor Insight"
/// The phone's text sizes drawn for the recommended variant: the points of title2, footnote and caption2 at each.
private let sizes: [(name: String, name22: CGFloat, status: CGFloat, small: CGFloat)] = [
    ("default", 22, 13, 11), ("xxxLarge", 28, 19, 17), ("accessibility5", 56, 44, 40)]
/// The longest fixed status there is; what was read from screenshots can be longer still.
private let longest = "Det här bygget saknar föremålskatalog. Se Building i README."
private let recommended = Variant.a

private enum Variant: String, CaseIterable {
    case a = "A. Own line, heading typeface 11 pt. Goggles 22 pt, status 13 pt."
    case b = "B. Same line and baseline, heading typeface 13 pt. Goggles 22 pt, status 13 pt."
    case c = "C. Own line, body typeface 11 pt, dimmed. Goggles 22 pt, status 13 pt."
}

private struct Heading: View {
    let variant: Variant
    var status = "Idle"
    var size = sizes[0]
    /// Keeps each part of the name whole on one line, made smaller where it must.
    var shrinks = false
    let width, margin: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(nsImage: NSImage(contentsOfFile: "App/Assets.xcassets/Logo.imageset/logo-dark.png") ?? NSImage())
                .interpolation(.none).resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
            // Lines drawn closer than the typefaces set them, so that three fit beside the logo.
            VStack(alignment: .leading, spacing: -2) {
                switch variant {
                case .a: name; Text(rest).font(Game.heading(size.small)).lineLimit(shrinks ? 1 : nil).minimumScaleFactor(shrinks ? 0.5 : 1)
                case .b: HStack(alignment: .firstTextBaseline, spacing: 6) { name; Text(rest).font(Game.heading(size.status)) }.lineLimit(1)
                case .c: name; Text(rest).font(Game.text(size.small)).foregroundStyle(.secondary)
                }
                Text(status).font(Game.text(size.status)).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 56)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, margin).padding(.vertical, 12).frame(width: width).background(.black)
    }

    private var name: some View {
        Text("Goggles").font(Game.heading(size.name22)).lineLimit(shrinks ? 1 : nil).minimumScaleFactor(shrinks ? 0.5 : 1)
    }
}

private struct Sheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Variant.allCases, id: \.self) { variant in
                Text(variant.rawValue).font(.system(size: 15, weight: .semibold)).padding(.top, 10)
                row(variant)
            }
            Text("\(String(recommended.rawValue.prefix(1))), recommended, with the longest status in Swedish").font(.system(size: 15, weight: .semibold)).padding(.top, 10)
            row(recommended, status: longest)
            Text("\(String(recommended.rawValue.prefix(1))) with a line at the top of the logo").font(.system(size: 15, weight: .semibold)).padding(.top, 10)
            row(recommended, status: longest, line: true)
            ForEach(sizes.dropFirst(), id: \.name) { size in
                Text("\(String(recommended.rawValue.prefix(1))) at text size \(size.name): \(Int(size.name22)), \(Int(size.small)) and \(Int(size.status)) pt").font(.system(size: 15, weight: .semibold)).padding(.top, 10)
                row(recommended, size: size)
            }
            Text("\(String(recommended.rawValue.prefix(1))) at accessibility5, each part of the name kept on one line and made smaller").font(.system(size: 15, weight: .semibold)).padding(.top, 10)
            row(recommended, size: sizes[2], shrinks: true)
        }
    }

    private func row(_ variant: Variant, status: String = "Idle", size: (name: String, name22: CGFloat, status: CGFloat, small: CGFloat) = sizes[0], line: Bool = false,
                     shrinks: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(phones, id: \.name) { phone in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(phone.name), \(Int(phone.width)) points").font(.system(size: 13))
                    Heading(variant: variant, status: status, size: size, shrinks: shrinks, width: phone.width, margin: phone.margin)
                        .overlay(alignment: .top) { if line { Color.red.frame(height: 0.5).offset(y: 12) } }
                }
            }
        }
    }
}

/// The first row with anything drawn in it, of the logo and of the text beside it, and the text's last: in points.
@MainActor private func measure(_ heading: Heading) -> (top: CGFloat, height: CGFloat) {
    let renderer = ImageRenderer(content: heading.foregroundStyle(.white).environment(\.colorScheme, .dark))
    renderer.scale = 4
    let picture = NSBitmapImageRep(cgImage: renderer.cgImage!)
    func rows(_ from: CGFloat, _ to: CGFloat) -> [Int] {
        (0..<picture.pixelsHigh).filter { y in
            (Int(from * 4)..<Int(to * 4)).contains { x in (picture.colorAt(x: x, y: y)?.brightnessComponent ?? 0) > 0.03 }
        }
    }
    let logo = rows(heading.margin, heading.margin + 56), text = rows(heading.margin + 68, heading.width)
    return (CGFloat(text.first! - logo.first!) / 4, CGFloat(text.last! + 1 - logo.first!) / 4)
}

@main struct StartHeading {
    @MainActor static func main() {
        draw("start_heading") {
            func wide(_ text: String, _ size: CGFloat) -> CGFloat {
                (text as NSString).size(withAttributes: [.font: NSFont(name: "CinzelDecorative-Bold", size: size)!]).width
            }
            for phone in phones {
                let line = wide("Goggles", 22) + 6 + wide(rest, 13)
                let room = phone.width - 2 * phone.margin - 56 - 12
                print("\(phone.name): B: \(Int(line.rounded(.up))) of \(Int(room)) points, \(line <= room ? "fits" : "does not fit")")
            }
            var drawn = Variant.allCases.map { ($0, "Idle", sizes[0]) }
            drawn += [(recommended, longest, sizes[0])] + sizes.dropFirst().map { (recommended, "Idle", $0) }
            drawn += Variant.allCases.filter { $0 != recommended }.map { ($0, longest, sizes[0]) }
            for (variant, status, size) in drawn {
                for phone in phones {
                    let found = measure(Heading(variant: variant, status: status, size: size, width: phone.width, margin: phone.margin))
                    print("\(variant.rawValue.prefix(1)) \(size.name) \(status == longest ? "longest" : "Idle") \(Int(phone.width)): "
                        + "the text begins \(found.top) pt below the logo's top and ends \(found.height) pt below it")
                }
            }
            return Sheet()
        }
    }
}
