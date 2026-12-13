import ExerciseLibrary
import Foundation
import SystemCore

@testable import LiftEngine

/// A session for the dock's tests: a leg curl with a drop set, a lat pulldown with rest-pause, a
/// bench press with a warm-up, a finding-weight set and a rep-out.
enum DockSupport {
    static let start = Fixture.start.date().addingTimeInterval(18 * 3600)
    static let gym = Gym.preset(.fullGym, unit: .kg)
    static let rest = RestPlan(target: 90, minimum: 0, heartRateGuided: false)

    static let environment = SessionEnvironment(
        catalog: Fixture.catalog, gym: gym, trust: TrustState(experience: .experienced),
        phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: [:], enduranceScore: 50, heartRateGuidedRest: false)

    static func increments(_ id: String) -> GymIncrements { gym.increments(for: Fixture.catalog.resolve(id)) }

    static func set(_ kind: SetKind, _ kg: Double?, _ reps: Int, style: SetStyle? = nil, parts: [SetPart]? = nil) -> SetPrescription {
        SetPrescription(kind: kind, loadKg: kg, targetReps: reps, targetRIR: kind == .warmup ? 5 : 0.5, style: style, parts: parts)
    }

    static func item(_ id: String, _ sets: [SetPrescription], block: SessionBlockKind = .accessory, group: Int? = nil) -> PlannedItem {
        PlannedItem(
            slotID: UUID(), block: block, exerciseID: id, role: .accessory, sets: sets, repRange: RepRange(10, 15), rest: rest,
            supersetGroup: group)
    }

    static func curl() -> PlannedItem {
        let drops = [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)]
        return item("seated-leg-curl", [set(.warmup, 25, 10), set(.working, 45, 12), set(.working, 45, 12, style: .dropSet, parts: drops)])
    }

    static func pulldown() -> PlannedItem {
        let bursts = Array(repeating: SetPart(loadKg: 60, reps: 4), count: 3)
        return item("lat-pulldown", [set(.working, 60, 12), set(.working, 60, 12, style: .restPause, parts: bursts)])
    }

    static func session(_ items: [PlannedItem]) -> LiveSession {
        LiveSession(
            plan: SessionPlan(
                day: Fixture.start, title: "Pull B", mesocycleID: nil, dayID: nil, week: 3, deload: false, checkIn: false,
                assessment: false, minimumEffectiveDose: false, items: items, notes: [], quests: []),
            device: "Test", now: start)
    }

    static func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
}
