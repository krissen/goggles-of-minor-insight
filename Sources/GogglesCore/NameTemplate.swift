// The name inserted into Orna's rename field, built from a template the player chooses.

import Foundation

/// What `{quality}` writes when more than one quality gives the same stats.
public enum QualityChoice: String, CaseIterable, Sendable {
    case lowest, middle, highest, range

    public static let key = "qualityChoice"
    /// The lowest unless chosen otherwise: a name that promises too much is worse than one that promises too little.
    public static func current(in defaults: UserDefaults = .standard) -> QualityChoice {
        defaults.string(forKey: key).flatMap(QualityChoice.init) ?? .lowest
    }
}

public enum NameTemplate {
    /// Quality first, as players commonly name items: "190% Arisen Qatvanga". Words that make it another item
    /// (Arisen, Fey, Ashen) are part of the item's name; the element (Angelic, Natural) is left out.
    public static let standard = "{quality}% {base}"
    /// The longest name the game's rename field takes, counted as it counts: an emoji is two or more.
    /// Measured in the game on 2026-12-27 with letters (64) and with emoji (63 units, the next one would not fit).
    public static let limit = 64
    public static func fits(_ name: String) -> Bool { name.utf16.count <= limit }
    public static let presets = [standard, "{quality}% {element} {base}", "{base} {quality}%", "{quality}% {name}", "{quality}% {base} L{level}"]

    /// Every variable with a short explanation, in the order the editor lists them.
    public static let variables: [(name: String, meaning: String)] = [
        ("quality", String(localized: "Quality in percent, as chosen in Settings when the stats allow more than one, ? when nothing fits")),
        ("quality.max", String(localized: "The highest quality the stats allow")),
        ("quality.range", String(localized: "Both ends when the stats allow more than one quality, such as 182–183")),
        ("forged", String(localized: "Quality with the forge bonus added, the number the game's rating counts: 173 for a Masterforged item of 172")),
        ("rating", String(localized: "The rating the game's Appraiser's Loupe gives, out of 100: half of the quality with the forge bonus")),
        ("base", String(localized: "Name of the item, with what makes it another item (Arisen, Fey), without the element")),
        ("element", String(localized: "The element word in front of the name: Angelic, Natural …")),
        ("name", String(localized: "Name as shown, with the element, without the quality word")),
        ("rarity", String(localized: "Quality word: Ornate, Legendary, Godforged …")),
        ("level", String(localized: "Upgrade level")),
        ("att", String(localized: "Attack")), ("mag", String(localized: "Magic")), ("def", String(localized: "Defense")), ("res", String(localized: "Resistance")), ("dex", String(localized: "Dexterity")),
        ("ward", String(localized: "Ward")), ("crit", String(localized: "Crit")), ("hp", String(localized: "HP")), ("mana", String(localized: "Mana")), ("foresight", String(localized: "Foresight")),
    ]

    private static let statKeys = [
        "att": "attack", "mag": "magic", "def": "defense", "res": "resistance", "dex": "dexterity",
        "ward": "ward", "crit": "crit", "hp": "hp", "mana": "mana", "foresight": "foresight",
    ]

    /// Replaces each `{variable}`. A stat the item lacks becomes empty; unknown variables are left as written.
    public static func render(_ template: String, scan: Scan, quality: QualityChoice = .lowest) -> String {
        let range = scan.result.range
        let exact = scan.result.exact
        // More than one quality can give the same stats after rounding. The lowest is the safe one to count by.
        let low = range.count > 1 ? range.lowerBound : scan.result.quality
        let bonus = Assessment.forgeBonus(level: scan.screen.level, celestial: scan.item.celestial)
        // Each value is worked out on its own line: as one literal the dictionary is too much for the type checker.
        let top = range.count > 1 ? range.upperBound : low
        let span = range.count > 1 ? "\(range.lowerBound)–\(range.upperBound)" : "\(low)"
        let shown = scan.screen.name, base = scan.item.name
        let element = shown.lowercased().hasSuffix(" " + base.lowercased()) ? String(shown.dropLast(base.count + 1)) : ""
        var values: [String: String] = [:]
        values["quality.max"] = exact ? "\(top)" : "?"
        values["quality.range"] = exact ? span : "?"
        let chosen = switch quality {
        case .lowest: "\(low)"
        case .middle: "\((low + top) / 2)"  // rounded down, for the reason the lowest is the default
        case .highest: "\(top)"
        case .range: span
        }
        values["quality"] = exact ? chosen : "?"
        values["rating"] = exact ? String(format: "%.1f", Double(low + bonus) / 2) : "?"
        values["forged"] = exact ? "\(low + bonus)" : "?"
        values["name"] = shown
        values["base"] = base
        values["element"] = element
        values["rarity"] = scan.screen.qualityWord?.capitalized ?? ""
        values["level"] = "\(scan.screen.level)"
        for (short, key) in statKeys { values[short] = scan.screen.stats[key].map(String.init) ?? "" }
        var name = template
        // A celestial weapon has no quality: the name then carries none, and no "%" is left behind.
        if scan.item.celestial {
            name = name.replacingOccurrences(of: #"\{(quality(\.max|\.range)?|rating|forged)\}%?"#, with: "", options: .regularExpression)
        }
        // Longest first, so that {quality.max} is not taken for {quality}.
        for (variable, value) in values.sorted(by: { $0.key.count > $1.key.count }) { name = name.replacingOccurrences(of: "{\(variable)}", with: value) }
        // An empty variable must not leave a double space or a stray one at the ends.
        return name.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }
}
