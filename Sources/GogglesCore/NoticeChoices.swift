import Foundation

/// The switches of the Notifications page. Each is on until the player turns it off.
public enum NoticeChoice: String, CaseIterable {
    case item, record, war, warStart, warList, warRead, warAgain, raid, captureStopped

    public var key: String { "notice-\(rawValue)" }
    /// Read so that a switch given as text, as a launch argument or a replay scenario gives it, counts too.
    public func isOn(in defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: key) == nil || defaults.bool(forKey: key) }
}

/// What a notice of the system, or a stop's signal, is about.
public enum NoticeKind: String, CaseIterable, Sendable {
    case item, record, warStart, warList, warRead, warAgain, warScrollAgain, stop, recordStop, itemStop, raid, captureStopped

    /// Where a notification carries its kind. Its identifier does not tell the record's stop from the war's.
    public static let infoKey = "kind"

    /// The switches that all have to be on for it: the war's own switch covers every notice of the war.
    public var choices: [NoticeChoice] {
        switch self {
        case .item, .itemStop: [.item]
        case .record, .recordStop: [.record]
        case .warStart: [.war, .warStart]
        case .warList: [.war, .warList]
        case .warRead: [.war, .warRead]
        case .warAgain: [.war, .warAgain]
        case .warScrollAgain, .stop: [.war]
        case .raid: [.raid]
        case .captureStopped: [.captureStopped]
        }
    }

    /// The setting that says how a stop is signalled; "none", and no setting at all, is no signal.
    public static let stopSignalKey = "stopSignal"

    /// Whether stops are signalled in a war that is already read too. On until the player turns it off.
    public static let stopSignalInReadWarKey = "stopSignalInReadWar"

    /// Whether the phone also vibrates three times when a page that is scrolled is read: the war, the player record, and an
    /// item whose adornments had to be read. Off until the player turns it on.
    public static let warReadVibrationKey = "warReadVibration"
    public func vibrates(in defaults: UserDefaults = .standard) -> Bool {
        [.warRead, .record, .item].contains(self) && isSent(in: defaults) && defaults.bool(forKey: Self.warReadVibrationKey)
    }

    /// A notice about stops, that one is taken or that all are read, is also only sent with a stop signal chosen.
    public func isSent(in defaults: UserDefaults = .standard) -> Bool {
        choices.allSatisfy { $0.isOn(in: defaults) } && (![.stop, .recordStop, .itemStop].contains(self) || (defaults.string(forKey: Self.stopSignalKey) ?? "none") != "none")
    }
}

/// The pages that are read stop by stop, each under the switch of its own notices.
public enum ScrolledPage {
    case war, record, item

    /// The kind of a notice about its stops.
    public var stop: NoticeKind {
        switch self {
        case .war: .stop
        case .record: .recordStop
        case .item: .itemStop
        }
    }
}

extension WarNotice {
    public var kind: NoticeKind {
        switch self {
        case .begun: .warStart
        case .ended: .warList
        case .read: .warRead
        case .already, .known, .changed: .warAgain
        case .short, .unplaced: .warScrollAgain
        }
    }

    /// What asks for a list to be scrolled again, in the notice and on the War page; nil for the others.
    public var scrollAgain: (title: String, detail: String)? {
        switch self {
        case let .short(list, attack, defence):
            (list == .attack ? String(localized: "Scroll Attack again") : String(localized: "Scroll Defense again"),
             String(localized: "\(attack) pairs read in Attack and \(defence) in Defense, and a war has as many in each."))
        case let .unplaced(pairs, list):
            (list.map { $0 == .attack ? String(localized: "Scroll Attack again") : String(localized: "Scroll Defense again") }
                ?? String(localized: "Scroll both lists again"),
             String(localized: "Pairs without a list: \(pairs). Scroll slower, so that each screen overlaps the one before."))
        default: nil
        }
    }
}

extension WarLog.Entry {
    /// What the war still lacks that only another scroll gives, as the notice of it would say it.
    public var scrollAgain: WarNotice? {
        let lists = war.lines.map(\.list)
        let attack = lists.count { $0 == .attack }, defence = lists.count { $0 == .defence }
        if war.unplaced > 0 {
            // Nothing can change in a war that is read and whose result the page gives.
            if isRead, war.outcome != nil { return nil }
            return .unplaced(war.unplaced, attack < defence ? .attack : defence < attack ? .defence : nil)
        }
        guard !isRead, war.ended.count == 2, attack != defence else { return nil }
        return .short(attack < defence ? .attack : .defence, attack: attack, defence: defence)
    }
}
