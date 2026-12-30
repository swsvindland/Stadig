import Foundation

/// The arithmetic behind the Health reads, kept free of HealthKit so it can be tested without data, and so Android's readings of Health
/// Connect go by the same.
public enum HealthMath {
    /// The day a stretch of sleep counts towards: a night ending between noon the previous day and
    /// noon on a day belongs to that day.
    public static func night(endingAt end: Date, calendar: Calendar) -> Day {
        let day = Day(end, calendar: calendar)
        return calendar.component(.hour, from: end) >= 12 ? day.adding(days: 1) : day
    }

    /// Hours asleep per night. Overlapping intervals (several sources recording the same night) count once.
    public static func sleepHours(_ intervals: [DateInterval], calendar: Calendar) -> [Day: Double] {
        Dictionary(grouping: intervals) { night(endingAt: $0.end, calendar: calendar) }
            .mapValues { mergedDuration($0) / 3600 }
    }

    /// Total time covered by the intervals, counting overlaps once.
    public static func mergedDuration(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var current: DateInterval?
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if let run = current, interval.start <= run.end {
                current = DateInterval(start: run.start, end: max(run.end, interval.end))
            } else {
                total += current?.duration ?? 0
                current = interval
            }
        }
        return total + (current?.duration ?? 0)
    }

    /// When a measurement was taken, which is kept by its day: now for today's, noon for an earlier one's.
    public static func sampleTime(_ day: Day, now: Date, calendar: Calendar) -> Date {
        let midnight = day.date(calendar: calendar)
        return day == Day(now, calendar: calendar)
            ? now
            : calendar.date(bySettingHour: 12, minute: 0, second: 0, of: midnight) ?? midnight
    }

    /// Age-predicted maximum heart rate (Tanaka: 208 − 0.7 × age).
    public static func maxHeartRate(age: Int) -> Double { 208 - 0.7 * Double(age) }

    /// RPE 1–10 from a session's average heart rate as a share of max: about 2 at 50%, two points per
    /// further 10%, 10 from 90% up.
    public static func intensity(averageHeartRate: Double, maxHeartRate: Double) -> Int? {
        guard averageHeartRate > 0, maxHeartRate > 0 else { return nil }
        let share = averageHeartRate / maxHeartRate
        return clamp(Int((2 + (share - 0.5) * 20).rounded()), 1, 10)
    }

    /// Whole years between a date of birth and `date`; nil when the birth date is incomplete or later.
    /// HealthKit gives the birth date in Gregorian components whatever the person's calendar, so
    /// they're read in a Gregorian calendar (in `calendar`'s time zone): read in the Buddhist calendar,
    /// 1990 would be 1447 CE and the age 579.
    public static func age(birth: DateComponents, on date: Date, calendar: Calendar) -> Int? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard birth.year != nil, let born = gregorian.date(from: birth),
            let years = gregorian.dateComponents([.year], from: born, to: date).year, years >= 0
        else { return nil }
        return years
    }

    /// The mean of each day's samples. HealthKit works it out by itself; Health Connect hands over the samples as they are.
    public static func dailyAverages(_ samples: [(Date, Double)], calendar: Calendar) -> [Day: Double] {
        Dictionary(grouping: samples) { Day($0.0, calendar: calendar) }
            .mapValues { day in day.reduce(0) { $0 + $1.1 } / Double(day.count) }
    }

    // MARK: A reading cut short

    /// The first night a reading has all of, when it has only what began from `moment` on. Nights go from noon to noon, and it's the one that
    /// starts with the second noon after `moment`. Of the night with `moment` in it, a stretch that began earlier may be missing. So may one
    /// of the night after it: somebody who works nights and fell asleep before `moment` can sleep on past the first noon.
    public static func firstWholeNight(after moment: Date, calendar: Calendar) -> Day {
        night(endingAt: moment, calendar: calendar).adding(days: 2)
    }

    /// The first day a reading has all of, when it has only what began from `moment` on: the next one.
    public static func firstWholeDay(after moment: Date, calendar: Calendar) -> Day {
        Day(moment, calendar: calendar).adding(days: 1)
    }

    /// What's known of each day once a reading has come. From `first` on it's what was read, so a day that isn't in it has nothing any more.
    /// Before `first` the reading was cut short, which says nothing about the person: what was known stands, each day kept or replaced whole.
    /// Nil is a reading that wasn't cut short.
    public static func days<Value>(_ read: [Day: Value], wholeFrom first: Day?, known: [Day: Value]) -> [Day: Value] {
        guard let first else { return read }
        return known.filter { $0.key < first }.merging(read.filter { $0.key >= first }) { $1 }
    }

    /// One entry per day from `start` through `end`; empty when no day in the range has any data.
    public static func recoveryDays(
        from start: Day, through end: Day, sleep: [Day: Double], hrv: [Day: Double],
        restingHeartRate: [Day: Double]
    ) -> [RecoveryDay] {
        guard start <= end else { return [] }
        let days = DayRange(start, end).days.map {
            RecoveryDay(day: $0, sleepHours: sleep[$0], hrv: hrv[$0], restingHeartRate: restingHeartRate[$0])
        }
        return days.contains { $0 != RecoveryDay(day: $0.day) } ? days : []
    }
}

/// What a stretch of a night was, by the names Health Connect has for its stages.
public enum SleepStage: String, CaseIterable, Sendable {
    case sleeping, light, deep, rem
    /// A night saved without any stages counts from its start to its end.
    case whole
    case awake
    case awakeInBed = "awake_in_bed"
    case outOfBed = "out_of_bed"

    public var isAsleep: Bool {
        switch self {
        case .sleeping, .light, .deep, .rem, .whole: true
        case .awake, .awakeInBed, .outOfBed: false
        }
    }

    /// Whether a stretch by this name counts as sleep. One there's no name for doesn't.
    public static func isAsleep(_ name: String) -> Bool { SleepStage(rawValue: name)?.isAsleep ?? false }
}
