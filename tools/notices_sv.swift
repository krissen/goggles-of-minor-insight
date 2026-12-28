// Run by tools/check_notices_sv.py, which gives it the Swedish catalog.
@testable import GogglesCore
import Foundation

guard String(localized: "%lld more in the app.").hasSuffix("appen.") else { fatalError("the Swedish catalog is not found") }
let names = ["Verse v.2.", "Prov låg def", "Slot Trial"]
func lists(_ count: Int, first: String) -> [Wishlist] {
    (0..<count).map { at in
        var list = Wishlist(format: 1, name: at == 0 ? first : names[at], entries: [])
        list.entries = [.init(slot: "weapon", item: "lute", name: "Lute", adornments: at == 0 ? [
            .init(name: "Steady Hands of Selene", count: 2), .init(name: "Crimson Pinion", count: 8)] : nil)]
        list.statPriority = at == 1 || count == 1 ? ["defense:low"] : nil
        return list
    }
}
let wearing = Adornments.Wearing(worn: [.init(name: "Steady Hands of Selene", quality: "ornate", count: 2)], pieces: [
    .init(name: "Steady Hands of Selene", quality: "ornate", percent: 187...187, count: 2),
    .init(name: "Arms of Selene", quality: "ornate", percent: 181...184)], unread: 1)
let details = ["", "Godforged Bulwark, level 13", String(localized: "Level \("20"). Celestial weapons have no quality."),
               String(localized: "The adornments were read. \(String(localized: "The stats give \("243%"), more than any item has, so it is adorned.")) A row may have been missed: scroll through them again, slowly.")]
var forms = 0, failed = 0
for first in [names[0], String(repeating: "Prov ", count: 20)] {
    for count in [0, 1, 3] {
        for detail in details {
            for qualities in [false, true] {
                for limit in [220, 10_000] {
                    let lists = lists(count, first: first)
                    let text = lists.marked(.init(title: "Lute", detail: detail), item: "lute", mark: "🥳", wearing: wearing, qualities: qualities, limit: limit).notice.detail
                    forms += 1
                    var faults = [String]()
                    if text.count > limit { faults.append("\(text.count) characters") }
                    if !text.isEmpty, !text.hasSuffix(".") { faults.append("no stop at the end") }
                    faults += ["..", ". .", "  ", " ."].filter(text.contains).map { "holds '\($0)'" }
                    if !detail.isEmpty, !text.contains(detail.hasSuffix(".") ? detail : detail + ".") { faults.append("the item's words are cut") }
                    for line in lists.itemLines(item: "lute", wearing: wearing).flatMap(\.lines) + wearing.qualityLines {
                        if let at = text.range(of: line), !(text[..<at.lowerBound].isEmpty || text[..<at.lowerBound].hasSuffix(". ")) { faults.append("a line without a stop before it") }
                    }
                    if !faults.isEmpty { failed += 1; print("FAIL \(count) lists, \(qualities), \(limit): \(faults.joined(separator: ", ")): \(text)") }
                    if first == names[0], count == 3, limit == 220, qualities { print("      \(text)") }
                }
            }
        }
    }
}
print("\(forms) forms in Swedish, \(failed) failed")
exit(failed == 0 ? 0 : 1)
