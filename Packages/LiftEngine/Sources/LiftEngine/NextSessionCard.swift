import ExerciseLibrary
import SystemCore

/// The next session as the home screen's widget shows it, before any words: today's as Today has it, or the next training day's.
public struct NextSessionCard: Hashable, Sendable {
    /// What stands over it in place of "Next session".
    public enum Badge: Hashable, Sendable {
        case deload
        /// The assessment's week, from 1.
        case assessment(week: Int)
        /// While something keeps the person from training: the first mode in force as they were entered, which can be another one.
        case life(LifeModeKind)
    }

    /// As many lifts as it names.
    public static let mostExercises = 5

    public var title: String
    /// The day's own name, which the plan's title begins with: that one says "deload" or "minimum dose" of the day it was made on.
    public var name: String
    public var badge: Badge?
    /// The session's day: today, or the next training day. How it reads on a later day is `NextSessionDay`'s.
    public var day: Day?
    /// Whether that day is one of a trip's. Only today can be: no other day of a trip is the next session's (`Analyst.nextSession`).
    public var isAway: Bool
    /// The first day of the week `done` counts.
    public var weekStart: Day
    /// The names of its first lifts.
    public var exercises: [String]
    public var done: Int
    public var planned: Int
    public var minutes: Int?

    /// Nil when the block has no next session. `plan` is today's session as Today shows it: the planner's swaps for an injury or missing
    /// gear, crunch mode's minutes. Without one it's the block's own day, with `minutesWithoutPlan`, the day's as Plan shows it.
    public init?(
        analysis: LiftAnalysis, plan: SessionPlan?, minutesWithoutPlan: @autoclosure () -> Int, catalog: ExerciseCatalog, today: Day
    ) {
        guard let next = analysis.next else { return nil }
        title = plan?.title ?? next.day.name
        name = next.day.name
        badge = Self.badge(next.mesocycle.block, life: analysis.life, on: today)
        day = next.scheduledToday ? today : next.nextDay
        isAway = next.scheduledToday && analysis.vacations.contains { $0.contains(today) }
        weekStart = today.startOfWeek
        let lifts = plan.map { $0.items.filter(\.isStrength).map(\.exerciseID) } ?? next.day.strengthSlots.map(\.exerciseID)
        exercises = lifts.prefix(Self.mostExercises).map { catalog.resolve($0).name }
        done = next.doneThisWeek
        planned = next.plannedThisWeek
        minutes = plan?.estimatedMinutes ?? minutesWithoutPlan()
    }

    /// `block` is the one in force on `day`, reshaped around the trips, and `life` that day's.
    private static func badge(_ block: TrainingBlock?, life: LifeModeEffects, on day: Day) -> Badge? {
        if !life.trainingExpected { return life.active.first.map { .life($0.kind) } }
        guard let block else { return nil }
        switch block.week(of: day) {
        case .deload: return .deload
        case .loading(let week) where block.kind == .assessment: return .assessment(week: week + 1)
        default: return nil
        }
    }

    // MARK: On other days

    /// What goes by the day the card is read.
    public struct Reading: Hashable, Sendable {
        /// The first day it holds.
        public var from: Day
        public var day: NextSessionDay
        public var badge: Badge?
        /// The sessions done in that day's week, up to it.
        public var done: Int
        /// Nil once the session's day has gone.
        public var minutes: Int?
    }

    /// What it says on the days around `today`, for a widget that's drawn with nobody to ask: in order, and one holds until the next one's
    /// day has come. The badge and the count are what the records say of that very day, by the analysis's own rules; which way the session's
    /// day has gone is this card's, as it is on iOS's widget. A day that reads as the one before it has none.
    ///
    /// The first is the day before's, since a phone can be taken to where it's still yesterday. The last is that of the day after the
    /// session's or of the next Monday, whichever comes later: from there the session has gone by, its week is over, and the card asks for
    /// the app to be opened whatever else it says. Beyond that a badge must not stand for good, so every day on which a mode or a block is
    /// over has one too, and what begins on another day isn't said. So there are ten at the most, one a day, and one more for each mode and
    /// each block that ends later.
    ///
    /// The name, the lifts and the minutes are today's on each of them: another day's would take a plan of its own. A widget that's read
    /// ahead shows `name`, since `title` can say "deload" of a day that isn't in one.
    public func readings(mesocycles: [Mesocycle], sessions: [SessionRecord], lifeModes: [LifeModePeriod], today: Day) -> [Reading] {
        let vacations = PlanFacts.vacations(lifeModes, today: today)
        func reshaped(_ mesocycle: Mesocycle) -> TrainingBlock { mesocycle.reshaped(around: vacations).block }
        let blocks = Analyst.inOrder(mesocycles)
        func reading(on other: Day) -> Reading {
            let block = Analyst.current(blocks, on: other).map(reshaped)
            let day = NextSessionDay(day, isAway: isAway, on: other)
            return Reading(
                from: other, day: day, badge: Self.badge(block, life: LifeModes.effects(on: other, periods: lifeModes), on: other),
                done: Analyst.doneThisWeek(sessions, on: other), minutes: day == .past ? nil : minutes)
        }
        let last = max(weekStart.adding(days: 7), (day ?? today).adding(days: 1))
        // A year of five digits is a damaged backup's, and no date to whoever reads this.
        let ends = (lifeModes.compactMap(\.end) + blocks.map { reshaped($0).end }).filter { $0 >= last && $0.year < 9999 }
        var readings: [Reading] = []
        for other in DayRange(today.adding(days: -1), last).days + Set(ends).sorted().map({ $0.adding(days: 1) }) {
            let next = reading(on: other)
            if var before = readings.last {
                before.from = other
                if before == next { continue }
            }
            readings.append(next)
        }
        return readings
    }
}
