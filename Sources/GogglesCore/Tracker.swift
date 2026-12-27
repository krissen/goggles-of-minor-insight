// Follows the item on screen from frame to frame: the item stays held while its screen is scrolled,
// and the adornment rows that pass are collected for it.

public struct Tracker {
    public private(set) var held: ItemScreen?
    public private(set) var adornments = Adornments()

    public init() {}

    public struct Reading {
        /// The item screen in this frame, if its header and stats are both in view.
        public let screen: ItemScreen?
        /// The held item assessed with what has been collected. Nil when this frame brought nothing new,
        /// and when the item is not in the catalog.
        public let scan: Scan?
        /// True when this frame gave the number of filled slots, which ends a scroll through the adornments.
        public let slotsRead: Bool
    }

    /// `lines` is all text in the frame, `whole` the lines from `Adornments.readable`.
    public mutating func read(lines: [String], whole: [String], catalog: Catalog = .bundled) -> Reading {
        let screen = ItemScreen(lines: lines)
        if let screen, screen != held {
            held = screen
            adornments = Adornments()
        }
        let before = adornments
        if held != nil { adornments.add(lines: whole) }
        let scan = held.flatMap { screen != nil || adornments != before ? Scan(screen: $0, adornments: adornments, catalog: catalog) : nil }
        return Reading(screen: screen, scan: scan, slotsRead: adornments.used != before.used && !adornments.isEmpty)
    }
}
