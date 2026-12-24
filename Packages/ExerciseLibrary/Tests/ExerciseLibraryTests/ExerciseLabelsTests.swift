import SystemCore
import Testing

@testable import ExerciseLibrary

/// What the Library says about an exercise in a word or two.
@Suite("Exercise labels")
struct ExerciseLabelsTests {
    private func exercise(_ id: String) throws -> Exercise { try #require(ExerciseLibrary.byID[id]) }

    @Test func everyKindHasItsLabel() {
        #expect(ExerciseKind.allCases.map(\.label) == ["Strength", "Conditioning", "Mobility drills", "Warm-ups", "Stretches", "Recovery"])
    }

    @Test func aLiftSaysEquipmentFirst() throws {
        #expect(try exercise("barbell-back-squat").kindLine == "Barbell · Squat")
        #expect(try exercise("wall-slides").kindLine == "Mobility drills · Bodyweight", "anything else says what it is first")
    }

    @Test func aLiftIsItsPatternAndTheRestTheirKind() throws {
        #expect(try exercise("leg-press").what == "Leg press")
        #expect(try exercise("wall-slides").what == "Mobility drills")
    }

    @Test func theCueGivesWayToTheSteps() throws {
        var squat = try exercise("barbell-back-squat")
        #expect(squat.cueWithoutSteps == squat.cue && !squat.cue.isEmpty)
        let slides = try exercise("wall-slides")
        #expect(slides.cueWithoutSteps == nil && !slides.cue.isEmpty)
        squat.cue = ""
        #expect(squat.cueWithoutSteps == nil)
    }

    @Test func aLiftsFactsAreHowItTrains() throws {
        let squat = LibraryFacts(try exercise("barbell-back-squat"))
        let lift = try #require(squat.lift)
        #expect(lift.failure == .failWithSetup)
        #expect([lift.wholeBody, lift.local, lift.stimulus] == [.veryHigh, .high, .veryHigh])
        #expect(lift.repsForSize == RepRange(5, 8) && lift.repsForStrength == RepRange(3, 6))
        #expect(squat.aliases == ["Back Squat", "Squat"] && squat.helps.isEmpty && !squat.oneSide)
        #expect(LibraryFacts(try exercise("db-split-squat")).oneSide)
        // Held for time, and a lift all the same: its reps and rest, not a set's length.
        let plank = try exercise("plank")
        #expect(plank.seconds != nil && LibraryFacts(plank).eachSetSeconds == nil && LibraryFacts(plank).lift != nil)
    }

    @Test func heavyRestIsListedWhenItsAnother() throws {
        let squat = try #require(LibraryFacts(try exercise("barbell-back-squat")).lift)
        #expect(squat.restSeconds == 120 && squat.heavyRestSeconds == nil)
        let plank = try #require(LibraryFacts(try exercise("plank")).lift)
        #expect(plank.restSeconds == 60 && plank.heavyRestSeconds == 75)
    }

    @Test func aDrillsFactsAreWhatItHelps() throws {
        let slides = LibraryFacts(try exercise("wall-slides"))
        #expect(slides.lift == nil && slides.eachSetSeconds == nil, "counted, not held")
        #expect(slides.helps.map(\.label) == ["Shoulders", "Upper back"])
        #expect(LibraryFacts(try exercise("couch-stretch")).eachSetSeconds == 45)
    }

    @Test func costLevelsTurnAtTheirEdges() {
        #expect(
            [0, 0.24, 0.25, 0.49, 0.5, 0.74, 0.75, 1].map { CostLevel($0) } == [.low, .low, .moderate, .moderate, .high, .high, .veryHigh, .veryHigh])
        #expect([CostLevel.low, .moderate, .high, .veryHigh].map(\.label) == ["Low", "Moderate", "High", "Very high"])
    }

    @Test func theStillIsTheLastStep() {
        #expect(ExerciseGuide.still(of: "wall-slides") == "wall-slides-2")
        #expect(ExerciseGuide.still(of: "barbell-bench-press") == nil)
    }

    @Test func musclesComeHeaviestFirst() throws {
        var bench = try exercise("barbell-bench-press")
        bench.muscles = [MuscleShare(.triceps, 0.5), MuscleShare(.frontDelts, 0.25), MuscleShare(.chest, 1)]
        #expect(bench.worked.map(\.label) == [Muscle.chest, .triceps, .frontDelts].map(\.label))
        #expect(bench.worked.map(\.primary) == [true, false, false])
        #expect(try exercise("wall-slides").worked.isEmpty)
    }

    @Test func jointsComeMostStressedFirst() throws {
        let squat = try exercise("barbell-back-squat")
        let ordered = squat.jointsByStress
        #expect(ordered.count > 1 && Set(ordered) == Set(squat.joints) && ordered.count == squat.joints.count)
        #expect(zip(ordered, ordered.dropFirst()).allSatisfy { $0.stress >= $1.stress })
        var bench = try exercise("barbell-bench-press")
        bench.joints = [JointLoad(.elbow, .low), JointLoad(.wrist, .moderate), JointLoad(.shoulder, .high)]
        #expect(bench.jointsByStress.map(\.joint) == [.shoulder, .wrist, .elbow])
    }
}
