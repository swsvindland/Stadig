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

    /// The file keeps milliseconds, so half a second can come back a hair short of it. What the session says is so: the entry
    /// doesn't judge the tap again.
    @Test func aSavedDoneIsNeverJudgedAgain() throws {
        var (live, index) = try running()
        live.items[index].cardioEnded = start.addingTimeInterval(0.4999)
        #expect(try entry(live, index).stage == .confirming)
        let exercise = Fixture.catalog.resolve(CardioSwapTests.stairs)
        #expect(CardioEntry(for: live.items[index], clock: nil, held: nil, exercise: exercise, distance: .km)?.draft.stage == .confirming)
    }

    // MARK: Keep going

    @Test func keepGoingClearsTheFinishAndLeavesTheStart() throws {
        var (live, index) = try running(done: true)
        var draft = try entry(live, index)
        live.keepConditioningGoing(item: index, now: end.addingTimeInterval(0.49))
        #expect(live.items[index].cardioEnded == end)
        let back = end.addingTimeInterval(0.5)
        live.keepConditioningGoing(item: index, now: back)
        #expect(live.items[index].cardioStarted == start && live.items[index].cardioEnded == nil && live.updatedAt == back)
        draft.follow(live.items[index])
        #expect(draft.stage == .running && draft.started == start)
        #expect(try entry(reopened(live), index).stage == .running)

        // Nothing to go back to without a Start, before a Done, or on a piece that's logged.
        var (straight, other) = try CardioSwapTests().session()
        straight.endConditioning(item: other, now: end)
        var logged = live
        logged.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:], now: end)
        for (session, item) in [(straight, other), (live, index), (logged, index), (live, 99)] {
            var after = session
            after.keepConditioningGoing(item: item, now: end.addingTimeInterval(60))
            #expect(after == session)
        }
    }

    // MARK: Something else done meanwhile

    func set(_ live: LiveSession, _ item: Int) -> SessionChange.Kind {
        .log(item: live.items[item].id, set: 0, reps: 5, loadKg: 60, rating: .orange, seconds: nil, heartRatePeak: nil, parts: nil)
    }

    /// "Do this now" on a lift with the clock running, and a set of it: they left the machine, and the clock would count the
    /// lifting as cardio.
    @Test func aSetOfAnotherExerciseStopsARunningClock() throws {
        let (live, index) = try running()
        let lift = try #require(live.items.firstIndex { $0.plan.isStrength })
        func cardio(_ session: LiveSession) throws -> LiveItem { try #require(session.items.first { $0.id == live.items[index].id }) }

        // Going to it, or putting the session in another order, costs nothing.
        var moved = live
        moved.doNext(item: lift, now: end)
        #expect(try cardio(moved).cardioStarted == start)

        let at = try #require(moved.items.firstIndex { $0.id == live.items[lift].id })
        var logged = moved
        logged.log(item: at, set: 0, reps: 5, loadKg: 60, rating: .orange, environment: DockSupport.environment, now: end)
        #expect(try cardio(logged).cardioStarted == nil)
        // The entry on the screen goes with it.
        var draft = try #require(CardioDraft(resuming: cardio(moved), exercise: Fixture.catalog.resolve(CardioSwapTests.stairs), distance: .km))
        try draft.follow(cardio(logged))
        #expect(draft.stage == .ready && draft.started == nil)

        // A set taken back was never done: the clock is where it was, after the app was closed too.
        var reopened = try reopened(logged)
        let undone = reopened.undoLastSet(now: end.addingTimeInterval(5))
        #expect(undone)
        #expect(try cardio(reopened).cardioStarted == start)

        // The Watch's set is as good as the phone's.
        var fromWatch = moved
        let took = fromWatch.take(
            SessionChange(set(live, lift), session: live.id, sequence: 1, date: end), environment: DockSupport.environment)
        #expect(took)
        #expect(try cardio(fromWatch).cardioStarted == nil)
    }

    /// Whatever it was that got logged: a mobility test, the sauna or another machine.
    @Test func anythingElseLoggedStopsItToo() throws {
        var live = MobilityLoggingTests.session(.hip9090)
        let piece = ConditioningPlan(minutes: 15, zones: 2...2, style: .steady)
        live.items[0].plan.conditioning = piece
        live.startConditioning(item: 0, now: start)
        #expect(live.items[0].cardioStarted == start)

        var mobility = live
        mobility.logMobility(item: 1, value: 2, painful: false, now: end)
        #expect(mobility.items[0].cardioStarted == nil)
        let undone = mobility.undoLastSet(now: end.addingTimeInterval(5))
        #expect(undone && mobility.items[0].cardioStarted == start)

        var sauna = live
        sauna.logHeat(item: 2, minutes: 10, temperatureC: 80, rating: nil, now: end)
        #expect(sauna.items[0].cardioStarted == nil)

        // Another machine, done before this one was started and only confirmed after, says nothing of this one.
        live.items[2].plan.conditioning = piece
        for (doneAt, left) in [(end, true), (start.addingTimeInterval(-60), false)] {
            var other = live
            other.logConditioning(item: 2, minutes: 15, averageHeartRate: nil, zoneMinutes: [:], doneAt: doneAt, now: end)
            #expect((other.items[0].cardioStarted == nil) == left)
        }
    }

    /// The last set of a lift can get here from the Watch after Start was tapped on the phone.
    @Test func aSetDoneBeforeTheStartLeavesTheClock() throws {
        var (live, index) = try running()
        let lift = try #require(live.items.firstIndex { $0.plan.isStrength })
        live.take(
            SessionChange(set(live, lift), session: live.id, sequence: 1, date: start.addingTimeInterval(-20)), environment: DockSupport.environment)
        #expect(live.items[lift].sets[0].logged != nil && live.items[index].cardioStarted == start)
    }

    /// Done and waiting for its numbers, it has its time whatever comes after.
    @Test func aFinishedClockStaysThroughTheLifting() throws {
        var (live, index) = try running(done: true)
        let lift = try #require(live.items.firstIndex { $0.plan.isStrength })
        live.log(item: lift, set: 0, reps: 5, loadKg: 60, rating: .orange, environment: DockSupport.environment, now: end.addingTimeInterval(300))
        #expect(live.items[index].cardioStarted == start && live.items[index].cardioEnded == end)
        // But there's no going on with it: the lifting would count as cardio. The session refuses, as its button isn't there.
        let before = live
        #expect(try !live.offersKeepGoing(entry(live, index), item: index))
        live.keepConditioningGoing(item: index, now: end.addingTimeInterval(400))
        #expect(live == before)
    }

    // MARK: The entry on the screen

    @Test func theEntryFollowsTheSession() throws {
        var (live, index) = try CardioSwapTests().session()
        var draft = try entry(live, index)
        let ready = draft
        live.startConditioning(item: index, now: start)
        draft.follow(live.items[index])
        #expect(draft.stage == .running && draft.started == start)
        live.endConditioning(item: index, now: end)
        draft.follow(live.items[index])
        #expect(draft.stage == .confirming && draft.number(.minutes) == "15")

        // What's been put right since is kept while the clock is the same.
        let typed = draft.type("9", .intensity)
        let confirming = draft
        draft.follow(live.items[index])
        #expect(typed && draft == confirming)
        // With the clock put away it's to begin, and from what the piece asks.
        live.items[index].putCardioClockAway()
        draft.follow(live.items[index])
        #expect(draft == ready)
        // Another item's clock isn't this one's.
        live.startConditioning(item: index, now: start)
        var elsewhere = live.items[index]
        elsewhere.sets = [LiveSet(prescription: elsewhere.sets[0].prescription)]
        draft.follow(elsewhere)
        #expect(draft == ready)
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
        let asked = try #require(live.items[index].plan.conditioning?.summary)
        #expect(live.items[index].cardioLine(.km) == asked)
        #expect(ItemProgress.of(live.items[index], distance: .km) == .conditioning(asked))
        live.logConditioning(
            item: index, minutes: 25, averageHeartRate: 142, zoneMinutes: [:],
            result: CardioResult(numbers: CardioNumbers(intensity: 8, amount: 50), rating: .orange), now: end)
        #expect(live.items[index].cardioLine(.km) == "Level 8 · 50 floors · 25 min")
        #expect(ItemProgress.of(live.items[index], distance: .km) == .conditioning("Level 8 · 50 floors · 25 min"))
        #expect(live.items.first { $0.plan.isStrength }?.cardioLine(.km) == nil)
    }

    /// In the person's own distance, as on the piece's own page: a plan from before there were targets doesn't say which.
    @Test func aFinishedRowIsInThePersonsDistance() throws {
        var (live, index) = try CardioSwapTests().session()
        live.swap(item: index, to: Fixture.catalog.resolve(CardioSwapTests.bike), environment: CardioSwapTests().environment, now: start)
        live.logConditioning(
            item: index, minutes: 25, averageHeartRate: nil, zoneMinutes: [:],
            result: CardioResult(numbers: CardioNumbers(intensity: 8, amount: 16093.44), rating: .orange), now: end)
        for target in [live.items[index].plan.conditioning?.target, nil] {
            live.items[index].plan.conditioning?.target = target
            let miles = try #require(live.items[index].cardioLine(.mile))
            let km = try #require(live.items[index].cardioLine(.km))
            #expect(miles.contains(" mi") && km.contains(" km") && miles != km, "\(miles), \(km)")
            #expect(ItemProgress.of(live.items[index], distance: .mile) == .conditioning(miles))
        }
    }
}
