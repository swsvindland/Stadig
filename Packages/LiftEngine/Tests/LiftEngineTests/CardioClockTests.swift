import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A cardio piece's clock kept in the session, so it's still running after the app was closed on it, and put away with
/// everything that ends the piece.
@Suite("A cardio piece's clock")
struct CardioClockTests {
    let start = DockSupport.at(600)
    let end = DockSupport.at(600 + 900)

    /// A planned session with its clock started, and stopped too where `done`.
    func running(done: Bool = false) throws -> (live: LiveSession, cardio: Int) {
        var (live, index) = try CardioSwapTests().session()
        live.startConditioning(item: index, now: start)
        if done { live.endConditioning(item: index, now: end) }
        return (live, index)
    }

    func entry(_ live: LiveSession, _ index: Int) throws -> CardioDraft {
        let item = live.items[index]
        return try #require(CardioDraft(resuming: item, exercise: Fixture.catalog.resolve(item.exerciseID), distance: .km))
    }

    func reopened(_ live: LiveSession) throws -> LiveSession {
        try JSONDecoder().decode(LiveSession.self, from: JSONEncoder().encode(live))
    }

    @Test func aReopenedSessionIsStillRunning() throws {
        let (live, index) = try running()
        let item = live.items[index]
        #expect(item.cardioStarted == start && item.cardioEnded == nil && live.updatedAt == start)
        let kept = try reopened(live)
        #expect(kept == live)
        var draft = try entry(kept, index)
        #expect(draft.stage == .running && draft.started == start && draft.setID == item.sets[0].id)
        draft.finish(now: end)
        #expect(draft.number(.minutes) == "15")
    }

    /// Closed at "How did it go?": the clock mustn't have gone on.
    @Test func oneReopenedAfterDoneHasTheSameTime() throws {
        let (live, index) = try running(done: true)
        #expect(live.items[index].cardioEnded == end && live.updatedAt == end)
        var draft = try entry(reopened(live), index)
        #expect(draft.stage == .confirming && draft.finished == end && draft.number(.minutes) == "15")
        let logged = draft.rate(.orange, now: end.addingTimeInterval(7200))
        #expect(logged?.from == start && logged?.to == end && logged?.result.seconds == 900)
    }

    @Test func doneWithoutStartIsKeptToo() throws {
        var (live, index) = try CardioSwapTests().session()
        #expect(try entry(live, index).stage == .ready)
        live.endConditioning(item: index, now: end)
        let draft = try entry(reopened(live), index)
        #expect(draft.stage == .confirming && draft.started == nil && draft.value(.minutes) == 15)
    }

    @Test func theClockIsStartedAndStoppedOnce() throws {
        var (live, index) = try running(done: true)
        let before = live
        live.startConditioning(item: index, now: DockSupport.at(5000))
        live.endConditioning(item: index, now: DockSupport.at(5000))
        // Nor is there one on a lift, or on nothing.
        for other in [live.items.firstIndex { $0.plan.isStrength }, 99] {
            live.startConditioning(item: try #require(other), now: start)
            live.endConditioning(item: try #require(other), now: start)
        }
        #expect(live == before)
    }

    @Test func whateverEndsThePiecePutsTheClockAway() throws {
        for done in [false, true] {
            let (live, index) = try running(done: done)
            var (logged, skipped, skippedSet, swapped) = (live, live, live, live)
            logged.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:], now: end)
            skipped.skip(item: index, now: end)
            skippedSet.skipSet(item: index, set: 0, now: end)
            swapped.swap(
                item: index, to: Fixture.catalog.resolve(CardioSwapTests.bike), environment: CardioSwapTests().environment, now: end)
            for after in [logged, skipped, skippedSet, swapped] {
                #expect(after.items[index].cardioStarted == nil && after.items[index].cardioEnded == nil)
            }
            #expect(try entry(swapped, index).stage == .ready)
            // Done and over with: there's nothing to enter.
            #expect(CardioDraft(resuming: logged.items[index], exercise: Fixture.catalog.resolve(CardioSwapTests.stairs), distance: .km) == nil)
            // Put back by Undo, it's a piece to begin, not one that's been running meanwhile.
            var undone = live
            undone.log(item: index, set: 0, reps: 1, loadKg: nil, rating: nil, environment: DockSupport.environment, now: end)
            let took = undone.undoLastSet(now: end)
            #expect(took && undone.items[index].isDone == false)
            #expect(undone.items[index].cardioStarted == nil && undone.items[index].cardioEnded == nil)
        }
    }

    /// A session saved by the version before has no clock, and neither does one that hasn't begun its cardio.
    @Test func withoutAClockNothingIsWritten() throws {
        let (live, index) = try CardioSwapTests().session()
        let data = try JSONEncoder().encode(live)
        #expect(!String(decoding: data, as: UTF8.self).contains("cardioStarted") && !String(decoding: data, as: UTF8.self).contains("cardioEnded"))
        let item = try JSONDecoder().decode(LiveSession.self, from: data).items[index]
        #expect(item.cardioStarted == nil && item.cardioEnded == nil && item == live.items[index])
    }

    /// Five minutes to put the numbers right: the piece ended at Done, and the session moved on when it was logged, which
    /// is when mobility was reached.
    @Test func confirmingTakesItsOwnTime() throws {
        var (live, index) = try running(done: true)
        for earlier in live.items.indices where earlier < index { live.skip(item: earlier, now: start) }
        let logged = end.addingTimeInterval(300)
        live.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:], doneAt: end, now: logged)
        #expect(live.items[index].sets[0].logged?.date == end && live.updatedAt == logged)
        let next = try #require(live.current)
        #expect(live.items[next.item].plan.block == .cooldown)
        #expect(live.mobilityReached(since: nil) == logged)
    }

    // MARK: The row

    /// A finished piece says what was done, where its row had said what was asked.
    @Test func aFinishedRowSaysWhatWasDone() throws {
        var (live, index) = try CardioSwapTests().session()
        let exercise = Fixture.catalog.resolve(CardioSwapTests.stairs)
        func lines() -> [ItemLine] { [ItemLine.of(live.items[index], exercise: exercise, unit: .kg)] }
        let asked = try #require(live.items[index].plan.conditioning?.summary)
        #expect(live.items[index].cardioLine == asked && lines() == [.conditioning(asked)])
        #expect(ItemProgress.of(live.items[index]) == .conditioning(asked))
        live.logConditioning(
            item: index, minutes: 25, averageHeartRate: 142, zoneMinutes: [:],
            result: CardioResult(numbers: CardioNumbers(intensity: 8, amount: 50), rating: .orange), now: end)
        #expect(live.items[index].cardioLine == "Level 8 · 50 floors · 25 min")
        #expect(lines() == [.conditioning("Level 8 · 50 floors · 25 min")])
        #expect(ItemProgress.of(live.items[index]) == .conditioning("Level 8 · 50 floors · 25 min"))
        #expect(live.items.first { $0.plan.isStrength }?.cardioLine == nil)
    }
}
