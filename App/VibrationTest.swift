// A try at vibration from the background, where the ordinary call returns and the phone lies still. The ways are
// tried one at a time, each with its line in the log, so that the player can say which of them was felt.

import AudioToolbox
import AVFAudio
import CoreHaptics
import UIKit

@MainActor enum VibrationTest {
    static func run() async {
        // The player leaves for the game during the first wait.
        let background = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
        defer { UIApplication.shared.endBackgroundTask(background) }
        FrameSink.note("vibration test: starts in 5 s")
        await pause(5)
        await step("1, Core Haptics") { try await haptics() }
        for (at, sound) in [1519, 1520, 1521].enumerated() {
            await step("\(at + 2), system sound \(sound)") { await play(SystemSoundID(sound)) }
        }
        await step("5, vibration in a playback session") {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: .mixWithOthers)
            try session.setActive(true)
            await play(kSystemSoundID_Vibrate)
            await pause(1)
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        }
        FrameSink.note("vibration test: done")
    }

    private static func step(_ name: String, _ work: () async throws -> Void) async {
        FrameSink.note("vibration test: step \(name), app \(UIApplication.shared.applicationState == .background ? "in the background" : "in front")")
        do {
            try await work()
            FrameSink.note("vibration test: step \(name) returned")
        } catch {
            FrameSink.note("vibration test: step \(name) failed: \(FrameSink.code(error))")
        }
        await pause(3)
    }

    private static func haptics() async throws {
        let engine = try CHHapticEngine()
        engine.stoppedHandler = { reason in FrameSink.note("vibration test: the haptic engine stopped, reason \(reason.rawValue)") }
        try await engine.start()
        let buzz = CHHapticEvent(eventType: .hapticContinuous, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: 1)],
                                 relativeTime: 0, duration: 0.6)
        try engine.makePlayer(with: CHHapticPattern(events: [buzz], parameters: [])).start(atTime: CHHapticTimeImmediate)
        await pause(1)
        try await engine.stop()
    }

    private static func play(_ sound: SystemSoundID) async {
        await withCheckedContinuation { done in AudioServicesPlaySystemSoundWithCompletion(sound) { done.resume() } }
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }
}
