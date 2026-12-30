import Foundation

/// The settings the app keeps for itself, as they go into the export. A field the file lacks changes nothing.
public struct Choices: Codable, Equatable {
    public var inventory, record, kingdom, raids, raidCalendar, raidPeriods, raidsByTwo, captureByStops: Bool?
    public var stopHold, stopLimit, warQuiet: Double?
    public var stopSignal, chartLines, chartScale, chartRange, warTracker, qualityChoice: String?

    public static func current(in defaults: UserDefaults = .standard) -> Choices {
        // Kingdom only where it has been chosen: otherwise the wars of the file turn it on.
        var chosen = Choices(inventory: Part.inventory.isOn(in: defaults), record: Part.record.isOn(in: defaults),
                kingdom: defaults.object(forKey: Part.kingdom.key) as? Bool,
                captureByStops: defaults.object(forKey: "captureByStops") as? Bool,
                stopHold: defaults.object(forKey: "stopHold") as? Double, stopLimit: defaults.object(forKey: "stopLimit") as? Double,
                stopSignal: defaults.string(forKey: "stopSignal"), chartLines: defaults.string(forKey: "chartLines"),
                chartScale: defaults.string(forKey: "chartScale"), chartRange: defaults.string(forKey: "chartRange"),
                warTracker: defaults.string(forKey: "warTracker"), qualityChoice: defaults.string(forKey: QualityChoice.key))
        chosen.raids = defaults.object(forKey: RaidLog.key) as? Bool
        chosen.raidCalendar = defaults.object(forKey: RaidLog.calendarKey) as? Bool
        chosen.raidPeriods = defaults.object(forKey: RaidLog.periodsKey) as? Bool
        chosen.raidsByTwo = defaults.object(forKey: RaidLog.twoKey) as? Bool
        chosen.warQuiet = defaults.object(forKey: "warQuiet") as? Double
        return chosen
    }

    private var parts: [(Part, Bool?)] { [(.inventory, inventory), (.record, record), (.kingdom, kingdom)] }

    /// Whether taking these in would turn a section on or off.
    public func changesSections(in defaults: UserDefaults = .standard) -> Bool {
        parts.contains { part, on in on.map { $0 != part.isOn(in: defaults) } ?? false } || raids.map { $0 != RaidLog.isOn(in: defaults) } ?? false
    }

    public func restore(to defaults: UserDefaults = .standard) {
        for (part, on) in parts { if let on { defaults.set(on, forKey: part.key) } }
        let others: [String: Any?] = ["captureByStops": captureByStops, "stopHold": stopHold, "stopLimit": stopLimit, "stopSignal": stopSignal,
                                      "chartLines": chartLines, "chartScale": chartScale, "chartRange": chartRange, "warTracker": warTracker, "warQuiet": warQuiet,
                                      QualityChoice.key: qualityChoice, RaidLog.key: raids,
                                      RaidLog.calendarKey: raidCalendar, RaidLog.periodsKey: raidPeriods, RaidLog.twoKey: raidsByTwo]
        for (key, value) in others { if let value { defaults.set(value, forKey: key) } }
    }
}
