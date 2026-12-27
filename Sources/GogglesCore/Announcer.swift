// Decides, from what the tracker read, which name is offered to the keyboard and what the player is told.

public struct Announcer {
    /// The name to insert; empty when the item on screen cannot be assessed.
    public private(set) var name = ""
    /// True while the item on screen has no exact quality, so that its rows are read more often.
    public private(set) var searching = false
    private var lastUnknown = ""
    private var lastHeld = 0

    public init() {}

    public struct Notice: Equatable {
        public let title: String
        public let detail: String
    }

    /// `items` is the tracker's count of held items. Nil when there is nothing new to tell.
    public mutating func take(_ reading: Tracker.Reading, items: Int, template: String) -> Notice? {
        if let scan = reading.scan {
            // A celestial weapon has nothing to find out, so nothing asks for a scroll through its Titan pieces.
            let open = !scan.result.exact && !scan.item.celestial
            searching = open
            lastUnknown = ""
            // An item no single quality explains is adorned or misread: the template shows "?" for it.
            let new = NameTemplate.render(template, scan: scan)
            // Reading the slot count ends the scroll: the player is told the outcome either way.
            let slotsRead = reading.slotsRead
            // Another item with the same name is announced too: without that it looks unread.
            guard new != name || items != lastHeld || (slotsRead && open) else { return nil }
            (name, lastHeld) = (new, items)
            // A rejected reading can hold one value, and one above the cap says more than that nothing fits.
            let range = scan.result.range
            let found = range.count == 1 ? "\(range.lowerBound)%" : "\(range.lowerBound)–\(range.upperBound)%"
            // Stats above the cap are those of an adorned item: what it wears is counted in them.
            let problem = range.lowerBound > ItemScreen.qualityCap ? "The stats give \(found), more than any item has, so it is adorned."
                : range.count == 1 ? "The quality is not certain (found \(found))."
                : "No single quality fits (\(found))."
            return Notice(title: new, detail: scan.item.celestial
                ? "Level \(scan.screen.level). Celestial weapons have no quality."
                : scan.result.exact
                ? "\(scan.screen.displayName), level \(scan.screen.level)"
                    + (scan.screen.rating == nil ? "" : scan.ratingAgrees == false
                        ? ", from the game's rating. The stats give another quality." : ", from the game's rating")
                : slotsRead ? "The adornments were read. \(problem) A row may have been missed: scroll through them again, slowly."
                : range.lowerBound > ItemScreen.qualityCap ? "\(problem) Scroll slowly down to Slots under DETAILS."
                : "\(problem) If it is adorned, scroll slowly down to Slots under DETAILS.")
        }
        // An item screen that cannot be assessed must not leave the previous item's name to insert.
        if reading.lost {
            (name, searching) = ("", false)
        } else if let screen = reading.screen, screen.displayName != lastUnknown {
            (name, searching, lastUnknown) = ("", false, screen.displayName)
            return Notice(title: screen.displayName, detail: "Not in the catalog, or no stat to assess")
        }
        return nil
    }
}
