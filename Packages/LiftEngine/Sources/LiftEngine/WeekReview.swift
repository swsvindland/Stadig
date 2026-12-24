import Foundation
import SystemCore

/// The week the week's questions are about, and what they ask: each Stadig Lift session in it, how
/// the person recovered between them, and each regular class that has nothing logged for it.
public struct WeekReview: Hashable, Sendable {
    public struct Session: Hashable, Sendable, Identifiable {
        public var id: UUID
        public var day: Day
        public var title: String

        public init(id: UUID, day: Day, title: String) {
            self.id = id
            self.day = day
            self.title = title
        }
    }

    /// A regular class on a day with nothing of its kind logged near it.
    public struct Class: Hashable, Sendable, Identifiable {
        public var classDay: ClassDay
        public var activity: RecurringActivity

        public init(classDay: ClassDay, activity: RecurringActivity) {
            self.classDay = classDay
            self.activity = activity
        }

        public var id: ClassDay { classDay }
        public var day: Day { classDay.day }

        /// The class as it was declared, logged on its day at its time of day: what Went saves.
        public func log(timeZone: TimeZone = .current) -> ActivityLog {
            let hour =
                switch activity.timeOfDay {
                case .morning: 7
                case .midday: 12
                case .evening: 18
                }
            return ActivityLog(
                type: activity.activity, start: day.at(hour: hour, minute: 0, timeZone: timeZone), minutes: activity.minutes,
                intensity: activity.intensity, source: .declared(activity.id))
        }

        /// Whether one of its kind is logged within a day of it, as Discipline reads a class: then it isn't asked about.
        public func isLogged(in activities: [ActivityLog], timeZone: TimeZone) -> Bool {
            activities.contains { $0.type == activity.activity && abs(Day($0.start, timeZone: timeZone).days(until: day)) <= 1 }
        }
    }

    /// The Monday the week starts on.
    public var week: Day
    public var sessions: [Session]
    public var classes: [Class]
    public var answers: WeekAnswers

    public init(week: Day, sessions: [Session], classes: [Class], answers: WeekAnswers) {
        self.week = week
        self.sessions = sessions
        self.classes = classes
        self.answers = answers
    }

    public var range: DayRange { DayRange(week, week.adding(days: 6)) }

    /// Whether "Did you recover between sessions?" is asked: there were sessions to recover between.
    public var asksRecovered: Bool { !sessions.isEmpty }

    /// When "Log something else" starts: the week's last day at 18:00, or now if that's still to come.
    public func logOtherStart(now: Date, timeZone: TimeZone) -> Date {
        min(now, range.end.at(hour: 18, minute: 0, timeZone: timeZone))
    }

    /// Every question answered: each session's effort, recovering, and no class left to ask about.
    public var complete: Bool {
        classes.isEmpty && sessions.allSatisfy { answers.effort(for: $0.id) != nil } && (!asksRecovered || answers.recovered != nil)
    }

    /// The week the questions ask about on a day: on a Sunday the week ending that day, otherwise the
    /// week before, so every day has a week to ask about and the questions wait to be answered.
    public static func weekAsked(on today: Day) -> Day {
        today.weekday == .sunday ? today.startOfWeek : today.startOfWeek.adding(days: -7)
    }

    /// The week's questions for today, or nil when there's nothing to ask: the week put away, every
    /// question answered, or no session and no unlogged class in it. Classes are asked about from
    /// `since` (the day the person started), so a class declared at setup isn't asked about for the
    /// days before.
    public static func due(
        today: Day, sessions: [SessionRecord], activities: [ActivityLog], recurring: [RecurringActivity], answers: [WeekAnswers],
        since: Day
    ) -> WeekReview? {
        let week = weekAsked(on: today)
        let last = min(week.adding(days: 6), today)
        let saved = WeekAnswers.saved(for: week, in: answers)
        guard !saved.putAway else { return nil }
        let held =
            sessions
            .filter { $0.day >= week && $0.day <= last && !$0.workSets.isEmpty }
            .sorted { $0.start < $1.start }
            .map { Session(id: $0.id, day: $0.day, title: $0.title) }
        var classes: [Class] = []
        let skipped = Set(saved.skipped)
        let first = max(week, since)
        for day in first <= last ? DayRange(first, last).days : [] {
            for activity in recurring where activity.weekdays.contains(day.weekday) {
                let item = Class(classDay: ClassDay(recurringID: activity.id, day: day), activity: activity)
                // The device's own zone, the one `ActivityLog.day` reads.
                if !item.isLogged(in: activities, timeZone: .current), !skipped.contains(item.classDay) { classes.append(item) }
            }
        }
        let review = WeekReview(week: week, sessions: held, classes: classes, answers: saved)
        guard !held.isEmpty || !classes.isEmpty, !review.complete else { return nil }
        return review
    }
}
