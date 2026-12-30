import Foundation

// What the next session's widget shows as Kotlin receives it: `BridgeJSON` of these values, decoded into `:lift:shared`'s
// `WidgetContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them; `widget-screen.json`,
// `widget-screen-rest-day.json`, `widget-screen-empty.json` and `widget-cards.json` in `Android/bridge/Contract` hold the two sides to one
// shape (ContractTests says how to change it). The rules are AppContract's. The facts are LiftEngine's (`NextSessionCard`); the words are
// Kotlin's.
//
// Kotlin keeps the answer in a file and the widget draws from that, with the app closed and no Swift loaded, on days that come long after
// it was asked for. So what changes with the day is said ahead, for each day on which it does.

struct WidgetScreen: Codable, Equatable {
    /// Nil before setup.
    var card: WidgetCard?
}

struct WidgetCard: Codable, Equatable {
    /// The session's name, as Today has it; nil when the block has nothing next, and then there's no badge, lift or count either.
    var title: String?
    /// The names of its first lifts, five at most.
    var exercises: [String]
    /// The week's sessions, of which each reading has how many are done.
    var planned: Int
    /// By day, from the day before it was asked for: the phone can be taken to where it's still that day. One holds until the next one's
    /// day has come, the last for good, and the first for any day before it.
    var readings: [WidgetReading]
}

struct WidgetBadge: Codable, Equatable {
    /// deload, assessment or life.
    var kind: String
    /// The assessment's week, from 1.
    var week: Int?
    /// The life mode's name, the engine's words.
    var label: String?
}

/// What goes by the day.
struct WidgetReading: Codable, Equatable {
    /// The first day it holds, as "2026-12-12".
    var from: String
    /// today, next, upNext or past: which way the session's day has gone.
    var day: String
    /// next: its weekday, from 1 for Monday.
    var weekday: Int?
    /// What stands over the session in place of "Next session".
    var badge: WidgetBadge?
    /// The session's length; nil once its day has gone.
    var minutes: Int?
    /// The sessions done in that day's week, up to it.
    var done: Int
}
