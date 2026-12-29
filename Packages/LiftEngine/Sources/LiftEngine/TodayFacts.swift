import ExerciseLibrary
import Foundation
import SystemCore

// What Today decides before any words: the hero's eyebrow, its contents line and the extras after
// the hour, this week's strip and the day's note. Each platform words them for itself.

/// The facts behind the hero's lines about a planned session.
public enum HeroFacts {
    /// Where the session sits in its block.
    public enum Stage: Hashable, Sendable {
        case assessment
        case deload
        /// 1-based: the plan's zero-based week, plus one.
        case week(Int)
    }

    public struct Eyebrow: Hashable, Sendable {
        /// nil when today isn't a training day for it ("Next session"); else the session's place in the week.
        public var sessionIndex: Int?
        public var sessionCount: Int
        public var stage: Stage?
        public var checkIn: Bool
    }

    public struct Contents: Hashable, Sendable {
        /// The first lifts by the short name of what they score (the exercise's own name where that's
        /// taken), lowercased.
        public var liftNames: [String]
        /// Main and accessory lifts past the names.
        public var moreLifts: Int
        /// Every item, said when the session has no lifts.
        public var exerciseCount: Int
        /// Lifting sets, as the summary counts them: warm-up drills, mobility and conditioning aren't
        /// sets, and a rest-pause or drop set is the two it stands in for.
        public var sets: Int
    }

    /// The room the session ends with, where the gym has one.
    public struct Heat: Hashable, Sendable {
        /// Lowercased.
        public var name: String
        public var minutes: Int?
    }

    /// What's offered after the hour, in the session's order. Each is nil when there's nothing to show.
    public struct Extras: Hashable, Sendable {
        public var mobilityMinutes: Int?
        public var heat: Heat?
    }

    public static func eyebrow(plan: SessionPlan, next: NextSession) -> Eyebrow {
        Eyebrow(
            sessionIndex: next.scheduledToday ? min(next.doneThisWeek + 1, max(1, next.plannedThisWeek)) : nil,
            sessionCount: next.plannedThisWeek, stage: plan.stage, checkIn: plan.checkIn)
    }

    public static func contents(plan: SessionPlan, catalog: ExerciseCatalog, names count: Int = 3) -> Contents {
        let lifts = plan.items.filter(\.isStrength).filter { $0.block == .main || $0.block == .accessory }
        var names: [String] = []
        for lift in lifts.prefix(count) {
            let exercise = catalog.resolve(lift.exerciseID)
            let short = exercise.strength?.category.label ?? exercise.name
            names.append(names.contains(short.lowercased()) ? exercise.name.lowercased() : short.lowercased())
        }
        let sets = plan.items.filter(\.isStrength).flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets }
        return Contents(liftNames: names, moreLifts: lifts.count - names.count, exerciseCount: plan.items.count, sets: sets)
    }

    /// The minutes of mobility the session offers, nil with none.
    public static func mobilityMinutes(plan: SessionPlan) -> Int? { plan.mobilityMinutes > 0 ? plan.mobilityMinutes : nil }

    public static func heat(plan: SessionPlan, catalog: ExerciseCatalog) -> Heat? {
        guard let item = plan.items.first(where: { $0.block == .recovery }) else { return nil }
        return Heat(name: catalog.resolve(item.exerciseID).name.lowercased(), minutes: item.seconds.map { $0 / 60 })
    }

    public static func extras(plan: SessionPlan, catalog: ExerciseCatalog) -> Extras {
        Extras(mobilityMinutes: mobilityMinutes(plan: plan), heat: heat(plan: plan, catalog: catalog))
    }
}

extension SessionPlan {
    /// Where the session sits in its block: Today says it over the session's name, and the scoreboard over its tape. Nil outside a block.
    public var stage: HeroFacts.Stage? {
        if assessment { return .assessment }
        if deload { return .deload }
        return week.map { .week($0 + 1) }
    }
}

/// One day of the week strip on Today.
public struct WeekStripEntry: Hashable, Sendable, Identifiable {
    public var day: Day
    public var trained: Bool
    public var planned: Bool
    public var isToday: Bool
    public var id: Day { day }
}

extension ThisWeek {
    /// Monday to Sunday of today's week: the days trained, and the training days from today on.
    public static func days(sessions: [SessionRecord], trainingDays: [Weekday], today: Day) -> [WeekStripEntry] {
        let monday = today.startOfWeek
        let sunday = monday.adding(days: 6)
        let trained = Set(sessions.lazy.map(\.day).filter { $0 >= monday && $0 <= sunday })
        let training = Set(trainingDays)
        return (0..<7).map { offset in
            let day = monday.adding(days: offset)
            let done = trained.contains(day)
            return WeekStripEntry(day: day, trained: done, planned: !done && day >= today && training.contains(day.weekday), isToday: day == today)
        }
    }
}

/// The one line said under the hero, when the day needs it.
public enum DayNote: Hashable, Sendable {
    /// Not scheduled today, training expected, and the next day of it, nil when a trip has the week's.
    case restDay(next: Day?)
    /// The life mode expects no training.
    case nothingExpected
    /// The plan's first note, less the assessment's own: that one goes on the assessment's page.
    case plan(String)

    public static func note(plan: SessionPlan, next: NextSession, life: LifeModeEffects) -> DayNote? {
        // A rest day without a next day has a trip coming. With no training days at all there's nothing to rest from.
        if !next.scheduledToday, life.trainingExpected, next.nextDay != nil || next.plannedThisWeek > 0 { return .restDay(next: next.nextDay) }
        if !life.trainingExpected { return .nothingExpected }
        return plan.notes.dropFirst(plan.assessment ? 1 : 0).first.map { .plan($0) }
    }
}
