import Foundation
import SystemCore

/// What Up next says of the week's check-in, beside its reason: which week it's for, and what it did to
/// the calories.
public struct CheckInNote: Hashable, Sendable {
    public enum When: String, CaseIterable, Sendable {
        /// The one made on Sunday for the week ahead, until its Monday.
        case nextWeek
        case today
        /// An earlier day's, which is said by its weekday (`day`).
        case past
    }

    /// The day it's dated.
    public var day: Day
    public var when: When
    /// How many more calories a day than the one before it, fewer under 0; nil when it holds: under 5
    /// either way, or with none before it.
    public var change: Double?

    public init(_ checkIn: CheckIn, previous: CheckIn?, today: Day) {
        day = checkIn.day
        when = checkIn.day > today ? .nextWeek : checkIn.day == today ? .today : .past
        let delta = checkIn.kcal - (previous?.kcal ?? checkIn.kcal)
        change = abs(delta) >= 5 ? delta : nil
    }
}

extension CheckIns {
    /// The check-in whose three questions can be answered or changed, on Today and under Plan's
    /// check-ins: the newest of `checkIns` (oldest first; an answer goes on it, `PlanEdits.answered`; on
    /// Sunday, next week's, dated Monday), while a cut or mini-cut asks them
    /// (`MacroAnalysis.asksHowItFelt`). The next check-in takes its place when it's made, leaving this
    /// one's answers as they were. It's a week's own, or one that took its place midweek carrying its
    /// answers (a plan started, your own targets set); a plan's first targets have no week behind them
    /// to ask about.
    public static func answerable(_ checkIns: [CheckIn], asksHowItFelt: Bool, today: Day) -> CheckIn? {
        guard asksHowItFelt, let latest = newest(checkIns, today: today) else { return nil }
        let previous = checkIns.last { $0.day < latest.day }
        return latest.answers != nil || isWeekly(latest, after: previous) ? latest : nil
    }
}
