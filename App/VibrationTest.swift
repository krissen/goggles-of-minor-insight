// A try at how system sound 1521, which is felt from the background during a capture, is told apart when repeated.
// The steps come one at a time, each with its line in the log, so that the player can say which of them was felt.

import AudioToolbox
import UIKit

@MainActor enum VibrationTest {
    /// How many times, and the seconds from one start to the next.
    private static let steps: [(name: String, times: Int, apart: Double)] = [
        ("1, once", 1, 0), ("2, twice, 0.4 s apart", 2, 0.4), ("3, twice, 0.9 s apart", 2, 0.9),
        ("4, three times, 0.4 s apart", 3, 0.4), ("5, three times, 0.9 s apart", 3, 0.9),
    ]

    static func run() async {
        // The player leaves for the game during the first wait.
        let background = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
        defer { UIApplication.shared.endBackgroundTask(background) }
        FrameSink.note("vibration test: starts in 5 s")
        await pause(5)
        for step in steps {
            FrameSink.note("vibration test: step \(step.name), app \(UIApplication.shared.applicationState == .background ? "in the background" : "in front")")
            for at in 0..<step.times {
                if at > 0 { await pause(step.apart) }
                AudioServicesPlaySystemSound(1521)
            }
            await pause(4)
        }
        FrameSink.note("vibration test: done")
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }
}
