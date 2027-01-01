// Draws the list of read items (issue #132) in the game's look, one picture a question, in the folder given:
//
//   swiftc -parse-as-library -o local/item_list_mock tools/mock_kit.swift tools/item_list_mock.swift
//   local/item_list_mock local/item-list                                     (run from the repository root)
//
// A mock to choose from, not the app's code. The items, qualities and levels are ones the app has read; the times,
// the days they fall on and which are on a wishlist are invented.

import AppKit
import SwiftUI

private struct Item {
    let quality: Int
    let name: String
    let level: Int
    let time: String
    var wished = false
    var label: String { "\(quality)% \(name)" }
}

private let today = [
    Item(quality: 192, name: "Arisen Banshee Robe", level: 1, time: "17:06"),
    Item(quality: 187, name: "Taranis Hood", level: 10, time: "17:02"),
    Item(quality: 188, name: "Lyonesse Crown", level: 10, time: "16:58"),
    Item(quality: 188, name: "Fey Banshee Veil", level: 10, time: "16:55"),
    Item(quality: 192, name: "Arisen Fey Plagued Helmet", level: 10, time: "16:41"),
    Item(quality: 191, name: "Beastfelled Cowl", level: 10, time: "16:40"),
    Item(quality: 182, name: "Heretic's Robe", level: 10, time: "13:12", wished: true),
    Item(quality: 196, name: "Serpent Arrows", level: 1, time: "12:47"),
    Item(quality: 195, name: "Realmspikes", level: 12, time: "09:30"),
    Item(quality: 172, name: "Ifrit's Feet", level: 12, time: "09:28"),
]

private struct Line: View {
    let name: String
    var detail: String?
    var value = ""
    var chevron: String?
    var bold = false
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).bold(bold).lineLimit(1)
                if let detail { Text(detail).font(Game.text(12)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            Text(value).font(Game.text(13)).foregroundStyle(.secondary).monospacedDigit()
            if let chevron { Image(systemName: chevron).font(.system(size: 12)).foregroundStyle(Game.tint).frame(width: 14) }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16) }
    }
}

private func row(_ item: Item, two: Bool) -> Line {
    let detail = "Level \(item.level)" + (item.wished ? " · On a wishlist" : "") + " · \(item.time)"
    return two ? Line(name: item.label, detail: detail) : Line(name: item.label, value: item.time)
}

private struct Outline: View {
    let title: String
    var filled = false
    var body: some View {
        Text(title).foregroundStyle(filled ? .black : Game.tint).frame(maxWidth: .infinity).padding(.vertical, 11)
            .background(filled ? Game.tint : .clear, in: Capsule())
            .overlay(Capsule().stroke(Game.tint, lineWidth: 1)).padding(.horizontal, 16).padding(.vertical, 10)
    }
}

/// The Items page: the latest item as today, then the ten last.
private struct Items: View {
    let two: Bool
    var body: some View {
        Phone(title: "Inventory", back: true) {
            Head(title: "Latest item")
            Row("Item", .value("192% Arisen Banshee Robe"))
            Row("Name", .value("192% Arisen Banshee Robe"))
            Head(title: "Recent items")
            // The latest item is the section above.
            ForEach(today.dropFirst(), id: \.time) { row($0, two: two) }
            Outline(title: "All items")
        }
    }
}

private struct Search: View {
    var words = ""
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
            Text(words.isEmpty ? "Search by name" : words).foregroundStyle(words.isEmpty ? .secondary : .primary)
            Spacer()
            if !words.isEmpty { Image(systemName: "xmark.circle.fill") }
        }
        .padding(.horizontal, 12).padding(.vertical, 9).background(Color.white.opacity(0.14), in: Capsule()).padding(.horizontal, 16).padding(.bottom, 8)
    }
}

private struct Filters: View {
    var quality = "Any quality", date = "Any date"
    var wished = false
    var body: some View {
        HStack(spacing: 8) {
            chip(quality, menu: true, on: quality != "Any quality")
            chip("Wishlist", menu: false, on: wished)
            chip(date, menu: true, on: date != "Any date")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.bottom, 10)
    }
    private func chip(_ title: String, menu: Bool, on: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title).lineLimit(1).fixedSize()
            if menu { Image(systemName: "chevron.down").font(.system(size: 10)) }
        }
        .font(Game.text(13)).foregroundStyle(on ? .black : .white).padding(.horizontal, 12).padding(.vertical, 7)
        .background(on ? Game.tint : Color.white.opacity(0.14), in: Capsule())
    }
}

private func day(_ title: String, _ count: Int, open: Bool = false) -> Line {
    Line(name: title, detail: count == 1 ? "1 item" : "\(count) items", chevron: open ? "chevron.down" : "chevron.right", bold: true)
}

/// The count, which opens the count by quality word.
private let total = Line(name: "111 items", detail: "Since 28 December 2026", chevron: "chevron.right")

private struct All: View {
    var body: some View {
        Phone(title: "All items", back: true) {
            total
            Search()
            Filters()
            day("Today", 23, open: true)
            ForEach(today.prefix(7), id: \.time) { row($0, two: true) }
            day("Yesterday", 32)
            day("Wednesday 30 December", 41)
            day("Tuesday 29 December", 15)
        }
    }
}

