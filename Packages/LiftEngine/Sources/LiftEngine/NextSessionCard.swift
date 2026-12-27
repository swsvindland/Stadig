import ExerciseLibrary
import SystemCore

/// The next session as the home screen's widget shows it, before any words: today's as Today has it, or the next training day's.
public struct NextSessionCard: Hashable, Sendable {
    /// What stands over it in place of "Next session".
    public enum Badge: Hashable, Sendable {
        case deload
        /// The assessment's week, from 1.
        case assessment(week: Int)
        /// What keeps the person from training.
        case life(LifeModeKind)
    }

    /// As many lifts as it names.
    public static let mostExercises = 5

    public var title: String
    public var badge: Badge?
    /// The session's day: today, or the next training day. How it reads on a later day is `NextSessionDay`'s.
    public var day: Day?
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
        switch next.mesocycle.block.week(of: today) {
        case .deload: badge = .deload
        case .loading(let week) where next.mesocycle.block.kind == .assessment: badge = .assessment(week: week + 1)
        default: badge = nil
        }
        if !analysis.life.trainingExpected { badge = analysis.life.active.first.map { .life($0.kind) } }
        day = next.scheduledToday ? today : next.nextDay
        weekStart = today.startOfWeek
        let lifts = plan.map { $0.items.filter(\.isStrength).map(\.exerciseID) } ?? next.day.strengthSlots.map(\.exerciseID)
        exercises = lifts.prefix(Self.mostExercises).map { catalog.resolve($0).name }
        done = next.doneThisWeek
        planned = next.plannedThisWeek
        minutes = plan?.estimatedMinutes ?? minutesWithoutPlan()
    }
}
