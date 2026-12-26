// The bundled item catalog and the step from a parsed screen to a finished scan.

import Foundation

public struct CatalogItem: Decodable, Equatable {
    public let id: String
    public let name: String
    public let stats: [String: Int]
    /// 1 boss scaling, -1 normal scaling, 0 unknown.
    public let boss: Int
    /// Celestial weapons scale normally, go to level 20 and get no forge bonus.
    public let celestial: Bool

    public init(id: String, name: String, stats: [String: Int], boss: Int, celestial: Bool = false) {
        (self.id, self.name, self.stats, self.boss, self.celestial) = (id, name, stats, boss, celestial)
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: values.decode(String.self, forKey: .id), name: values.decode(String.self, forKey: .name),
            stats: values.decode([String: Int].self, forKey: .stats), boss: values.decode(Int.self, forKey: .boss),
            celestial: values.decodeIfPresent(Bool.self, forKey: .celestial) ?? false)
    }

    private enum CodingKeys: String, CodingKey { case id, name, stats, boss, celestial }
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

    /// The name under the standard template, for example "188% Dokkalfar Sword".
    public var generatedName: String { NameTemplate.render(NameTemplate.standard, scan: self) }

    /// A fixed scan for previews of the name template.
    public static let sample = Scan(
        lines: ["Ornate Angelic Arisen Qatvanga", "Inventory", "Ornate Angelic Arisen Qatvanga", "Level 10", "STATS",
                "Mag: 1 245 (+560) Mana: 608 (+120)", "Ward: 107% (+40)", "DETAILS"],
        catalog: Catalog(items: [CatalogItem(
            id: "arisen-qatvanga", name: "Arisen Qatvanga", stats: ["magic": 325, "mana": 160, "ward": 26], boss: -1)]))!

    /// Nil when the lines are not an item screen or the item is unknown. An item that no quality
    /// explains (adorned, misread) comes back with `result.exact == false`.
    public init?(lines: [String], catalog: Catalog = .bundled) {
        guard let screen = ItemScreen(lines: lines) else { return nil }
        var fallback: (CatalogItem, Assessment.Result)?
        for item in catalog.matches(name: screen.name) {
            // With unknown scaling, try normal first; at level 1 both give the same answer.
            for bossScaling in item.celestial ? [false] : item.boss == 0 ? [false, true] : [item.boss > 0] {
                guard let result = Assessment.quality(
                    stats: screen.stats, baseStats: item.stats, level: screen.level, bossScaling: bossScaling,
                    celestial: item.celestial)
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
