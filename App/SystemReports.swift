// The system's reports of the app's crashes and hangs, kept beside the debug log so that a shared zip holds them.

import Foundation
import MetricKit

enum SystemReports {
    /// The system hands a report to whoever asks, so this runs from launch for as long as the app does.
    static func start() {
        Task.detached {
            for await report in MetricManager().diagnosticReports { keep(report) }
        }
    }

    private static func keep(_ report: DiagnosticReport) {
        let kind: String
        switch report.result {
        case .crash: kind = "crash"
        case .hang: kind = "hang"
        case .cpuException: kind = "processor time"
        case .diskWriteException: kind = "disk writes"
        case .appLaunch: kind = "slow launch"
        case .memoryException: kind = "memory"
        @unknown default: kind = "another kind"
        }
        let process = report.environment.bundleIdentifier.hasSuffix(".keyboard") ? "keyboard" : "app"
        FrameSink.note("report from the system arrived: \(kind), of the \(process)")
        do {
            guard let removed = FrameSink.keepReport(try JSONEncoder().encode(report)) else { return }
            if removed > 0 { FrameSink.note("report from the system removed: \(Int(removed)) of the oldest") }
        } catch {
            FrameSink.note("report from the system not saved: \(FrameSink.code(error))")
        }
    }
}
