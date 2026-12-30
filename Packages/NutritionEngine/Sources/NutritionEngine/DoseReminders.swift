import Foundation
import SystemCore

/// A reminder of the doses still open at a time of day.
public struct DoseReminder: Hashable, Sendable, Identifiable {
    /// How the id of each begins, and of nothing else that's sent.
    public static let idPrefix = "dose-"

    public var day: Day
    public var time: DoseTime
    /// When it comes: the time on the clock that day.
    public var date: Date
    /// The doses still open then, which its "Taken" marks.
    public var doses: [DueDose]

    /// "dose-2026-12-29-morning". A phone finds what an earlier version of the app asked for by it, so it's never spelled another way.
    public var id: String { Self.id(day, time) }

    fileprivate static func id(_ day: Day, _ time: DoseTime) -> String { "\(idPrefix)\(day.iso)-\(time.rawValue)" }

    /// "Morning supplements".
    public var title: String { "\(time.label) supplements" }

    /// "Fish oil (2 softgels), Magnesium (1 capsule)", with the amounts as the locale writes them.
    ///
    /// It's the iPhone's notification. For Android each dose's name and amount go to Kotlin apart, which puts the phone's decimal mark in the
    /// amounts: in this sentence a point in a supplement's name would be taken for one.
    public func body(locale: Locale) -> String {
        doses.map { "\($0.supplement.name) (\($0.supplement.facts.amountLabel($0.dose.count, locale: locale)))" }.joined(separator: ", ")
    }
}

public enum DoseReminders {
    /// The reminders wanted, soonest first: each time of day with doses still open, today and the
    /// next two days, from now on. None while reminders or supplements are off.
    ///
    /// A bedtime past midnight is reminded of as its day begins, not the night after it: the times are the day's own here, as they are
    /// for the doses. The Log and ``MacroState/bedtime(on:calendar:)``, by which caffeine and late meals are judged, read one as that night's.
    public static func wanted(
        tracks: Bool, settings: MacroSettings, today: Day, now: Date, timeZone: TimeZone, doses: (Day) -> [DueDose]
    ) -> [DoseReminder] {
        guard tracks, settings.remindsOfDoses else { return [] }
        var wanted: [DoseReminder] = []
        for offset in 0..<3 {
            let day = today.adding(days: offset)
            let due = doses(day)
            for time in DoseTime.allCases {
                let open = due.filter { $0.dose.time == time && $0.open }
                guard !open.isEmpty else { continue }
                let date = day.at(minutes: settings.minutes(time), timeZone: timeZone)
                guard date > now else { continue }
                wanted.append(DoseReminder(day: day, time: time, date: date, doses: open))
            }
        }
        // The person's own times needn't be in the order of the day's parts.
        return wanted.sorted { ($0.date, $0.time) < ($1.date, $1.time) }
    }

    /// The ids of a day's reminders that have a dose open still, whether or not their time has come and whoever wants them: a reminder that's
    /// been shown stays while its own is one of these. `doses` are the day's.
    public static func open(on day: Day, doses: [DueDose]) -> [String] {
        DoseTime.allCases.filter { time in doses.contains { $0.dose.time == time && $0.open } }.map { DoseReminder.id(day, $0) }
    }

    /// Until when a time of day's reminder is worth giving on a phone that's late with it, one that was off, in minutes past its day's midnight:
    /// until the next of the person's times of day, or after the last until the day is over, and for two hours at the least. A bedtime past
    /// midnight has the morning after it, and isn't said the next evening.
    public static func worthGivingUntil(_ time: DoseTime, settings: MacroSettings) -> Int {
        let minutes = settings.minutes(time)
        let next = DoseTime.allCases.map(settings.minutes).filter { $0 > minutes }.min() ?? 24 * 60
        return max(next, minutes + 2 * 60)
    }
}
