import Foundation
import SystemCore

/// The log a mark on a dose makes: taken, skipped, or one outside the plan. Whoever asks saves it, and deletes the mark it takes the
/// place of (`DueDose.log`). `today` is the day the person is looking at as today, which may be a moment behind the clock at midnight.
public enum DoseMarks {
    /// When a dose marked now was taken: now today; on a day being caught up, its time of day there.
    public static func date(_ time: DoseTime, on day: Day, today: Day, settings: MacroSettings, now: Date, calendar: Calendar) -> Date {
        day == today ? now : day.at(minutes: settings.minutes(time), calendar: calendar)
    }

    /// The doses taken, but for those that were already. A skipped one is taken after all. None on a day ahead.
    public static func taken(
        _ doses: [DueDose], on day: Day, today: Day, settings: MacroSettings, now: Date, calendar: Calendar
    ) -> [SupplementLog] {
        guard day <= today else { return [] }
        return doses.filter { !$0.taken }.map { log($0, on: day, today: today, settings: settings, now: now, calendar: calendar, taken: true) }
    }

    /// A dose deliberately skipped, so it stops asking. The day isn't looked at: a caller that can be on a day ahead does that.
    public static func skipped(
        _ dose: DueDose, on day: Day, today: Day, settings: MacroSettings, now: Date, calendar: Calendar
    ) -> SupplementLog {
        log(dose, on: day, today: today, settings: settings, now: now, calendar: calendar, taken: false)
    }

    /// A dose outside the plan: one more, now, or in the morning of a day being caught up. As many as the first dose has, unless
    /// `count` says. Nil on a day ahead.
    public static func extra(
        _ supplement: Supplement, count: Double? = nil, on day: Day, today: Day, settings: MacroSettings, now: Date, calendar: Calendar
    ) -> SupplementLog? {
        guard day <= today else { return nil }
        return SupplementLog(
            supplement: supplement, doseID: nil, date: date(.morning, on: day, today: today, settings: settings, now: now, calendar: calendar),
            day: day, count: count ?? supplement.doses.first?.count ?? supplement.facts.servingCount, updatedAt: now)
    }

    private static func log(
        _ due: DueDose, on day: Day, today: Day, settings: MacroSettings, now: Date, calendar: Calendar, taken: Bool
    ) -> SupplementLog {
        SupplementLog(
            supplement: due.supplement, doseID: due.dose.id,
            date: date(due.dose.time, on: day, today: today, settings: settings, now: now, calendar: calendar), day: day, count: due.dose.count,
            taken: taken, updatedAt: now)
    }
}
