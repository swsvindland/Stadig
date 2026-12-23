import Testing

@testable import ExerciseLibrary

@Suite("Exercise guides")
struct ExerciseGuideTests {
    @Test func everyGuideIsForALibraryExercise() {
        #expect(Set(ExerciseGuide.all.map(\.exerciseID)).count == ExerciseGuide.all.count)
        for guide in ExerciseGuide.all { #expect(ExerciseLibrary.byID[guide.exerciseID] != nil, "\(guide.exerciseID)") }
    }

    @Test func thePilotIsCovered() {
        #expect(
            ExerciseGuide.all.map(\.exerciseID).sorted() == [
                "cat-cow", "couch-stretch", "hip-90-90-switches", "wall-slides", "worlds-greatest-stretch",
            ])
    }

    @Test func guidesAreInLibraryOrder() {
        let order = ExerciseLibrary.bundled.map(\.id)
        let positions = ExerciseGuide.all.compactMap { order.firstIndex(of: $0.exerciseID) }
        #expect(positions == positions.sorted())
    }

    @Test func everyGuideHasStepsWorthReading() {
        for guide in ExerciseGuide.all {
            #expect(guide.steps.count >= 2, "\(guide.exerciseID)")
            #expect(Set(guide.steps.map(\.text)).count == guide.steps.count, "\(guide.exerciseID) repeats a sentence")
            for step in guide.steps { #expect(step.text.count > 20 && step.text.hasSuffix("."), "\(step.drawing)") }
        }
    }

    @Test func drawingsAreNamedForTheirStep() {
        for guide in ExerciseGuide.all {
            #expect(guide.steps.map(\.drawing) == (1...guide.steps.count).map { "\(guide.exerciseID)-\($0)" })
        }
    }

    @Test func noGuideForOthers() {
        #expect(ExerciseGuide.of("barbell-bench-press") == nil)
        #expect(ExerciseGuide.of("my-own-exercise") == nil)
        #expect(ExerciseGuide.of("wall-slides")?.steps.count == 2)
    }
}
