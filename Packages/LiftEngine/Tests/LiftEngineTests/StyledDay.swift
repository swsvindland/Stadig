import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A four-week block and a day of it with an accessory the rule styles that has two sets or more in
/// week 4, with every lift in the block done a week before it (two Just-right sets of 40 × 10). The
/// set-style suites share it.
struct StyledDay {
    var mesocycle: Mesocycle
    var day: PlannedDay
    var context: PlanningContext

    init(
        experience: TrainingExperience = .intermediate, settings: LiftSettings = LiftSettings(), days: Int = 4, minutes: Int = 60,
        recurring: [RecurringActivity] = []
    ) throws {
        let profile = Fixture.profile(days: days, minutes: minutes, experience: experience, recurring: recurring)
        var input = Fixture.input(profile, settings: settings)
        input.loadingWeeks = 4
        mesocycle = ProgramGenerator.generate(input)
        day = try #require(
            mesocycle.days.first { day in
                day.strengthSlots.contains {
                    $0.role == .accessory && SetStyles.style(for: Fixture.catalog.resolve($0.exerciseID)) != nil && $0.sets(week: 3) >= 2
                }
            })
        let history = Dictionary(
            grouping: mesocycle.days.flatMap(\.strengthSlots).map(\.exerciseID).map { id in
                (0..<2).map { _ in
                    LoggedSet(
                        exerciseID: id, date: Fixture.start.adding(days: -7).date(), kind: .working, loadKg: 40, reps: 10, rating: .orange)
                }
            }.flatMap { $0 }, by: \.exerciseID)
        // The second session of the week, so no rep-outs land outside the assessment and the check-in.
        context = PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(profile.equipment, unit: .kg), profile: profile, settings: settings,
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: LifeModeEffects(), history: history,
            bodyweightKg: 84, enduranceScore: 50, sessionIndexInWeek: 1)
    }

    func plan(on date: Day) -> SessionPlan { SessionPlanner.plan(day, of: mesocycle, on: date, context: context) }

    /// Week 4, the hardest of the block.
    var hardWeek: SessionPlan { plan(on: mesocycle.block.start.adding(weeks: 3)) }
}
