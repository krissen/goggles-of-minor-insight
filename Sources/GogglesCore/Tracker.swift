// Follows the item on screen from frame to frame: the item stays held while its screen is scrolled,
// and the adornment rows that pass are collected for it.

public struct Tracker {
    public private(set) var held: ItemScreen?
    public private(set) var adornments = Adornments()
    /// Whether a frame of the held item has had the ADORNMENTS header, which can show before any row is whole.
    private var header = false
    /// True once the slot count is read and a single quality fits: later rows can only come from elsewhere.
    private var settled = false
    private var separatorTold = false
    /// A reading of the held item's screen that differs from it in one value, seen once.
    private var doubted: ItemScreen?
    /// A reading differed from the held item in one value and awaits a second look.
    public var doubtful: Bool { doubted != nil }
    /// Counts the items held so far, so that the same name twice in a row can be told from one item.
    public private(set) var items = 0

    public init() {}

    /// What became of a rating that changed under the held item, all else alike.
    public enum RatingDoubt: String { case doubted, taken = "taken after two readings", dropped }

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
        /// The number of filled slots has been read for the held item, also when it is none.
        public var slotsKnown = false
        /// The held item's page has shown adornments.
        public var adorned = false
        /// This frame is of the held item's page: its top, its adornments or its slot count is in view.
        public var onPage = false
        /// Set once for each item, when its numbers were read with another thousands separator than a space.
        public var separator: Character?
        /// The catalog's item of the name on screen, for a screen that gives no scan.
        public var listed: CatalogItem?
        public var rating: RatingDoubt?
    }

    /// `lines` is all text in the frame, `whole` the lines from `Adornments.readable`.
    public mutating func read(lines: [String], whole: [String], underNotice: Bool = false, catalog: Catalog = .bundled) -> Reading {
        var screen = ItemScreen(lines: lines, underNotice: underNotice)
        // The sentence that says so can be misread or scrolled away while the same item stays on screen.
        if let held, held.random, screen?.name == held.name, screen?.stats == held.stats { screen?.random = true }
        // Taken before the rows are cleared below: a frame that shows the top and the slot count at once must not report the count as new every time.
        var before = adornments
        let pending = doubted?.rating.flatMap { $0 == held?.rating ? nil : $0 }
        var rating: RatingDoubt?
        if let screen, screen != held {
            // One value missed or misread at the top is still the same item, and what was collected for it
            // stays. The same differing reading twice is another item of the same name. A changed rating is
            // such a value: a misread one can give another quality that nothing else speaks against.
            if let held, held.differsInOneValue(from: screen), screen != doubted {
                doubted = screen
                if screen.rating != nil, screen.rating != held.rating { rating = .doubted }
            } else {
                if screen == doubted, screen.rating != nil, screen.rating != held?.rating { rating = .taken }
                held = screen
                (adornments, before) = (Adornments(), Adornments())
                header = false
                (settled, doubted, separatorTold) = (false, nil, false)
                items += 1
            }
        } else if screen != nil, !settled, adornments.used != nil || adornments.gap {
            // Back at the top with the slots read and no quality found: a row was misread on the way down.
            // The rows are collected afresh, so that scrolling through them again can give another outcome.
            adornments = Adornments()
        }
        if screen != nil, screen == held { doubted = nil }
        if pending != nil, rating == nil, doubted?.rating != pending { rating = .dropped }
        // A header can be hidden (a "Renamed" banner covers it) while the stats below it are another item's.
        // One differing stat can be a misread, two are another item.
        // An item with an empty STATS box (some accessories) has nothing to assess, and is not the held item either.
        let shown = ItemScreen.statBlock(lines)
        let statless = shown == nil && lines.contains("Inventory") && lines.contains { $0.hasPrefix("STATS") }
        if screen == nil, let held, !ItemScreen.isRenaming(lines),
           statless || (shown ?? [:]).filter({ held.stats[$0.key] != nil && held.stats[$0.key] != $0.value }).count > 1 {
            self.held = nil
            adornments = Adornments()
            header = false
            doubted = nil
            return Reading(screen: nil, scan: nil, slotsRead: false, lost: true, rating: pending == nil ? nil : .dropped)
        }
        // The rename dialog covers parts of rows, and half a row would count as a kind of its own.
        if held != nil, !settled, !ItemScreen.isRenaming(lines) {
            let shows = lines.contains { $0.hasPrefix("ADORN") }
            header = header || shows
            adornments.add(lines: whole, header: shows)
        }
        let scan = held.flatMap { screen != nil || adornments != before ? Scan(screen: $0, adornments: adornments, catalog: catalog) : nil }
        if let scan, scan.result.exact, adornments.used != nil { settled = true }
        let onPage = screen != nil || held != nil && !ItemScreen.isRenaming(lines) && (lines.contains { $0.hasPrefix("ADORN") } || Adornments.shown(in: whole))
        let separator = held == nil || separatorTold ? nil : ItemScreen.separator(in: lines)
        separatorTold = separatorTold || separator != nil
        return Reading(screen: screen, scan: scan, slotsRead: adornments.used.map { $0 != 0 && $0 != before.used } ?? false,
                       slotsKnown: adornments.used != nil, adorned: header || !adornments.kinds.isEmpty, onPage: onPage, separator: separator,
                       listed: scan == nil ? screen.flatMap { catalog.matches(name: $0.name).first } : nil, rating: rating)
    }
}
