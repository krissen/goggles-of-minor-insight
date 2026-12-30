// Stat scaling and quality assessment.
// Ported from OrnaCodex (YACO), src/utils/assess.ts, MIT License, Copyright (c) 2024-2026 67au.
// https://github.com/67au/OrnaCodex

import Foundation

public enum Assessment {
    /// Stats that never decide the quality: crit does not scale, dexterity ignores quality.
    static let skippedStats: Set<String> = ["crit", "dexterity"]

    /// How much a stat grows per upgrade level.
    static func levelIncrement(base: Int, bossScaling: Bool) -> Int {
        let divisor: Double = base > 0 ? (bossScaling ? 8 : 10) : (bossScaling ? -600 : -75)
        return Int((Double(base) / divisor).rounded(.up))
    }

    /// Masterforged, Demonforged and Godforged are levels 11, 12 and 13 and add 1, 2 and 3 to quality.
    /// Celestial weapons go to level 20 and get no such bonus.
    static func forgeBonus(level: Int, celestial: Bool) -> Int { level > 10 && !celestial ? level - 10 : 0 }

    /// The value the game shows for a stat with this base at this level and quality.
    public static func stat(base: Int, level: Int, quality: Int, bossScaling: Bool, celestial: Bool = false) -> Int {
        let grown = base + (level == 1 ? 0 : level * levelIncrement(base: base, bossScaling: bossScaling))
        return Int((Double(grown * (quality + forgeBonus(level: level, celestial: celestial))) / 100).rounded(.up))
    }

    /// What the screen shows for the stat of this name. `stat` is the scaling the assessment fits a quality to;
    /// the two stats it skips take no quality, and crit no level either.
    public static func value(of key: String, base: Int, level: Int, quality: Int, bossScaling: Bool, celestial: Bool = false) -> Int {
        switch key {
        case "crit": base
        case "dexterity": base + (level == 1 ? 0 : level * levelIncrement(base: base, bossScaling: bossScaling))
        default: stat(base: base, level: level, quality: quality, bossScaling: bossScaling, celestial: celestial)
        }
    }

    public struct Result: Equatable {
        /// The quality to show. For a positive stat this is the top of `range`, as in YACO.
        public let quality: Int
        /// Every quality that produces the observed number. Small stats cannot tell neighbours apart.
        public let range: ClosedRange<Int>
        /// False when no quality reproduces the observed number: wrong item, wrong level, or adorned.
        public let exact: Bool
    }

    /// The quality of an item, from one observed stat and that stat's base value.
    public static func quality(observed: Int, base: Int, level: Int, bossScaling: Bool, celestial: Bool = false) -> Result? {
        func value(_ quality: Int) -> Int {
            stat(base: base, level: level, quality: quality, bossScaling: bossScaling, celestial: celestial)
        }
        let at100 = value(100)
        guard at100 != 0 else { return nil }
        // No stat in the game comes near this; a longer number is a misread, and would overflow below.
        guard abs(observed) < 10_000_000 else { return Result(quality: 0, range: 0...0, exact: false) }
        let bonus = forgeBonus(level: level, celestial: celestial)
        let estimate = Int((Double(observed) / Double(at100) * Double(100 + bonus) - Double(bonus)).rounded())

        // The estimate divides by a rounded-up stat. For a small stat on a forged item that puts it
        // far off: over every catalog item, level and quality from 70 to 200 the largest miss fits in 110.
        guard let hit = (0...110).lazy.flatMap({ [estimate + $0, estimate - $0] }).first(where: { value($0) == observed })
        else { return Result(quality: estimate, range: estimate...estimate, exact: false) }

        var low = hit, high = hit
        while value(low - 1) == observed { low -= 1 }
        while value(high + 1) == observed { high += 1 }
        return Result(quality: at100 > 0 ? high : low, range: low...high, exact: true)
    }

    /// Assesses from everything read off the screen. Every stat must agree on the quality: the result
    /// is the overlap of what each stat allows, which also narrows the range that a small stat leaves.
    /// Stats that disagree, or a stat the item should not have, mean adornments or a wrong match.
    public static func quality(
        stats: [String: Int], baseStats: [String: Int], level: Int, bossScaling: Bool, celestial: Bool = false
    ) -> Result? {
        var overlap: ClosedRange<Int>?
        var consistent = true
        var lead: (observed: Int, base: Int, result: Result)?
        for (key, observed) in stats where !skippedStats.contains(key) {
            guard let base = baseStats[key], base != 0 else {
                if observed != 0 { consistent = false }
                continue
            }
            // Nil means the stat has grown to exactly 0 at this level, so it must also read 0.
            guard let result = quality(
                observed: observed, base: base, level: level, bossScaling: bossScaling, celestial: celestial)
            else {
                if observed != 0 { consistent = false }
                continue
            }
            if lead == nil || abs(observed) > abs(lead!.observed) { lead = (observed, base, result) }
            guard result.exact else { consistent = false; continue }
            let lower = max(overlap?.lowerBound ?? result.range.lowerBound, result.range.lowerBound)
            let upper = min(overlap?.upperBound ?? result.range.upperBound, result.range.upperBound)
            if lower > upper { consistent = false } else { overlap = lower...upper }
        }
        guard let lead else { return nil }
        guard consistent, let overlap else { return Result(quality: lead.result.quality, range: lead.result.range, exact: false) }
        return Result(quality: lead.base > 0 ? overlap.upperBound : overlap.lowerBound, range: overlap, exact: true)
    }
}
