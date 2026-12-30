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
}
