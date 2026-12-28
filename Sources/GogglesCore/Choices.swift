import Foundation

/// The settings the app keeps for itself, as they go into the export. A field the file lacks changes nothing.
public struct Choices: Codable, Equatable {
    public var inventory, record, kingdom: Bool?

    public static func current(in defaults: UserDefaults = .standard) -> Choices {
        // Kingdom only where it has been chosen: otherwise the wars of the file turn it on.
        Choices(inventory: Part.inventory.isOn(in: defaults), record: Part.record.isOn(in: defaults),
                kingdom: defaults.object(forKey: Part.kingdom.key) as? Bool)
    }

    private var parts: [(Part, Bool?)] { [(.inventory, inventory), (.record, record), (.kingdom, kingdom)] }

    /// Whether taking these in would turn a section on or off.
    public func changesSections(in defaults: UserDefaults = .standard) -> Bool {
        parts.contains { part, on in on.map { $0 != part.isOn(in: defaults) } ?? false }
    }

    public func restore(to defaults: UserDefaults = .standard) {
        for (part, on) in parts { if let on { defaults.set(on, forKey: part.key) } }
    }
}
