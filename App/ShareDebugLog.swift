// Sharing what diagnostics saved: one zip, handed to the share sheet.

import GogglesCore
import SwiftUI
import UIKit

enum ShareDebugLog {
    /// Builds the zip off the main thread and shows the share sheet. The zip is removed when the sheet is done with it.
    @MainActor
    static func run() async {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let zip: URL
        do {
            zip = try await Task.detached {
                let staged = try FrameSink.stageDiagnostics(into: scratch, also: SharedStore.keyboardLogShared.map { [$0] } ?? [])
                let zip = try DiagnosticsLog.zip(staged.folder)
                FrameSink.note("share debug log: zip built, \(Int(staged.files)) files, \(Int(zip.bytes)) bytes")
                return zip.url
            }.value
        } catch {
            FrameSink.note("share debug log: zip not built: \(FrameSink.code(error))")
            return remove(scratch)
        }
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard var top = window?.rootViewController else {
            FrameSink.note("share debug log: no window to show the sheet in")
            return remove(scratch)
        }
        while let shown = top.presentedViewController { top = shown }
        let sheet = UIActivityViewController(activityItems: [zip], applicationActivities: nil)
        sheet.completionWithItemsHandler = { activity, completed, _, error in
            // The kind of activity is the system's or an app's identifier, never a person or a conversation.
            let kind = activity?.rawValue ?? "none"
            if let error {
                FrameSink.note("share debug log: failed, \(FrameSink.code(error))")
            } else if completed {
                FrameSink.note("share debug log: done, \(kind)")
            } else {
                FrameSink.note("share debug log: cancelled, \(kind)")
            }
            // A cancelled activity returns to the sheet, which still needs the file.
            if completed || activity == nil { remove(scratch) }
        }
        sheet.popoverPresentationController?.sourceView = top.view
        top.present(sheet, animated: true)
    }

    private static func remove(_ scratch: URL) {
        do { try FileManager.default.removeItem(at: scratch) } catch {
            FrameSink.note("share debug log: temporary files not removed: \(FrameSink.code(error))")
        }
    }
}
