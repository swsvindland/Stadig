import Foundation
import HealthBridge

/// When Health is read: when asked (Connect Apple Health, pull to refresh), on each change its
/// observer reports, and on a return to the app unless it was read in the last few minutes, since
/// the observer hears nothing while the app is suspended. An observer query calls its handler once
/// as it starts, which reports no change: that call counts as a return, so a launch (the launch
/// read, the scene becoming active, the observer starting) reads Health once. Weigh-ins are read
/// from where the last read left off, and their whole window only when the anchor may have passed
/// some by (`readsWholeWindow`).
struct HealthReads {
    enum Reason { case asked, changed, returned }

    /// A read this recent makes a return's read unnecessary.
    static let fresh: TimeInterval = 5 * 60
    /// How soon after the observer starts its own first call comes. A call later than this is a
    /// change: the first call may not have come at all.
    static let observerStartCall: TimeInterval = 10

    private(set) var last: Date?
    /// When the observer started, until its first call.
    private var observerStart: Date?
    /// The earliest moment this run has read Health's weigh-ins whole from, rather than by the anchor.
    private(set) var windowReadFrom: Date?

    mutating func observerStarted(at now: Date) { observerStart = now }

    /// Whether a read by anchor needs the whole window (weigh-ins from `since` on) read beside it.
    /// The anchor moves past samples Health hid (no permission yet, or given since in the Settings
    /// app) and those before the window, so the window is read whole once a run, after "Connect
    /// Apple Health" (`permissionAsked`), and when it reaches further back. A first read, with no
    /// anchor, is whole already.
    func readsWholeWindow(since: Date, anchored: Bool) -> Bool {
        anchored && (windowReadFrom.map { since < $0 } ?? true)
    }

    /// Notes that the weigh-ins from `since` on have been read, by anchor or whole.
    mutating func windowRead(since: Date) { windowReadFrom = min(since, windowReadFrom ?? since) }

    /// What Health hid before reading was allowed is there now, behind the anchor.
    mutating func permissionAsked() { windowReadFrom = nil }

    /// Whether to read Health for this reason now, noting the read when it is one.
    mutating func shouldRead(_ reason: Reason, now: Date) -> Bool {
        var reason = reason
        if reason == .changed, let start = observerStart {
            observerStart = nil
            if now.timeIntervalSince(start) < Self.observerStartCall { reason = .returned }
        }
        if reason == .returned, let last, now.timeIntervalSince(last) < Self.fresh { return false }
        last = now
        return true
    }
}

/// What to say about Apple Health on this device, honestly: whether anything reaches it, and where to
/// change that once iOS won't ask again. Where there's none (the Mac), only what Stadig Macro keeps in
/// its own synced records gets there.
enum HealthWords {
    static let notOnThisDevice =
        "Apple Health lives on iPhone, iPad, Apple Watch and Apple Vision Pro. Weigh-ins Stadig Macro reads from Health there reach this Mac with the rest of your log. Food you log here is saved to Health only from a device that has it: it stays in Stadig Macro and syncs to your other devices."

    /// Under Connect Apple Health on Today, for a device that's never been asked.
    static let offer = "What you log isn't saved to Health from this \(Platform.deviceName) yet, and weigh-ins from a scale don't come in."

    /// The way to this app's switches in Health. Vision Pro has Health's data without the Health app.
    static let whereToTurnOn =
        Platform.isVision
        ? "open Settings, tap Privacy & Security, then Health, then Stadig Macro."
        : "open the Health app, tap your profile picture, then Apps, then Stadig Macro."

    /// Beside "Apple Health" in Settings.
    static func status(_ connection: HealthConnection, disconnected: Bool = false, macrosOff: [HealthMacro] = []) -> String {
        if disconnected, connection != .unavailable { return "Disconnected" }
        if connection.savesFood, let first = macrosOff.first {
            return macrosOff.count == 1 ? "\(name(first).capitalized) turned off in Health" : "Some macros turned off in Health"
        }
        return switch connection {
        case .unavailable: "Not on this \(Platform.deviceName)"
        case .notAsked: "Not connected"
        case .connected: "Connected"
        case .foodOnly: "Weigh-ins turned off in Health"
        case .weighInsOnly: "Food turned off in Health"
        case .off: "Turned off in Health"
        }
    }

    private static func name(_ macro: HealthMacro) -> String {
        switch macro {
        case .protein: "protein"
        case .carbs: "carbs"
        case .fat: "fat"
        }
    }

    /// Under the rows in Settings: what's saved from this device as things are, with the person's own
    /// switch (`saves`) on or off, or Health `disconnected`, the macros turned off there (`macrosOff`), and how much Health wouldn't
    /// take (`refused`).
    static func note(
        _ connection: HealthConnection, saves: Bool, disconnected: Bool = false, macrosOff: [HealthMacro] = [], refused: Int = 0
    ) -> String? {
        let device = "this \(Platform.deviceName)"
        let days = "the last \(HealthBackfill.window) days"
        if disconnected, connection != .unavailable {
            return
                "Stadig Macro doesn't read from Health or save to it on \(device). What's already in Health stays there. Connect again and what you logged in \(days) goes in, if it isn't there yet."
        }
        let switchedOff = "Nothing you log is saved to Health while the switch is off."
        func turnOn(_ what: String, now: String) -> String {
            saves
                ? "\(now) To turn \(what) on, \(whereToTurnOn) What you logged in \(days) goes in then."
                : "\(switchedOff) To turn \(what) on in Health too, \(whereToTurnOn)"
        }
        if connection.savesFood, saves, !macrosOff.isEmpty {
            let weighIns = connection.savesWeighIns ? "" : " Weigh-ins aren't saved either."
            let names = macrosOff.map(name).formatted(.list(type: .and))
            return
                "Food is saved to Health from \(device) without \(names).\(weighIns) To change that, \(whereToTurnOn) Then disconnect and connect again here, and what you logged in \(days) gets what it's missing."
        }
        switch connection {
        case .unavailable: return nil
        case .notAsked:
            return
                "Nothing is saved to Health from \(device) until you connect it. Then what you logged in \(days) goes in, and weigh-ins from a scale come in."
        case .connected:
            guard saves else { return switchedOff }
            if refused > 0 {
                let things = refused == 1 ? "1 thing" : "\(refused) things"
                return "Health didn't take \(things) you logged. Stadig Macro tries again each time you open it."
            }
            return "Food and weigh-ins are saved to Health as you log them, from \(device) only. Something missing? Disconnect and connect again."
        case .foodOnly: return turnOn("weigh-ins", now: "Food is saved to Health from \(device), but weigh-ins aren't.")
        case .weighInsOnly: return turnOn("food", now: "Weigh-ins are saved to Health from \(device), but food isn't.")
        case .off: return turnOn("saving", now: "Nothing is saved to Health from \(device).")
        }
    }
}
