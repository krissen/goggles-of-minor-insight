import Foundation

/// The app's parts, each with a tab. Start is always there; the others are the player's choice.
public enum Part: String, CaseIterable {
    case start, inventory, record, kingdom

    public var key: String { "part-\(rawValue)" }
    /// Kingdom, the scanning of the war, is off until turned on, or until there are wars to show (`adopt`).
    public var onByDefault: Bool { self != .kingdom }

    public func isOn(in defaults: UserDefaults = .standard) -> Bool {
        self == .start || defaults.object(forKey: key) as? Bool ?? onByDefault
    }

    /// Kingdom's tab holds the war and the raids, each with a switch of its own.
    public func hasTab(in defaults: UserDefaults = .standard) -> Bool {
        isOn(in: defaults) || self == .kingdom && RaidLog.isOn(in: defaults)
    }

    /// The tabs in their order. The one that is open stays until it is left, or turning it off behind its own
    /// gear would take the settings away with it.
    public static func tabs(open: Part, in defaults: UserDefaults = .standard) -> [Part] {
        allCases.filter { $0 == open || $0.hasTab(in: defaults) }
    }

    /// Saved wars turn Kingdom on for a player who has not chosen. It is stored, so that removing the last war does
    /// not take the tab away.
    public static func adopt(hasWars: Bool, in defaults: UserDefaults = .standard) {
        if hasWars, defaults.object(forKey: kingdom.key) == nil { defaults.set(true, forKey: kingdom.key) }
    }

    /// The tab a tap on a notification of the kind opens, apart from Kingdom's (`KingdomSide.of`): nil for one without a
    /// tab of its own, or whose part is off.
    public static func of(_ kind: NoticeKind, in defaults: UserDefaults = .standard) -> Part? {
        switch kind {
        case .record, .recordStop: record.isOn(in: defaults) ? .record : nil
        case .warStart, .warList, .warRead, .warAgain, .warScrollAgain, .stop, .raid, .item, .itemStop, .captureStopped: nil
        }
    }
}

/// The two pages of Kingdom's tab.
public enum KingdomSide {
    case war, raids

    /// The page a tap on a notification of the kind opens: nil for one that is not about Kingdom, or whose part is off.
    public static func of(_ kind: NoticeKind, in defaults: UserDefaults = .standard) -> KingdomSide? {
        switch kind {
        case .warStart, .warList, .warRead, .warAgain, .warScrollAgain, .stop: Part.kingdom.isOn(in: defaults) ? .war : nil
        case .raid: RaidLog.isOn(in: defaults) ? .raids : nil
        case .item, .itemStop, .record, .recordStop, .captureStopped: nil
        }
    }
}
