import Foundation
import SystemCore

/// When the foods being logged were eaten: now, a little while ago, or any time of the day.
public enum LogTime {
    /// Minutes ago offered as one tap.
    public static let recent = [30, 60, 120]

    /// How far back a time picked ahead of the clock can still mean last night.
    public static let lastNight: TimeInterval = 6 * 3600

    /// What a time says of itself where it's picked. The app words it.
    public enum Label: Hashable, Sendable {
        case now
        /// One of ``recent``.
        case ago(minutes: Int)
        case at(Date)
        /// A time that needs its day said, with the day to say: another day's page names itself, since food
        /// logged in another time zone can put the next day's hours on it, and a time picked on today's
        /// that was last night's names its own.
        case onDay(Day, at: Date)
    }

    /// When something logged now was eaten: the time picked, else now; on another day being logged
    /// to, the same time of day there.
    public static func date(picked: Date?, day: Day, today: Day, now: Date, calendar: Calendar) -> Date {
        if let picked { return picked }
        guard day != today else { return now }
        return day.at(sameTimeAs: now, calendar: calendar)
    }

    /// When each of a meal's `count` foods was eaten: a second apart from `start`, so they keep their
    /// order, and all of them on the day it's on. Logged in a day's last seconds, the meal ends with the
    /// day rather than running into the next.
    public static func apart(_ count: Int, from start: Date, calendar: Calendar) -> [Date] {
        let midnight = Day(start, calendar: calendar).adding(days: 1).date(calendar: calendar)
        let runsOver = start.addingTimeInterval(Double(count - 1)) >= midnight
        let first = runsOver ? midnight.addingTimeInterval(-Double(count)) : start
        return (0..<count).map { first.addingTimeInterval(Double($0)) }
    }

    /// A day at a time of day, to the minute, for the time choices.
    public static func onDay(_ day: Day, at time: Date, calendar: Calendar) -> Date {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let clock = gregorian.dateComponents([.hour, .minute], from: time)
        return day.at(hour: clock.hour ?? 12, minute: clock.minute ?? 0, calendar: calendar)
    }

    /// What the time foods would be logged at says of itself: a time within two minutes of one of
    /// ``recent`` is that one.
    public static func label(picked: Date?, day: Day, today: Day, now: Date, calendar: Calendar) -> Label {
        let date = date(picked: picked, day: day, today: today, now: now, calendar: calendar)
        if day != today { return .onDay(day, at: date) }
        guard let picked else { return .now }
        let minutes = Int((now.timeIntervalSince(picked) / 60).rounded())
        if let match = recent.first(where: { abs($0 - minutes) <= 2 }) { return .ago(minutes: match) }
        let own = Day(date, calendar: calendar)
        return own == day ? .at(date) : .onDay(own, at: date)
    }

    /// A time picked on the wheel for today means today, even if that's later on: 7 PM picked at
    /// noon is this evening, and so is 6:30 PM picked at 6 AM. Only a real last night is yesterday:
    /// 11:30 PM picked just after midnight.
    public static func nearest(_ picked: Date, now: Date, calendar: Calendar) -> Date {
        guard picked > now, let yesterday = calendar.date(byAdding: .day, value: -1, to: picked) else { return picked }
        return now.timeIntervalSince(yesterday) <= lastNight ? yesterday : picked
    }
}