/// The counts are those of the development phone's logs.
private struct Counts: View {
    private let words = [("Godforged", 3), ("Demonforged", 10), ("Masterforged", 3), ("Ornate", 54), ("Legendary", 2), ("Famed", 1),
                         ("Superior", 3), ("Poor", 19), ("Broken", 10), ("No quality word", 6)]
    var body: some View {
        Phone(title: "Items read", back: true) {
            Row("Total", .value("111"))
            Row("Since", .value("28 December 2026"))
            Head(title: "By quality word")
            ForEach(words, id: \.0) { Row($0.0, .value("\($0.1)")) }
            Foot("Removing an item from the list does not change these numbers.")
        }
    }
}

/// A search: the days with a hit are open, and only hits are listed.
private struct Found: View {
    var body: some View {
        Phone(title: "All items", back: true) {
            Search(words: "robe")
            Filters(quality: "Ornate")
            day("Today", 2, open: true)
            row(today[0], two: true)
            row(today[6], two: true)
            day("Wednesday 30 December", 1, open: true)
            Line(name: "192% Arisen Banshee Robe", detail: "Level 10 · 21:14")
        }
    }
}

/// The quality menu open.
private struct Menu_: View {
    var body: some View {
        All().overlay(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(["Any quality", "Godforged", "Demonforged", "Masterforged", "Ornate", "Legendary", "Famed", "Superior", "Poor", "Broken", "No quality word"], id: \.self) { word in
                    HStack {
                        Image(systemName: "checkmark").opacity(word == "Any quality" ? 1 : 0)
                        Text(word)
                        Spacer()
                    }
                    .font(.system(size: 16)).padding(.horizontal, 14).padding(.vertical, 10)
                }
            }
            .frame(width: 240).background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 18)).padding(.leading, 16).padding(.top, 196)
        }
    }
}

private struct Empty: View {
    let words: String
    var search = false
    var body: some View {
        Phone(title: "All items", back: true) {
            if search {
                Search(words: "lute")
                Filters(date: "Today")
            }
            Text(words).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(28)
        }
    }
}

private struct Opened: View {
    var body: some View {
        Phone(title: "Taranis Hood", back: true) {
            Row("Item", .value("187% Taranis Hood"))
            Row("Name", .value("187% Taranis Hood"))
            Row("Level", .value("10"))
            Row("Read", .value("Today, 17:02"))
            Outline(title: "Use this name in the keyboard", filled: true)
            Foot("The keyboard keeps the name until the next item is read.")
            Outline(title: "Remove")
        }
    }
}

/// A row swiped to each side, drawn on two rows.
private struct Swiped: View {
    var body: some View {
        Phone(title: "All items", back: true) {
            Search()
            Filters()
            day("Today", 23, open: true)
            row(today[0], two: true)
            HStack(spacing: 0) {
                Text("Use name").font(.system(size: 15)).frame(width: 92).frame(maxHeight: .infinity).background(Color(red: 0.35, green: 0.33, blue: 0.3))
                row(today[1], two: true).frame(width: 402)
            }
            .frame(width: 402, height: 58, alignment: .leading).clipped()
            row(today[2], two: true)
            HStack(spacing: 0) {
                row(today[3], two: true).frame(width: 320)
                Text("Remove").font(.system(size: 15)).frame(width: 82).frame(maxHeight: .infinity).background(.red)
            }
            .frame(height: 58)
            row(today[4], two: true)
        }
    }
}

/// The other way: a tap sets the name at once, and says so.
private struct Told: View {
    var body: some View {
        All().overlay(alignment: .top) {
            Label("The keyboard has “187% Taranis Hood”", systemImage: "checkmark.circle.fill")
                .font(Game.text(13)).padding(14).background(Color(white: 0.2), in: Capsule()).padding(.top, 86)
        }
    }
}

@main struct ItemListMock {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: item_list_mock FOLDER    (run from the repository root)"
        if arguments.contains("-h") || arguments.contains("--help") { return print(usage) }
        guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
            print(usage)
            exit(2)
        }
        try? FileManager.default.createDirectory(atPath: arguments[0], withIntermediateDirectories: true)
        func picture(_ name: String, _ screens: [(String, AnyView)]) {
            write("\(arguments[0])/\(name).png") {
                HStack(alignment: .top, spacing: 30) {
                    ForEach(screens.indices, id: \.self) { i in Captioned(caption: screens[i].0, width: 402) { screens[i].1 } }
                }
            }
        }
        picture("1-items-page", [("A: one line a row", AnyView(Items(two: false))), ("B: a second line", AnyView(Items(two: true)))])
        picture("2-all-items", [("All items", AnyView(All())), ("Quality filter open", AnyView(Menu_())), ("Search and filter", AnyView(Found()))])
        picture("5-counts", [("The count at the top of All items", AnyView(All())), ("Tapped", AnyView(Counts()))])
        picture("3-empty", [("Nothing read yet", AnyView(Empty(words: "No item has been read yet. Start a capture or scan a screenshot on Start."))),
                            ("No hit", AnyView(Empty(words: "No item matches.", search: true)))])
        picture("4-tap-and-swipe", [("Recommended: a tap opens the item", AnyView(Opened())), ("Swipe: use the name, or remove", AnyView(Swiped())),
                                    ("Other way: a tap sets the name", AnyView(Told()))])
    }
}
