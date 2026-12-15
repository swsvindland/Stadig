import ExerciseLibrary
import Foundation
import SystemCore

// What a session's cardio slot turns into on the day: which piece, and what it asks for (`CardioProgression`).

extension SessionPlanner {
    /// The piece a slot gets today and its plan: the block's window and this day's slice, easy in a deload and the first week
    /// back. `exercise` is the slot's own, or the stand-in `resolveSlots` found, which goes by its own logs and intervals.
    static func conditioning(
        _ slot: SlotPlan, exercise: Exercise, easy: Bool, of mesocycle: Mesocycle, context: PlanningContext
    ) -> (exercise: Exercise, plan: ConditioningPlan) {
        var exercise = standIn(exercise, for: slot, context: context)
        let slice = slot.conditioning?.minutes ?? 15
        let window = CardioProgression.window(of: mesocycle, goals: context.profile.goals)
        if easy, exercise.conditioning?.style == .intervals {
            let availability = context.todaysGym.availability
            let twin = Drills.steadyTwin(of: exercise, in: context.catalog.all) {
                availability.allows($0) && !context.life.excludes($0) && !context.settings.avoid.contains($0.id)
            }
            // Nothing steady to go to: the same machine at an even pace. Its numbers are for intervals, so it asks for none.
            guard let twin else {
                return (exercise, ConditioningPlan(minutes: min(window.lowerBound, slice), zones: 2...2, style: .steady))
            }
            exercise = twin
        }
        let plan = CardioProgression.plan(
            for: exercise, slice: slice, window: window, easy: easy, logs: context.cardio[exercise.id] ?? [],
            distance: context.profile.units.distance)
        return (exercise, plan)
    }

    /// The nearest swap for a machine's steady piece is the same machine's intervals, and someone who can't have the one
    /// wasn't asking for the other: a steady piece stands in for a steady piece while the gym has one.
    private static func standIn(_ found: Exercise, for slot: SlotPlan, context: PlanningContext) -> Exercise {
        guard found.id != slot.exerciseID, found.conditioning?.style == .intervals else { return found }
        let planned = context.catalog.resolve(slot.exerciseID)
        guard planned.conditioning?.style == .steady else { return found }
        let options = Substitutions.candidates(
            for: planned, in: context.catalog.all, availability: context.todaysGym.availability, injuries: context.life.injuries,
            avoid: context.settings.avoid, limit: .max)
        return options.first { $0.conditioning?.style == .steady } ?? found
    }

    /// The minutes today's cardio leaves of its slices, for a target still climbing to them or an easy piece.
    static func cardioToCome(_ items: [PlannedItem]) -> Int {
        items.compactMap(\.conditioning).reduce(0) { $0 + max(0, ($1.target?.slice ?? $1.minutes) - $1.minutes) }
    }
}

extension PhoneContext {
    /// As much of each piece's history as goes to the Watch. The rules look past the last few for the way down a level: what
    /// was finished at the one below.
    public static func recentCardio(_ logs: [String: [ConditioningLog]]) -> [String: [ConditioningLog]] {
        logs.mapValues { Array($0.suffix(24)) }
    }
}
