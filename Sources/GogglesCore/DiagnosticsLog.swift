// The diagnostics log file: it goes on from capture to capture, with a cap on its size.

import Foundation

public enum DiagnosticsLog {
    /// A day of testing: capture writes about 2 MB an hour (measured), and the file must still open in an editor.
    public static let cap = 10_000_000

    /// What the app did, in words of its own.
    public static let file = "log.txt"
    /// The text of the screen as it was read, in a file of its own so that it can be removed by itself.
    public static let screenFile = "screen.txt"

    /// How many of the system's reports of crashes and hangs are kept; the oldest go first.
    public static let reportsKept = 20

    /// The folder diagnostics is saved in, inside `documents`, left out of backups. The mark is the folder's, since a
    /// file that is rewritten loses its own. What an earlier build saved beside it is moved in.
    public static func folder(in documents: URL) -> URL {
        let folder = documents.appendingPathComponent("diagnostics", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        KeyboardLogFile.excludeFromBackup(folder)
        for url in saved(in: documents) {
            let moved = folder.appendingPathComponent(url.lastPathComponent)
            try? FileManager.default.removeItem(at: moved)
            try? FileManager.default.moveItem(at: url, to: moved)
        }
        return folder
    }

    private static func isFrame(_ name: String) -> Bool { name.wholeMatch(of: #/frame-\d\.jpg/#) != nil }
    private static func isReport(_ name: String) -> Bool { name.wholeMatch(of: #/report-\d{8}-\d{6}-[0-9A-F]{8}\.json/#) != nil }

    private static func files(in folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Everything that diagnostics has saved in the folder: what a shared zip holds.
    public static func saved(in folder: URL) -> [URL] {
        files(in: folder).filter {
            let name = $0.lastPathComponent
            return name == file || name == screenFile || isFrame(name) || isReport(name)
        }
    }

    /// Writes a report as a file of its own, when diagnostics are on, and says how many old ones went to make room.
    /// Nil when nothing was written.
    public static func keep(report: Data, in folder: URL, enabled: Bool, date: Date = Date(), cap: Int = reportsKept) -> Int? {
        guard enabled else { return nil }
        let name = "report-\(stamp(date, "yyyyMMdd-HHmmss"))-\(UUID().uuidString.prefix(8)).json"
        guard (try? report.write(to: folder.appendingPathComponent(name), options: .atomic)) != nil else { return nil }
        let reports = files(in: folder).filter { isReport($0.lastPathComponent) }
        return reports.dropLast(cap).count { (try? FileManager.default.removeItem(at: $0)) != nil }
    }

    /// The name of a shared zip, without its ending: what it is and when it was made.
    public static func archiveName(_ date: Date) -> String { "goggles-debug-log_\(stamp(date, "yyMMdd_HHmmss"))" }

    private static func stamp(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        (formatter.locale, formatter.dateFormat) = (Locale(identifier: "en_US_POSIX"), format)
        return formatter.string(from: date)
    }

    /// Copies the saved files to a folder of the archive's name in `scratch`, which must be a folder of this call's own.
    /// `also` are files kept elsewhere that go along where they exist.
    public static func stage(from folder: URL, into scratch: URL, also: [URL] = [], date: Date = Date()) throws -> (folder: URL, files: Int) {
        let staged = scratch.appendingPathComponent(archiveName(date), isDirectory: true)
        try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: true)
        let files = saved(in: folder) + also.filter { FileManager.default.fileExists(atPath: $0.path) }
        for url in files { try FileManager.default.copyItem(at: url, to: staged.appendingPathComponent(url.lastPathComponent)) }
        return (staged, files.count)
    }

    /// Makes a zip of the folder beside it. The system zips a folder that is read for uploading.
    public static func zip(_ folder: URL) throws -> (url: URL, bytes: Int) {
        let archive = folder.appendingPathExtension("zip")
        var coordinated: NSError?
        var copied: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordinated) { zipped in
            // The system's zip is gone when this closure returns.
            do { try FileManager.default.copyItem(at: zipped, to: archive) } catch { copied = error }
        }
        if let error = coordinated ?? copied { throw error }
        return (archive, try archive.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
    }

    /// Removes everything that diagnostics saved in the folder, and nothing else there.
    public static func remove(in folder: URL) {
        for url in saved(in: folder) { try? FileManager.default.removeItem(at: url) }
    }

    /// Removes the text of the screen and the frames, and says how many lines and frames went.
    @discardableResult
    public static func removeScreenText(in folder: URL) -> (lines: Int, frames: Int) {
        var (lines, frames) = (0, 0)
        for url in files(in: folder) {
            let frame = isFrame(url.lastPathComponent)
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
