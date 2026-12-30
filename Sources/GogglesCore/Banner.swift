import Foundation
import ImageIO

/// The banner of the record page as the export carries it: the JPEG itself, as data in the JSON.
public enum Banner {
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
