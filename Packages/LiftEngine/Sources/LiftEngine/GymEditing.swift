import ExerciseLibrary
import Foundation
import SystemCore

/// An exercise with a step of its own at a gym (`Gym.exerciseSteps`), as the gym's page lists it.
public struct OwnStep: Hashable, Sendable, Identifiable {
    /// The exercise's.
    public var id: String
    public var name: String
    /// In the gym's unit.
    public var step: Double
}

extension Gym {
    /// The gym with a kind of equipment tapped: taken out if it's there, put in if it isn't.
    public func toggling(_ equipment: Equipment) -> Gym {
        var gym = self
        if gym.equipment.contains(equipment) { gym.equipment.remove(equipment) } else { gym.equipment.insert(equipment) }
        return gym
    }

    /// The same for a fixture or a recovery room.
    public func toggling(_ apparatus: Apparatus) -> Gym {
        var gym = self
        if gym.apparatus.contains(apparatus) { gym.apparatus.remove(apparatus) } else { gym.apparatus.insert(apparatus) }
        // A room taken out here is an answer too: Today doesn't ask again.
        if apparatus.isRecovery { gym.recoveryAnswered = true }
        return gym
    }

    /// How heavy the heaviest dumbbells can be set, in the gym's unit, moving by `dumbbellStep`. A step past the top, or no
    /// number at all, comes only from a damaged backup, and leaves just the top: a range can't end before it starts.
    public var dumbbellMaxRange: ClosedRange<Double> { dumbbellStep <= 200 ? dumbbellStep...200 : 200...200 }
    /// The steps dumbbells can be set to go up by, in the gym's unit.
    public static let dumbbellStepRange: ClosedRange<Double> = 0.5...10
    /// The steps a stack can be set to go up by, in the gym's unit.
    public static let machineStepRange: ClosedRange<Double> = 1...20
    /// How far a tap moves either of those steps.
    public static let stepOfSteps: Double = 0.5

    /// The exercises with steps of their own here, by name: a handful at most. A step of 0 is none, as `step(for:)` has it.
    public func ownSteps(in catalog: ExerciseCatalog) -> [OwnStep] {
        exerciseSteps.filter { $0.value > 0 }.map { OwnStep(id: $0.key, name: catalog.resolve($0.key).name, step: $0.value) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

extension GymIncrements {
    /// What an exercise's own step is kept to, and so what it's judged by: a thousandth would be kept as no step at all.
    static func hundredths(_ step: Double) -> Double { (step * 100).rounded() / 100 }

    /// A step someone typed for an exercise, in the gym's unit and to the hundredth it's kept to: over nothing and at most 100 (more is a
    /// slip).
    public static func plausibleStep(_ value: Double) -> Double? {
        let value = hundredths(value)
        guard value > 0, value <= 100 else { return nil }
        return value
    }
}
