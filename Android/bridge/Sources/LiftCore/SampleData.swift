import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

/// The lifter and gym behind the sample session: the values LiftEngineTests builds its sessions from
/// (`Fixture.profile(experience: .novice)`, `Fixture.input(_, kind: .assessment)` and SessionTests'
/// `context`), with the day given rather than fixed. Sample data, like the apps' DEBUG seeding: the
/// rules that turn it into sets are LiftEngine's.
enum SampleData {
    static let bodyweightKg = 80.0

    static let profile = SharedProfile(
        goals: [.biggerAndStronger], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60), equipment: .fullGym,
        experience: .novice, recurring: [], sex: .male, birthYear: 1992, heightCm: 180, units: UnitPreference(weight: .kg, length: .cm),
        createdBy: .liftTrack)

    static func gym() -> Gym { Gym.preset(profile.equipment, unit: .kg) }

    /// An assessment block, the first a new lifter gets, starting on `start`.
    static func input(catalog: ExerciseCatalog, start: Day) -> GeneratorInput {
        GeneratorInput(
            profile: profile, settings: LiftSettings(), gym: gym(), catalog: catalog, kind: .assessment, start: start,
            loadingWeeks: profile.experience.assessmentWeeks, phase: .assumedMaintenance, injuries: [],
            trust: TrustState(experience: profile.experience))
    }

    /// The first session of the week, with no history behind it.
    static func context(catalog: ExerciseCatalog) -> PlanningContext {
        PlanningContext(
            catalog: catalog, gym: gym(), profile: profile, settings: LiftSettings(), trust: TrustState(experience: profile.experience),
            phase: .assumedMaintenance, life: LifeModeEffects(), history: [:], bodyweightKg: bodyweightKg, enduranceScore: 50,
            sessionIndexInWeek: 0)
    }

    /// A first time on a cardio machine, done where its controls start and just right; nil for one with no numbers to give.
    static func firstTime(on exercise: Exercise, minutes: Int) -> ConditioningLog? {
        guard let cardio = exercise.conditioning, let spec = cardio.progression else { return nil }
        return ConditioningLog(
            exerciseID: exercise.id, minutes: minutes, zone: cardio.zones.lowerBound,
            numbers: CardioNumbers(intensity: spec.intensity.start, amount: spec.amount.start), rating: .orange, seconds: minutes * 60, counts: true)
    }

    static func environment(_ context: PlanningContext) -> SessionEnvironment {
        SessionEnvironment(
            catalog: context.catalog, gym: context.gym, trust: context.trust, phase: context.phase.effects, bodyweightKg: bodyweightKg,
            history: [:], enduranceScore: 50, heartRateGuidedRest: true)
    }
}
