// The diagnostics log file: it goes on from capture to capture, with a cap on its size.

import Foundation

public enum DiagnosticsLog {
    /// A day of testing: capture writes about 2 MB an hour (measured), and the file must still open in an editor.
    public static let cap = 10_000_000

    /// What the app did, in words of its own.
    public static let file = "log.txt"
    /// The text of the screen as it was read, in a file of its own so that it can be removed by itself.
    public static let screenFile = "screen.txt"

    /// Removes the log, the text of the screen and the frames that diagnostics saved in the folder, and nothing else there.
    public static func remove(in folder: URL) {
        removeScreenText(in: folder)
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
    }

    /// Removes the text of the screen and the frames, and says how many lines and frames went.
    @discardableResult
    public static func removeScreenText(in folder: URL) -> (lines: Int, frames: Int) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var (lines, frames) = (0, 0)
        for url in files {
            let frame = url.lastPathComponent.wholeMatch(of: #/frame-\d\.jpg/#) != nil
            guard frame || url.lastPathComponent == screenFile else { continue }
            let held = frame ? 0 : (try? Data(contentsOf: url))?.count { $0 == UInt8(ascii: "\n") } ?? 0
            guard (try? FileManager.default.removeItem(at: url)) != nil else { continue }
            lines += held
            if frame { frames += 1 }
        }
        return (lines, frames)
    }

    /// Adds the text, which ends in a line break. A file that passes the cap is cut down to the newest whole lines
    /// within three quarters of it, so that the whole file is rewritten once in a great many lines and not for each.
    public static func append(_ text: String, to url: URL, cap: Int = cap) {
        // Only a missing file is written whole: one that is there and cannot be opened keeps what it holds.
        if !FileManager.default.fileExists(atPath: url.path) {
            try? Data(text.utf8).write(to: url)
            return
        }
        guard let handle = try? FileHandle(forUpdating: url) else { return }
        defer { try? handle.close() }
        do {
            let size = try handle.seekToEnd() + UInt64(text.utf8.count)
            try handle.write(contentsOf: Data(text.utf8))
            guard size > UInt64(cap) else { return }
            // One byte before the part to keep, so that a line beginning exactly there is kept whole.
            try handle.seek(toOffset: size - UInt64(cap * 3 / 4) - 1)
            let tail = try handle.readToEnd() ?? Data()
            guard let end = tail.firstIndex(of: UInt8(ascii: "\n")) else { return }
            try tail.suffix(from: tail.index(after: end)).write(to: url, options: .atomic)
        } catch {
            // A log that cannot be written has nowhere to say so.
        }
    }
}
