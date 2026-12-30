import Foundation

// Which reminders there are, as Kotlin receives them. The mirror of `:macro:shared`'s `RemindersContract.kt`.

/// The switches of the reminders, and the times of day the doses' come at.
struct MacroReminderSettings: Codable, Equatable {
    var revision: Int
    /// The doses'. Off until the person turns them on.
    var on: Bool
    /// Those the stack has a dose at, morning first.
    var times: [MacroReminderTime]
    /// A fast's. On until the person turns them off.
    var fastAlerts: Bool
    /// Without it there's no fast to be reminded of, and no switch.
    var tracksMealTiming: Bool
}

struct MacroReminderTime: Codable, Equatable {
    /// A `DoseTime` raw value.
    var time: String
    /// "Morning".
    var label: String
    /// iOS's name of its picture.
    var symbol: String
    /// Past midnight.
    var minutes: Int
}

/// Changes one of them.
struct MacroReminderChange: Codable, Equatable {
    var action: String
    /// A `MacroReminderChangeKind` raw value.
    var kind: String
    /// How the switch should be, for "reminders" and "fastAlerts".
    var on: Bool?
    /// A `DoseTime` raw value and its minutes past midnight, for "doseTime".
    var time: String?
    var minutes: Int?
}

enum MacroReminderChangeKind: String, CaseIterable {
    case reminders, fastAlerts, doseTime
}
