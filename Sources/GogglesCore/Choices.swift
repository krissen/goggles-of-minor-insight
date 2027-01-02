import Foundation

/// The settings the app keeps for itself, as they go into the export. A field the file lacks changes nothing.
public struct Choices: Codable, Equatable {
    public var inventory, record, kingdom, raids, raidsDuo, captureByStops, warReadVibration, stopSignalInReadWar: Bool?
    public var stopHold, stopLimit, quietAfterReading: Double?
    public var stopSignal, stopSignalTime, stopVibration, chartLines, chartScale, chartScales, chartRange, warTracker, qualityChoice: String?
    /// The views of the Raids page that have been turned on or off, by name.
    public var raidViews: [String: Bool]?
    /// The order of the rows in a day, and in Period and Total.
    public var raidOrderInDay, raidOrderInPeriod: String?
    /// The switches of the Notifications page, by name.
    public var notices: [String: Bool]?

    public static func current(in defaults: UserDefaults = .standard) -> Choices {
        // Kingdom only where it has been chosen: otherwise the wars of the file turn it on.
        var chosen = Choices(inventory: Part.inventory.isOn(in: defaults), record: Part.record.isOn(in: defaults),
                kingdom: defaults.object(forKey: Part.kingdom.key) as? Bool,
                captureByStops: defaults.object(forKey: "captureByStops") as? Bool,
                stopHold: defaults.object(forKey: "stopHold") as? Double, stopLimit: defaults.object(forKey: "stopLimit") as? Double,
                stopSignal: defaults.string(forKey: "stopSignal"), chartLines: defaults.string(forKey: "chartLines"),
                chartScale: defaults.string(forKey: "chartScale"),
                chartScales: defaults.string(forKey: "chartScales"), chartRange: defaults.string(forKey: "chartRange"),
                warTracker: defaults.string(forKey: "warTracker"), qualityChoice: defaults.string(forKey: QualityChoice.key))
        chosen.raids = defaults.object(forKey: RaidLog.key) as? Bool
        let views = RaidLog.Pane.allCases.compactMap { pane in (defaults.object(forKey: pane.key) as? Bool).map { (pane.rawValue, $0) } }
        chosen.raidViews = views.isEmpty ? nil : Dictionary(uniqueKeysWithValues: views)
        chosen.raidsDuo = defaults.object(forKey: RaidLog.duoKey) as? Bool
        (chosen.raidOrderInDay, chosen.raidOrderInPeriod) = (defaults.string(forKey: RaidLog.Order.dayKey), defaults.string(forKey: RaidLog.Order.spanKey))
        chosen.quietAfterReading = defaults.object(forKey: QuietTime.key) as? Double
        (chosen.stopSignalTime, chosen.stopVibration) = (defaults.string(forKey: "stopSignalTime"), defaults.string(forKey: "stopVibration"))
        chosen.warReadVibration = defaults.object(forKey: NoticeKind.warReadVibrationKey) as? Bool
        chosen.stopSignalInReadWar = defaults.object(forKey: NoticeKind.stopSignalInReadWarKey) as? Bool
        chosen.notices = Dictionary(uniqueKeysWithValues: NoticeChoice.allCases.map { ($0.rawValue, $0.isOn(in: defaults)) })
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
                                      "chartLines": chartLines, "chartScale": chartScale, "chartScales": chartScales, "chartRange": chartRange, "warTracker": warTracker, QuietTime.key: quietAfterReading,
                                      "stopSignalTime": stopSignalTime, "stopVibration": stopVibration, NoticeKind.warReadVibrationKey: warReadVibration,
                                      NoticeKind.stopSignalInReadWarKey: stopSignalInReadWar,
                                      QualityChoice.key: qualityChoice, RaidLog.key: raids,
                                      RaidLog.duoKey: raidsDuo, RaidLog.Order.dayKey: raidOrderInDay, RaidLog.Order.spanKey: raidOrderInPeriod]
        for (key, value) in others { if let value { defaults.set(value, forKey: key) } }
        for pane in RaidLog.Pane.allCases { if let on = raidViews?[pane.rawValue] { defaults.set(on, forKey: pane.key) } }
        for choice in NoticeChoice.allCases { if let on = notices?[choice.rawValue] { defaults.set(on, forKey: choice.key) } }
    }
}
