import Foundation
import ImageIO

/// The banner of the record page as the export carries it: the JPEG itself, as data in the JSON.
public enum Banner {
    public enum Place: Equatable {
        /// The screen does not show the banner.
        case none
        /// The page is on its way in or out, or has not drawn the banner yet.
        case askew
        /// Where it is, in pixels from the upper left corner.
        case at(CGRect)
    }

    /// Looks for the banner by the texts of a screen, each with its left and right edge and its height, 0 to 1, with y from the top.
    /// It is a fixed way below the row of tabs: measured on a 1206 by 2622 screen, as parts of the width.
    ///
    /// iOS moves and shrinks the whole game when the player swipes between apps: in the picture once saved askew it was moved by 0.083 of
    /// the width, at 0.91 of its size (#180). On a page at rest the two outer tabs stand with their middle at 0.4968 to 0.4992 and
    /// 0.6325 to 0.6361 apart, in 156 frames of a film, also while it is scrolled; a tenth of the way into a swipe the middle is at 0.490. The chosen tab's text is larger, 1.19 to 1.25 of
    /// Leaderboards' width against 1.03, and the banner's own lines are centred. They are missing while the page loads.
    public static func place(_ rows: [(left: Double, right: Double, y: Double, text: String)], width: Double, height: Double) -> Place {
        let tabs = ["Achievements", "Player Record", "Leaderboards"].compactMap { name in rows.first { $0.text == name } }
        guard tabs.count == 3, rows.count(where: { row in tabs.contains { $0.text == row.text } }) == 3 else { return .none }
        func middle(_ row: (left: Double, right: Double, y: Double, text: String)) -> Double { (row.left + row.right) / 2 }
        let (first, chosen, last) = (tabs[0], tabs[1], tabs[2])
        guard chosen.right - chosen.left > 1.07 * (last.right - last.left) else { return .none }
        let top = first.y * height + 0.088 * width
        let banner = CGRect(x: 0.033 * width, y: top, width: 0.934 * width, height: 0.370 * width)
        let centred = rows.contains { banner.contains(CGPoint(x: width / 2, y: $0.y * height)) && abs(middle($0) - 0.5) < 0.015 }
        guard abs((middle(first) + middle(last)) / 2 - 0.498) < 0.006, abs(middle(last) - middle(first) - 0.637) < 0.017, centred else { return .askew }
        return .at(banner)
    }

    /// Nil when the file has no picture to take in: an old file, or bytes that are none.
    private static func picture(_ data: Data?) -> Data? {
        data.flatMap { data in
            CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }.map { _ in data }
        }
    }

    /// Whether taking in the file's banner would replace a different one.
    public static func replaces(at url: URL, with file: Data?) -> Bool {
        guard let new = picture(file), let old = try? Data(contentsOf: url) else { return false }
        return old != new
    }

    /// Whether the file's banner was written.
    public static func restore(_ file: Data?, to url: URL) -> Bool {
        guard let new = picture(file) else { return false }
        return (try? new.write(to: url, options: .atomic)) != nil
    }
}
