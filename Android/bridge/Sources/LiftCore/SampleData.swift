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

    /// ExerciseLibrary's entries, decoded once from the copy of library.json built into LiftCore: on Android,
    /// `ExerciseLibrary.bundled` can't find its file (the EmbedExerciseLibrary plugin says why).
    static let library: [Exercise] = {
        do {
            return try JSONDecoder().decode([Exercise].self, from: Data(exerciseLibraryJSON.utf8))
        } catch {
            preconditionFailure("The library.json built into LiftCore doesn't decode: \(error)")
        }
    }()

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

    static func environment(_ context: PlanningContext) -> SessionEnvironment {
        SessionEnvironment(
            catalog: context.catalog, gym: context.gym, trust: context.trust, phase: context.phase.effects, bodyweightKg: bodyweightKg,
            history: [:], enduranceScore: 50, heartRateGuidedRest: true)
    }
}
