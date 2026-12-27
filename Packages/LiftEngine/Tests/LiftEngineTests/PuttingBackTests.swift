import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The desk's Undo for a swap.
@Suite("Putting back what a swap took out")
struct PuttingBackTests {
    let catalog = Fixture.catalog

    /// A block with a bench press there for a reason of its own, and the same with it swapped.
    func swapped(reason: String? = "Behind your squat.") throws -> (before: Mesocycle, after: Mesocycle, day: UUID, slot: SlotPlan) {
        var bench = SlotPlan(exerciseID: "barbell-bench-press", role: .main, sets: [3, 3, 4, 4], repRange: RepRange(5, 8), restSeconds: 180)
        bench.reason = reason
        bench.fastSets = 2
        let row = SlotPlan(exerciseID: "barbell-row", role: .main, sets: [3], repRange: RepRange(6, 10), restSeconds: 150)
        let day = PlannedDay(name: "Upper A", focus: .upper, blocks: [SessionBlockPlan(kind: .main, minutes: 30, slots: [row, bench])])
        let before = Mesocycle(
            block: TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 4), split: .upperLower, days: [day], priorities: [],
            rationale: Rationale(headline: ""), minutesPerSession: 60, phase: .assumedMaintenance)
        return (before, try #require(before.swapping(slot: bench.id, day: day.id, to: "db-bench-press", catalog: catalog)), day.id, bench)
    }

    /// Swapped the other way it would say "You swapped this in for Dumbbell Bench Press."
    @Test(arguments: ["Behind your squat.", nil]) func theReasonIsBackToo(reason: String?) throws {
        let (before, after, day, slot) = try swapped(reason: reason)
        #expect(after != before)
        #expect(after.puttingBack(slot, day: day, takingOut: "db-bench-press") == before)
    }

    /// Only what the swap changed goes back: the slot's sets may have been changed since.
    @Test func whatChangedSinceStays() throws {
        var (before, after, day, slot) = try swapped()
        after.days[0].blocks[0].slots[1].sets = [5]
        before.days[0].blocks[0].slots[1].sets = [5]
        #expect(after.puttingBack(slot, day: day, takingOut: "db-bench-press") == before)
    }

    @Test func notOnceItHoldsAnother() throws {
        let (before, after, day, slot) = try swapped()
        let again = try #require(after.swapping(slot: slot.id, day: day, to: "machine-chest-press", catalog: catalog))
        #expect(again.puttingBack(slot, day: day, takingOut: "db-bench-press") == nil, "somebody chose another since")
        #expect(before.puttingBack(slot, day: day, takingOut: "db-bench-press") == nil, "twice is once")
        #expect(before.puttingBack(slot, day: day, takingOut: slot.exerciseID) == nil)
        #expect(after.puttingBack(slot, day: UUID(), takingOut: "db-bench-press") == nil)
    }
}
