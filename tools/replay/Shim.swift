// What FrameSink reaches outside GogglesCore, stood in for on a Mac: the phone's notices, stores and text
// recognition. A stand-in says what it was asked to do, or holds it in memory; none touches the user's files.

import CoreImage
import Foundation
import GogglesCore
import Vision

// Text recognition. A screen written as text answers with its own rows; a picture is read by Vision on the Mac.
// Either way the answer comes after as long as the scenario says it took on the phone.
final class VNRecognizeTextRequest {
    enum Level { case accurate }
    struct Candidate { let string: String }
    struct Found {
        let boundingBox: CGRect
        let string: String
        func topCandidates(_ count: Int) -> [Candidate] { [Candidate(string: string)] }
    }
    var recognitionLevel = Level.accurate
    var results: [Found]?
}

struct VNImageRequestHandler {
    let image: CIImage
    init(ciImage: CIImage) { image = ciImage }

    func perform(_ requests: [VNRecognizeTextRequest]) throws {
        // The app's own trial picture is no frame of the scenario, and takes no time here.
        guard image.extent.height >= 600 else { return }
        let started = Date()
        let screen = Screen.of(image)
        let found = screen.text(), took = Screen.took.withLock { $0.isEmpty ? nil : $0.removeFirst() } ?? screen.ocr
        for request in requests { request.results = found }
        Thread.sleep(forTimeInterval: max(Double(took) / 1000 - Date().timeIntervalSince(started), 0))
        Replay.out("read  \(screen.name) in \(took) ms, \(found.count) lines: \(found.prefix(8).map(\.string).joined(separator: " | "))")
    }
}

/// In place of App/TextReading.swift: the same reading through the stand-ins above, and nothing of the phone.
enum TextReading {
    static let everyKey = "timeEveryReading"
    struct Result {
        var found: [(box: CGRect, text: String)] = []
        var performMs = 0, cpuMs = 0
        var firstProgressMs: Int?
        var input = "CIImage", queue = "replay"
        var variations: [String] = []
        var error: NSError?
    }
    static func perform(_ image: CIImage, buffer: CVPixelBuffer?) -> Result {
        let request = VNRecognizeTextRequest()
        let started = Date()
        try? VNImageRequestHandler(ciImage: image).perform([request])
        var result = Result()
        result.performMs = Int(Date().timeIntervalSince(started) * 1000)
        result.found = (request.results ?? []).compactMap { result in
            result.topCandidates(1).first.map { (box: result.boundingBox, text: $0.string) }
        }
        return result
    }
    static func memory() -> (available: Int, used: Int) { (0, 0) }
    static func setup() -> String { "text recognition: replay" }
    static func modelCache() -> String { "model cache: replay" }
}

final class UNNotificationSound { static let `default` = UNNotificationSound() }
final class UNMutableNotificationContent {
    var title = "", body = ""
    var sound: UNNotificationSound?
    var categoryIdentifier = ""
    var userInfo: [AnyHashable: Any] = [:]
}
/// The actions of a notice about a read war or a started raid. A build without them asks for none.
enum NoticeActions { static let category = "war", warKey = "war", raidAlone = "raid-alone", raidDuo = "raid-duo", raidKey = "raid" }
class UNNotificationTrigger {}
final class UNTimeIntervalNotificationTrigger: UNNotificationTrigger {
    let timeInterval: Double
    init(timeInterval: Double, repeats: Bool) { self.timeInterval = timeInterval }
}
struct UNNotificationRequest {
    let identifier: String
    let content: UNMutableNotificationContent
    let trigger: Any?
}
struct UNNotificationSettings {
    enum Setting { case enabled }
    let alertSetting = Setting.enabled, soundSetting = Setting.enabled
}
final class UNUserNotificationCenter {
    private static let shared = UNUserNotificationCenter()
    static func current() -> UNUserNotificationCenter { shared }
    /// As the system does it: a request that waits is replaced by a later one with its identifier.
    private var waiting: [String: DispatchWorkItem] = [:]
    private let lock = NSLock()
    /// The longest the app asks a notice to wait in a run.
    static let longestWait = 2.5
    func add(_ request: UNNotificationRequest, withCompletionHandler done: ((Error?) -> Void)? = nil) {
        let show = DispatchWorkItem {
            Replay.out("TOLD  \(request.content.title): \(request.content.body)")
            // What a tap on it goes by.
            Replay.out("KIND  \(request.identifier) \(request.content.userInfo["kind"] ?? "none")")
        }
        lock.withLock {
            waiting.removeValue(forKey: request.identifier)?.cancel()
            if let trigger = request.trigger as? UNTimeIntervalNotificationTrigger {
                waiting[request.identifier] = show
                DispatchQueue.global().asyncAfter(deadline: .now() + trigger.timeInterval, execute: show)
            } else {
                show.perform()
            }
        }
        done?(nil)
    }
    func getNotificationSettings(_ done: (UNNotificationSettings) -> Void) { done(UNNotificationSettings()) }
}

