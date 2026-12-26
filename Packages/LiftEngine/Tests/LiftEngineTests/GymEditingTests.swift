import ExerciseLibrary
import SystemCore
import Testing

@testable import LiftEngine

/// The gym page's taps, and what its steppers and a typed step allow.
@Suite("Gym editing")
struct GymEditingTests {
    private let gym = Gym.preset(.fullGym, unit: .kg)

    @Test func aRecoveryRoomIsAnAnswerEvenTakenOut() {
        #expect(gym.asksAboutRecovery)
        for room in Apparatus.allCases.filter(\.isRecovery) {
            let added = gym.toggling(room)
            #expect(added.apparatus == gym.apparatus.union([room]) && added.recoveryAnswered, "\(room)")
            let taken = added.toggling(room)
            #expect(taken.apparatus == gym.apparatus && taken.recoveryAnswered, "\(room)")
            #expect(!taken.asksAboutRecovery, "\(room): Today doesn't ask again")
        }
        // Taken out of a gym that was never asked, too.
        var older = gym
        older.apparatus.insert(.sauna)
        #expect(!older.recoveryAnswered && older.toggling(.sauna).recoveryAnswered)
    }

    @Test func aFixtureIsNoAnswer() {
        for fixture in Apparatus.allCases where !fixture.isRecovery {
            #expect(!gym.toggling(fixture).recoveryAnswered && gym.toggling(fixture).asksAboutRecovery, "\(fixture)")
            #expect(gym.answeringRecovery([]).toggling(fixture).recoveryAnswered, "\(fixture): nor does it take one back")
        }
    }

    @Test func aTapTwiceIsWhereItStarted() {
        for equipment in Equipment.allCases {
            let once = gym.toggling(equipment)
            #expect(once.equipment == gym.equipment.symmetricDifference([equipment]), "\(equipment)")
            #expect(once.apparatus == gym.apparatus && !once.recoveryAnswered, "\(equipment)")
            #expect(once.toggling(equipment) == gym, "\(equipment)")
        }
        for apparatus in Apparatus.allCases {
            let once = gym.toggling(apparatus)
            #expect(once.apparatus == gym.apparatus.symmetricDifference([apparatus]), "\(apparatus)")
            var twice = once.toggling(apparatus)
            // But for the answer, which a room's tap gives and nothing takes back.
            #expect(twice.recoveryAnswered == apparatus.isRecovery, "\(apparatus)")
            twice.recoveryAnswered = false
            #expect(twice == gym, "\(apparatus)")
        }
    }

    @Test func theDumbbellRangeStartsAtItsStep() {
        var gym = gym
        for step in stride(from: Gym.dumbbellStepRange.lowerBound, through: Gym.dumbbellStepRange.upperBound, by: Gym.stepOfSteps) {
            gym.dumbbellStep = step
            #expect(gym.dumbbellMaxRange == step...200, "\(step)")
        }
        #expect(Gym.dumbbellStepRange == 0.5...10 && Gym.machineStepRange == 1...20 && Gym.stepOfSteps == 0.5)
    }

    /// No control sets a step like these, but a damaged or hand-edited backup can hold one, and a range that ends before it
    /// starts would take the app down each time the page opened.
    @Test func aStoredStepNoControlSetsStillHasARange() {
        var gym = gym
        for step in [200.5, 1e300, .infinity, .nan] {
            gym.dumbbellStep = step
            #expect(gym.dumbbellMaxRange == 200...200, "\(step)")
        }
        for step in [200.0, 0, -5] {
            gym.dumbbellStep = step
            #expect(gym.dumbbellMaxRange == step...200, "\(step)")
        }
    }

    @Test func ownStepsAreByName() {
        var gym = gym
        #expect(gym.ownSteps(in: ExerciseCatalog()).isEmpty)
        // Machines the catalog doesn't know are named from their ids.
        gym.exerciseSteps = ["leg-press-10": 20, "leg-press-2": 10, "cable-row-machine": 2.5]
        let steps = gym.ownSteps(in: ExerciseCatalog())
        #expect(steps.map(\.name) == ["Cable Row Machine", "Leg Press 2", "Leg Press 10"], "a number in a name counts as one")
        #expect(steps.map(\.id) == ["cable-row-machine", "leg-press-2", "leg-press-10"])
        #expect(steps.map(\.step) == [2.5, 10, 20])
        // One under a hundredth used to be kept as 0. The exercise goes by the gym's then, so it has none of its own.
        gym.exerciseSteps["leg-press-10"] = 0
        #expect(gym.ownSteps(in: ExerciseCatalog()).map(\.id) == ["cable-row-machine", "leg-press-2"])
    }

    @Test func aStepIsOverNothingAndAtMostAHundred() {
        for step in [0.25, 2.5, 100] { #expect(GymIncrements.plausibleStep(step) == step) }
        #expect(GymIncrements.plausibleStep(2.268) == 2.27)
        #expect(GymIncrements.plausibleStep(0.005) == 0.01 && GymIncrements.plausibleStep(100.004) == 100)
        // A thousandth would be kept as nothing.
        for slip in [0, 0.004, -1, 100.5, .nan, .infinity, -.infinity] { #expect(GymIncrements.plausibleStep(slip) == nil, "\(slip)") }
    }
}
