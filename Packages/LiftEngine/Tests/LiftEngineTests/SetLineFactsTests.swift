import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a set's line holds, before any words. iOS's `FormatTests` check the same sets as English;
/// these check the facts under them.
@Suite("Set lines")
struct SetLineFactsTests {
    let catalog = Fixture.catalog

    func exercise(_ id: String) -> Exercise { catalog.resolve(id) }

    @Test func aRestPauseSetHasItsBursts() {
        let logged = LoggedSet(
            exerciseID: "lat-pulldown", loadKg: 180, reps: 12, rating: .orange, style: .restPause,
            parts: [SetPart(loadKg: 180, reps: 4), SetPart(loadKg: 180, reps: 4), SetPart(loadKg: 180, reps: 3)])
        let line = SetLineFacts.logged(logged, exercise: exercise("lat-pulldown"), unit: .kg)
        #expect(line.amount == .load(.external(180), reps: 12))
        #expect(
            line.parts == [
                SetLineFacts.Part(reps: 4, amount: nil, guess: false), SetLineFacts.Part(reps: 4, amount: nil, guess: false),
                SetLineFacts.Part(reps: 3, amount: nil, guess: false),
            ])
    }

    @Test func aDropSetsDropsAreBareAmounts() {
        let drops = [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)]
        let planned = SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 1, style: .dropSet, parts: drops)
        let curl = exercise("seated-leg-curl")
        let line = SetLineFacts.prescribed(planned, exercise: curl, unit: .kg)
        #expect(line.amount == .load(.external(45), reps: 12))
        #expect(line.parts == [SetLineFacts.Part(reps: 8, amount: 35, guess: false), SetLineFacts.Part(reps: 7, amount: 25, guess: false)])
        // The logger's guesses, until they're changed: the first drop here.
        #expect(
            SetLineFacts.parts(drops, style: .dropSet, unit: .kg, guessed: [0])
                == [SetLineFacts.Part(reps: 8, amount: 35, guess: true), SetLineFacts.Part(reps: 7, amount: 25, guess: false)])
        // A burst is never a guess, and a drop is read in the gym's unit.
        #expect(SetLineFacts.parts(drops, style: .restPause, unit: .kg, guessed: [0, 1]).allSatisfy { !$0.guess && $0.amount == nil })
        let pounds = SetLineFacts.parts([SetPart(loadKg: WeightUnit.lb.toKilograms(80), reps: 8)], style: .dropSet, unit: .lb, guessed: [])
        #expect(abs((pounds.first?.amount ?? 0) - 80) < 1e-9)
        // The first set's load is in the unit too, and dumbbells read per hand.
        let curlLine = SetLineFacts.logged(
            LoggedSet(exerciseID: "db-curl", loadKg: 12.5, reps: 12, rating: .orange, style: .dropSet, parts: [SetPart(loadKg: 10, reps: 8)]),
            exercise: exercise("db-curl"), unit: .kg)
        #expect(curlLine.amount == .load(.perHand(12.5), reps: 12))
    }

    @Test func aMissedFirstSetWithNoPartsIsOneSet() {
        let curl = exercise("seated-leg-curl")
        let missed = LoggedSet(exerciseID: "seated-leg-curl", loadKg: 45, reps: 9, rating: .red, style: .dropSet, parts: nil)
        #expect(SetLineFacts.logged(missed, exercise: curl, unit: .kg) == SetLineFacts(amount: .load(.external(45), reps: 9), parts: []))
        var none = missed
        none.parts = []
        #expect(SetLineFacts.logged(none, exercise: curl, unit: .kg).parts.isEmpty)
        // Parts on a straight set are not shown.
        var straight = missed
        straight.style = nil
        straight.parts = [SetPart(loadKg: 35, reps: 8)]
        #expect(SetLineFacts.logged(straight, exercise: curl, unit: .kg).parts.isEmpty)
    }

    @Test func aTimedSetIsADuration() {
        var plank = exercise("lat-pulldown")
        plank.timed = true
        let prescription = SetPrescription(kind: .working, loadKg: 20, targetReps: 1, targetRIR: 2, seconds: 45)
        #expect(SetLineFacts.prescribed(prescription, exercise: plank, unit: .kg) == SetLineFacts(amount: .duration(seconds: 45), parts: []))
        // Work that isn't strength is a duration too, whatever its load.
        var rower = exercise("lat-pulldown")
        rower.kind = .conditioning
        #expect(SetLineFacts.prescribed(prescription, exercise: rower, unit: .kg).amount == .duration(seconds: 45))
        let logged = LoggedSet(exerciseID: "lat-pulldown", loadKg: 0, reps: 1, seconds: 90)
        #expect(SetLineFacts.logged(logged, exercise: plank, unit: .kg).amount == .duration(seconds: 90))
        // Seconds on a loaded strength set that isn't timed are ignored.
        #expect(SetLineFacts.prescribed(prescription, exercise: exercise("lat-pulldown"), unit: .kg).amount == .load(.external(20), reps: 1))
        // A timed exercise with no seconds reads as its reps and load.
        var untimed = prescription
        untimed.seconds = nil
        #expect(SetLineFacts.prescribed(untimed, exercise: plank, unit: .kg).amount == .load(.external(20), reps: 1))
    }

    @Test func nothingToLoadIsReps() {
        var floorWork = exercise("lat-pulldown")
        floorWork.loadBasis = LoadBasis.none
        let prescription = SetPrescription(kind: .working, loadKg: 40, targetReps: 15, targetRIR: 2)
        #expect(SetLineFacts.prescribed(prescription, exercise: floorWork, unit: .kg) == SetLineFacts(amount: .reps(15), parts: []))
        #expect(SetLineFacts.logged(LoggedSet(exerciseID: "x", loadKg: 40, reps: 11), exercise: floorWork, unit: .kg).amount == .reps(11))
    }

    @Test func perHandAtZeroKilograms() {
        let logged = LoggedSet(exerciseID: "db-curl", loadKg: 0, reps: 10)
        #expect(SetLineFacts.logged(logged, exercise: exercise("db-curl"), unit: .kg).amount == .load(.perHand(0), reps: 10))
    }

    @Test func aPlannedSetWithNoLoadIsToPick() {
        let prescription = SetPrescription(kind: .findingWeight, loadKg: nil, targetReps: 8, targetRIR: 2)
        #expect(SetLineFacts.prescribed(prescription, exercise: exercise("lat-pulldown"), unit: .kg).amount == .load(.pickWeight, reps: 8))
    }

    @Test func theFirstSetStandsAloneWithoutItsParts() {
        let drops = [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)]
        let planned = SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 1, style: .dropSet, parts: drops)
        let curl = exercise("seated-leg-curl")
        let first = SetLineFacts.firstSet(planned, exercise: curl, unit: .kg)
        #expect(first == SetLineFacts(amount: .load(.external(45), reps: 12), parts: []))
        #expect(!SetLineFacts.prescribed(planned, exercise: curl, unit: .kg).parts.isEmpty)
    }

    @Test func aShortSetWithNoLoadIsItsReps() {
        let bench = exercise("barbell-bench-press")
        #expect(SetLineFacts.shortAmount(loadKg: 70, exercise: bench, unit: .kg) == 70)
        #expect(SetLineFacts.shortAmount(loadKg: nil, exercise: bench, unit: .kg) == nil)
        #expect(SetLineFacts.shortAmount(loadKg: 0, exercise: bench, unit: .kg) == nil)
        #expect(SetLineFacts.shortAmount(loadKg: -5, exercise: bench, unit: .kg) == nil)
        let pounds = SetLineFacts.shortAmount(loadKg: WeightUnit.lb.toKilograms(155), exercise: bench, unit: .lb)
        #expect(abs((pounds ?? 0) - 155) < 1e-9)
        var floorWork = bench
        floorWork.loadBasis = LoadBasis.none
        #expect(SetLineFacts.shortAmount(loadKg: 70, exercise: floorWork, unit: .kg) == nil)
    }
}
