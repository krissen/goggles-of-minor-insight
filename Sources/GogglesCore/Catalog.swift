// The bundled item catalog and the step from a parsed screen to a finished scan.

import Foundation

public struct CatalogItem: Decodable, Equatable {
    public let id: String
    public let name: String
    public let stats: [String: Int]
    /// 1 boss scaling, -1 normal scaling, 0 unknown.
    public let boss: Int
}

public struct Catalog {
    public let items: [CatalogItem]
    private let byName: [String: [CatalogItem]]

    public init(items: [CatalogItem]) {
        self.items = items
        byName = Dictionary(grouping: items) { $0.name.lowercased() }
    }

    /// The catalog built by tools/import_yaco.py.
    public static let bundled: Catalog = {
        struct File: Decodable { let items: [CatalogItem] }
        guard let url = Bundle.module.url(forResource: "items", withExtension: "json"),
              let file = try? JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        else { return Catalog(items: []) }
        return Catalog(items: file.items)
    }()

    /// Items whose name is the longest whole-word ending of `name`. "Angelic Arisen Qatvanga" finds
    /// "Arisen Qatvanga" before "Qatvanga": element prefixes are not in the catalog, Arisen variants are.
    /// A few names occur twice in the catalog, so the result can hold more than one item.
    public func matches(name: String) -> [CatalogItem] {
        let words = name.lowercased().split(separator: " ")
        for start in words.indices {
            if let found = byName[words[start...].joined(separator: " ")] { return found }
        }
        return []
    }
}

public struct Scan: Equatable {
    public let item: CatalogItem
    public let screen: ItemScreen
    public let result: Assessment.Result

    /// "188% Dokkalfar Sword", or "186–200% …" when the stat is too small to pin the quality down.
    public var generatedName: String {
        let quality = result.range.count > 1 ? "\(result.range.lowerBound)–\(result.range.upperBound)" : "\(result.quality)"
        return "\(quality)% \(item.name)"
    }

    /// Nil when the lines are not an item screen or the item is unknown. An item that no quality
    /// explains (adorned, misread) comes back with `result.exact == false`.
    public init?(lines: [String], catalog: Catalog = .bundled) {
        guard let screen = ItemScreen(lines: lines) else { return nil }
        var fallback: (CatalogItem, Assessment.Result)?
        for item in catalog.matches(name: screen.name) {
            // With unknown scaling, try normal first; at level 1 both give the same answer.
            for bossScaling in item.boss == 0 ? [false, true] : [item.boss > 0] {
                guard let result = Assessment.quality(
                    stats: screen.stats, baseStats: item.stats, level: screen.level, bossScaling: bossScaling)
                else { continue }
                if result.exact {
                    self.init(item: item, screen: screen, result: result)
                    return
                }
                fallback = fallback ?? (item, result)
            }
        }
        guard let (item, result) = fallback else { return nil }
        self.init(item: item, screen: screen, result: result)
    }

    init(item: CatalogItem, screen: ItemScreen, result: Assessment.Result) {
        self.item = item
        self.screen = screen
        self.result = result
    }
}
