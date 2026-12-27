import Foundation

/// What taking in a file or a picture would do to what the phone already has, so that nothing is lost unasked.
public enum CalibrationLoss: Equatable {
    case removed, replaced

    /// A file field that is absent is from before the field existed, and takes nothing away. An empty calibration
    /// is one the file's phone did not have. The touches are of any type: the app builds its own `TouchModel`.
    public static func of<Touch: Equatable>(
        phone: [String: [Double]], layout: String?, touches: [Touch], rounds: Int,
        file: [String: [Double]]?, fileLayout: String?, fileTouches: [Touch]?, fileRounds: Int?
    ) -> CalibrationLoss? {
        guard let file, !phone.isEmpty else { return nil }
        guard !file.isEmpty else { return .removed }
        let same = file == phone && (fileLayout.map { $0 == layout } ?? true)
            && (fileTouches.map { $0 == touches } ?? true) && (fileRounds.map { $0 == rounds } ?? true)
        return same ? nil : .replaced
    }
}