struct UIBackgroundTaskIdentifier: Equatable {
    let raw: Int
    static let invalid = UIBackgroundTaskIdentifier(raw: 0)
}
@MainActor final class UIDevice {
    enum BatteryState { case unknown, unplugged, charging, full }
    static let current = UIDevice()
    var isBatteryMonitoringEnabled = false
    var batteryLevel: Float { 0.5 }
    var batteryState: BatteryState { .unplugged }
}
@MainActor final class UIApplication {
    static let shared = UIApplication()
    func beginBackgroundTask(expirationHandler: @escaping @Sendable () -> Void) -> UIBackgroundTaskIdentifier { .init(raw: 1) }
    func endBackgroundTask(_ task: UIBackgroundTaskIdentifier) {}
}

let kSystemSoundID_Vibrate = 4095
func AudioServicesPlaySystemSoundWithCompletion(_ sound: Int, _ done: (() -> Void)?) { done?() }

enum BuildInfo { static let identity = "replay" }
/// Says what the keyboard is handed, when it changes: the name a tap inserts, and the outcome the status begins with.
enum SharedStore {
    nonisolated(unsafe) private static var shown = " []"
    static func write(name: String, status: String) {
        let bar = "\(name) [\(status.contains(",") ? String(status.prefix { $0 != "," }) : "")]"
        if bar != shown { Replay.out("bar   " + bar) }
        shown = bar
    }
}

final class Place: @unchecked Sendable {
    static let shared = Place()
    let last: (latitude: Double, longitude: Double)? = nil
}

enum WarStore {
    nonisolated(unsafe) private static var log = WarLog()
    static func load() -> WarLog { log }
    static func start(with wars: WarLog) { log = wars }
    @discardableResult static func update(_ change: (inout WarLog) -> Void) -> WarLog {
        let before = log
        change(&log)
        if log.wars.map(\.war) != before.wars.map(\.war) {
            for entry in log.wars {
                let duels = entry.war.battles.map { battle in "\(battle.attacker) - \(battle.defender)" + (battle.winner.map { " (\($0))" } ?? "") }
                let lists = entry.war.lines.map(\.list)
                let count = "attack \(lists.filter { $0 == .attack }.count), defence \(lists.filter { $0 == .defence }.count), no list \(lists.filter { $0 == nil }.count)"
                Replay.out("SAVED \(log.wars.count) wars, this against \(entry.war.theirs ?? "?"): \(duels.joined(separator: ", ")) [\(count)] \(entry.war.outcome ?? "no outcome"), \(entry.war.score.ours)-\(entry.war.score.theirs)")
            }
        }
        return log
    }
}

enum RankStore {
    nonisolated(unsafe) private static var log = RankLog()
    static let banner = FileManager.default.temporaryDirectory.appendingPathComponent("replay-banner.jpg")
    static func load() -> RankLog { log }
    /// What the app's file would hold: a line is printed for each day a write changes.
    nonisolated(unsafe) private static var written = RankLog()
    @discardableResult static func update(later: Bool = false, _ change: (inout RankLog) -> Void) -> RankLog {
        change(&log)
        if later { return log }
        for day in log.measurements where written.measurements.first(where: { $0.day == day.day }) != day {
            Replay.out("RANK  \(day.day): \(day.stats.count) values: \(day.stats.sorted { $0.key < $1.key }.map { "\($0.key) = \($0.value)" }.joined(separator: " | "))")
        }
        written = log
        return log
    }
    static func save() { update { _ in } }
}

enum WishlistStore {
    static let markKey = "wishlistMark", standardMark = "*"
    nonisolated(unsafe) private static var lists: [Wishlist] = []
    static func load() -> [Wishlist] { lists }
    @discardableResult static func update(_ change: (inout [Wishlist]) -> Void) -> [Wishlist] {
        let before = lists
        change(&lists)
        for list in lists {
            for (item, seen) in list.scans ?? [:] where before.first(where: { $0.name == list.name })?.scans?[item] != seen {
                Replay.out("KEPT  \(list.name): \(item), quality \(seen.quality.map { "\($0.lowerBound)-\($0.upperBound)" } ?? "none")")
            }
        }
        return lists
    }
}

// Raids. run.py leaves out what follows for a build that does not count them.
enum RaidStore {
    nonisolated(unsafe) private static var log = RaidLog()
    static func load() -> RaidLog { log }
    @discardableResult static func update(_ change: (inout RaidLog) -> Void) -> RaidLog {
        change(&log)
        Replay.out("RAID  " + log.entries.map { "\($0.raid) \($0.cost)\($0.berserk ? " berserk" : "")" }.joined(separator: ", "))
        return log
    }
}
