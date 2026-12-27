// Follows the item on screen from frame to frame: the item stays held while its screen is scrolled,
// and the adornment rows that pass are collected for it.

public struct Tracker {
    public private(set) var held: ItemScreen?
    public private(set) var adornments = Adornments()
    /// True once the slot count is read and a single quality fits: later rows can only come from elsewhere.
    private var settled = false

    public init() {}

    public struct Reading {
        /// The item screen in this frame, if its header and stats are both in view.
        public let screen: ItemScreen?
        /// The held item assessed with what has been collected. Nil when this frame brought nothing new,
        /// and when the item is not in the catalog.
        public let scan: Scan?
        /// True when this frame gave the number of filled slots, which ends a scroll through the adornments.
        public let slotsRead: Bool
        /// True when another item's stats are on screen and the item itself could not be read.
        public var lost = false
    }

    /// `lines` is all text in the frame, `whole` the lines from `Adornments.readable`.
    public mutating func read(lines: [String], whole: [String], catalog: Catalog = .bundled) -> Reading {
        let screen = ItemScreen(lines: lines)
        if let screen, screen != held {
            held = screen
            adornments = Adornments()
            settled = false
        }
        // A header can be hidden (a "Renamed" banner covers it) while the stats below it are another item's.
        // One differing stat can be a misread, two are another item.
        // An item with an empty STATS box (some accessories) has nothing to assess, and is not the held item either.
        let shown = ItemScreen.statBlock(lines)
        let statless = shown == nil && lines.contains("Inventory") && lines.contains { $0.hasPrefix("STATS") }
        if screen == nil, let held, !ItemScreen.isRenaming(lines),
           statless || (shown ?? [:]).filter({ held.stats[$0.key] != nil && held.stats[$0.key] != $0.value }).count > 1 {
            self.held = nil
            adornments = Adornments()
            return Reading(screen: nil, scan: nil, slotsRead: false, lost: true)
        }
        let before = adornments
        // The rename dialog covers parts of rows, and half a row would count as a kind of its own.
        if held != nil, !settled, !ItemScreen.isRenaming(lines) { adornments.add(lines: whole) }
        let scan = held.flatMap { screen != nil || adornments != before ? Scan(screen: $0, adornments: adornments, catalog: catalog) : nil }
        if let scan, scan.result.exact, adornments.used != nil { settled = true }
        return Reading(screen: screen, scan: scan, slotsRead: adornments.used != before.used && !adornments.isEmpty)
    }
}
