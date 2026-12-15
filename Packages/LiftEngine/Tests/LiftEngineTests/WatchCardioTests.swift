import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Cardio on the Watch: its clock, what it taps the wrist for, the numbers confirmed there and what the phone gets of them.
@Suite("Cardio on the Watch")
struct WatchCardioTests {
    static let stairs = CardioSwapTests.stairs
    static let bike = CardioSwapTests.bike
    static let intervals = "stairmaster-intervals"

    let start = DockSupport.at(600)
    let end = DockSupport.at(600 + 900)
    let environment = CardioSwapTests().environment

    /// A planned session with "level 8 until 120 floors" in it.
    func session() throws -> (live: LiveSession, cardio: Int) { try CardioSwapTests().session() }

    func clock(_ live: LiveSession, _ index: Int, ended: Date? = nil) -> ItemTimer {
        ItemTimer(item: live.items[index].id, set: 0, started: start, ended: ended)
    }

    func entry(_ live: LiveSession, _ index: Int, _ clock: ItemTimer?, held: CardioEntry? = nil) -> CardioEntry? {
        let item = live.items[index]
        return CardioEntry(for: item, clock: clock, held: held, exercise: Fixture.catalog.resolve(item.exerciseID), distance: .km)
    }

    // MARK: The clock

    /// Stored by the version before, whose timers only ran.
    @Test func aStoredClockFromBeforeIsRunning() throws {
        let id = UUID()
        let old = #"{"item":"\#(id)","set":0,"started":\#(start.timeIntervalSinceReferenceDate)}"#
        let timer = try JSONDecoder().decode(ItemTimer.self, from: Data(old.utf8))
        #expect(timer == ItemTimer(item: id, set: 0, started: start) && timer.ended == nil)
        let done = ItemTimer(item: id, set: 0, started: start, ended: end)
        #expect(try JSONDecoder().decode(ItemTimer.self, from: JSONEncoder().encode(done)) == done)
    }

    /// The phone sends its session again after every change, and this clock isn't in it.
    @Test func thePhonesChangesStopOnlyTheirOwnClock() throws {
        let (live, index) = try session()
        let timer = clock(live, index)
        let lift = try #require(live.items.firstIndex { $0.plan.isStrength })
        var same = live
        same.skipSet(item: lift, set: 0)
        same.doNext(item: try #require(same.items.lastIndex { !$0.isDone }))
        #expect(timer.goesOn(from: live, to: same))

        var (logged, skipped, skippedSet, swapped, gone) = (live, live, live, live, live)
        logged.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:])
        skipped.skip(item: index)
        skippedSet.skipSet(item: index, set: 0)
        swapped.swap(item: index, to: Fixture.catalog.resolve(Self.bike), environment: environment)
        gone.items.remove(at: index)
        for after in [logged, skipped, skippedSet, swapped, gone] { #expect(!timer.goesOn(from: live, to: after)) }
        #expect(!timer.goesOn(from: gone, to: live))

        // To another machine and back before the Watch heard of either: they never left it.
        var back = swapped
        back.swap(item: index, to: Fixture.catalog.resolve(Self.stairs), environment: environment)
        #expect(back.items[index].sets[0].id != live.items[index].sets[0].id && timer.goesOn(from: live, to: back))
        // A drill's clock is its set's: the next set has its own.
        let drill = try #require(live.items.firstIndex { $0.plan.role == .mobility && $0.mobilityTest == nil })
        var drilled = live
        drilled.skipSet(item: drill, set: 0)
        #expect(!ItemTimer(item: live.items[drill].id, set: 0, started: start).goesOn(from: live, to: drilled))
    }

    /// Another exercise's set says they left the machine, as it does for the phone's clock: one still running would count the
    /// lifting. One that's done has its time, and one started after the set was done hasn't been left.
    @Test func aSetOfAnotherExerciseStopsARunningClock() throws {
        let (live, index) = try session()
        let lift = try #require(live.items.firstIndex { $0.plan.isStrength })
        func lifting(_ before: LiveSession, at date: Date, set: Int = 0) -> LiveSession {
            var after = before
            after.log(item: lift, set: set, reps: 5, loadKg: 60, rating: .orange, environment: DockSupport.environment, now: date)
            return after
        }
        let (running, done) = (clock(live, index), clock(live, index, ended: end))
        let left = lifting(live, at: end.addingTimeInterval(60))
        #expect(!running.goesOn(from: live, to: left) && done.goesOn(from: live, to: left))
        let late = lifting(live, at: start.addingTimeInterval(-20))
        #expect(running.goesOn(from: live, to: late))
        // One this Watch already had when the clock was started, by a phone whose time is a little ahead, isn't news.
        let ahead = lifting(live, at: start.addingTimeInterval(2))
        var moved = ahead
        moved.skipSet(item: lift, set: 1)
        #expect(running.goesOn(from: ahead, to: moved))
        // A drill is something else too.
        let drill = try #require(live.items.firstIndex { $0.plan.role == .mobility && $0.mobilityTest == nil })
        var stretched = live
        stretched.log(item: drill, set: 0, reps: 1, loadKg: nil, rating: nil, seconds: 30, environment: DockSupport.environment, now: end)
        #expect(!running.goesOn(from: live, to: stretched))
    }

    /// "Do this now" alone stops no cardio, as on the phone. A drill's countdown would go off behind the other exercise.
    @Test func somethingElsePutInFrontStopsOnlyADrill() throws {
        var (live, index) = try session()
        let drill = try #require(live.items.firstIndex { $0.plan.role == .mobility && $0.mobilityTest == nil })
        let (cardio, stretch) = (live.items[index].id, live.items[drill].id)
        live.doNext(item: drill)
        let countdown = ItemTimer(item: stretch, set: 0, started: start)
        #expect(live.current.map { live.items[$0.item].id } == stretch && countdown.goesOn(from: live, to: live))
        var front = live
        front.doNext(item: try #require(front.items.firstIndex { $0.id == cardio }))
        #expect(!countdown.goesOn(from: live, to: front))

        for ended in [nil, end] {
            let timer = ItemTimer(item: cardio, set: 0, started: start, ended: ended)
            var lifting = front
            lifting.doNext(item: try #require(lifting.items.firstIndex { $0.plan.isStrength }))
            #expect(timer.goesOn(from: front, to: lifting))
        }
    }

    /// The face and the wrist's taps go by the same clock: this Watch's for the piece, else the phone's, never another item's.
    @Test func theTapsGoByTheClockOnTheFace() throws {
        var (live, index) = try session()
        let intervals = ConditioningPlan(minutes: 3, zones: 4...5, style: .intervals, workSeconds: 30, restSeconds: 60)
        live.items[index].plan.conditioning = intervals
        let drill = try #require(live.items.firstIndex { $0.plan.role == .mobility && $0.mobilityTest == nil })
        let hold = ItemTimer(item: live.items[drill].id, set: 0, started: start.addingTimeInterval(-10))
        let cardio = live.items[index].id
        live.startConditioning(item: index, now: start)
        // A lift in front: no taps for a clock left running behind it.
        #expect(live.nextCardioCue(nil, after: start) == nil)
        #expect(live.nextCardioCue(ItemTimer(item: cardio, set: 0, started: start), after: start) == nil)

        live.doNext(item: index)
        index = try #require(live.items.firstIndex { $0.id == cardio })
        // Started on the phone, with a drill's countdown still going here.
        for timer in [nil, hold] {
            #expect(entry(live, index, timer)?.draft.started == start)
            let next = live.nextCardioCue(timer, after: start.addingTimeInterval(31))
            #expect(next?.date == start.addingTimeInterval(90) && next?.cue == .work)
        }
        // This Watch's own is the one, when it has one; stopped, it taps for nothing, whatever the phone's does.
        let own = ItemTimer(item: cardio, set: 0, started: start.addingTimeInterval(5))
        #expect(entry(live, index, own)?.draft.started == own.started)
        #expect(live.nextCardioCue(own, after: start)?.date == start.addingTimeInterval(35))
        #expect(live.nextCardioCue(ItemTimer(item: cardio, set: 0, started: start, ended: end), after: start) == nil)
        live.endConditioning(item: index, now: start.addingTimeInterval(20))
        #expect(live.nextCardioCue(nil, after: start.addingTimeInterval(21)) == nil)
    }

    // MARK: The entry

    @Test func theEntryGoesByTheClock() throws {
        let (live, index) = try session()
        let ready = try #require(entry(live, index, nil)).draft
        #expect(ready.stage == .ready && ready.number(.intensity) == "8" && ready.number(.amount) == "120")
        let running = try #require(entry(live, index, clock(live, index))).draft
        #expect(running.stage == .running && running.started == start)
        // Relaunched between Done and the rating, hours later or not: the same minutes.
        var done = try #require(entry(live, index, clock(live, index, ended: end))).draft
        #expect(done.stage == .confirming && done.number(.minutes) == "15")
        let logged = done.rate(.orange, now: end.addingTimeInterval(7200))
        #expect(logged?.from == start && logged?.to == end && logged?.result.seconds == 900)
        // Another item's clock isn't this one's.
        let other = ItemTimer(item: UUID(), set: 0, started: start, ended: end)
        #expect(entry(live, index, other)?.draft.stage == .ready)
        // Nor is there anything to enter for a lift.
        #expect(entry(live, try #require(live.items.firstIndex { $0.plan.isStrength }), nil) == nil)
    }

    @Test func whatsPutRightIsKept() throws {
        let (live, index) = try session()
        let timer = clock(live, index, ended: end)
        var held = try #require(entry(live, index, timer))
        held.draft.step(.amount, by: 2)
        #expect(entry(live, index, timer, held: held)?.draft.number(.amount) == "140")
        // Through "how far" too.
        let asked = held.draft.rate(.red, now: end.addingTimeInterval(5))
        #expect(asked == nil && held.draft.stage == .howFar)
        #expect(entry(live, index, timer, held: held) == held)

        // Any copy of the session the phone sends has it still, a swap there and back with a new set included.
        var back = live
        for id in [Self.bike, Self.stairs] { back.swap(item: index, to: Fixture.catalog.resolve(id), environment: environment) }
        try #require(back.items[index].sets[0].id != live.items[index].sets[0].id)
        #expect(entry(back, index, timer, held: held) == held)
    }

    @Test func itGoesWithThePiece() throws {
        let (live, index) = try session()
        let timer = clock(live, index, ended: end)
        var held = try #require(entry(live, index, timer))
        held.draft.step(.amount, by: 2)

        var (logged, skipped, swapped) = (live, live, live)
        logged.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:])
        skipped.skip(item: index)
        #expect(entry(logged, index, timer, held: held) == nil && entry(skipped, index, timer, held: held) == nil)
        swapped.swap(item: index, to: Fixture.catalog.resolve(Self.bike), environment: environment)
        let onTheBike = try #require(entry(swapped, index, nil, held: held)).draft
        #expect(onTheBike.stage == .ready && onTheBike.number(.intensity) == "9" && onTheBike.number(.amount) == "5.5")
        // Even with the old clock still there, the numbers are the bike's own.
        #expect(entry(swapped, index, timer, held: held)?.draft.number(.amount) == "5.5")

        // Its clock put away, the numbers it led to go too; started again, it's a new piece.
        #expect(entry(live, index, nil, held: held)?.draft == entry(live, index, nil)?.draft)
        let again = ItemTimer(item: live.items[index].id, set: 0, started: end.addingTimeInterval(60))
        let restarted = try #require(entry(live, index, again, held: held)).draft
        #expect(restarted.stage == .running && restarted.number(.amount) == "120")
    }

    /// The phone's copy says when it was started there, so finishing it on the Watch gives the real minutes.
    @Test func aPieceStartedOnThePhoneGoesOnHere() throws {
        let (before, index) = try session()
        var live = before
        for earlier in live.items.indices where earlier < index { live.skip(item: earlier, now: DockSupport.start) }
        live.startConditioning(item: index, now: start)
        let running = try #require(entry(live, index, nil))
        #expect(running.draft.stage == .running && running.draft.started == start)

        // Done here is this Watch's, from the phone's start.
        let timer = try #require(running.done(now: end))
        #expect(timer == clock(live, index, ended: end))
        var done = try #require(entry(live, index, timer)).draft
        let logged = done.rate(.orange, now: end.addingTimeInterval(5))
        #expect(logged?.minutes == 15 && logged?.from == start && logged?.to == end)

        // Done on the phone too, with the numbers still to confirm on either; started here again, this one's clock is the one.
        live.endConditioning(item: index, now: end)
        #expect(entry(live, index, nil)?.draft.stage == .confirming)
        let later = start.addingTimeInterval(120)
        #expect(entry(live, index, ItemTimer(item: live.items[index].id, set: 0, started: later))?.draft.started == later)

        // Done on the phone without Start: the plan's minutes, and no clock to go on with.
        var unstarted = before
        unstarted.endConditioning(item: index, now: end)
        let planned = try #require(entry(unstarted, index, nil))
        #expect(planned.draft.stage == .confirming && planned.draft.number(.minutes) == "15" && !planned.offersKeepGoing(in: unstarted))
        #expect(planned.keptGoing(in: unstarted, now: end.addingTimeInterval(5)) == nil && planned.done(now: end) == nil)
    }

    /// Done comes up under the finger that tapped Start, and Double Tap presses both.
    @Test func doneIsIgnoredStraightAfterStart() throws {
        let (live, index) = try session()
        let running = try #require(entry(live, index, clock(live, index)))
        #expect(running.done(now: start) == nil && running.done(now: start.addingTimeInterval(0.4)) == nil)
        #expect(running.done(now: start.addingTimeInterval(0.5)) == clock(live, index, ended: start.addingTimeInterval(0.5)))
        // The time set back since: Done isn't dead until it comes round.
        #expect(running.done(now: start.addingTimeInterval(-60)) != nil)
        // Before Start there's no Done, and after it there's one.
        #expect(entry(live, index, nil)?.done(now: end) == nil)
        #expect(entry(live, index, clock(live, index, ended: end))?.done(now: end.addingTimeInterval(60)) == nil)
    }

    @Test func aDonePressedByMistakeCanBeTakenBack() throws {
        let (live, index) = try session()
        let running = clock(live, index)
        for other in [running, nil] { #expect(try #require(entry(live, index, other)).offersKeepGoing(in: live) == false) }
        var held = try #require(entry(live, index, clock(live, index, ended: end)))
        #expect(held.offersKeepGoing(in: live))
        // Not by the tap that pressed Done.
        #expect(held.keptGoing(in: live, now: end.addingTimeInterval(0.4)) == nil)
        held.draft.step(.amount, by: -3)
        let timer = try #require(held.keptGoing(in: live, now: end.addingTimeInterval(20)))
        #expect(timer == running)

        // The same start, the time since the mistake counted, and the numbers the target's again.
        let on = try #require(entry(live, index, timer, held: held))
        #expect(on.draft.stage == .running && on.draft.started == start && on.draft.number(.amount) == "120")
        let again = try #require(on.done(now: start.addingTimeInterval(1200)))
        #expect(entry(live, index, again, held: held)?.draft.number(.minutes) == "20")

        // Asked how far, it's Back first.
        var full = try #require(entry(live, index, clock(live, index, ended: end)))
        let far = full.draft.rate(.red, now: end.addingTimeInterval(5))
        #expect(far == nil && full.draft.stage == .howFar && !full.offersKeepGoing(in: live))
        #expect(full.keptGoing(in: live, now: end.addingTimeInterval(20)) == nil)

        // Stopped on the phone, gone on with here.
        var phones = live
        phones.startConditioning(item: index, now: start)
        phones.endConditioning(item: index, now: end)
        #expect(entry(phones, index, nil)?.keptGoing(in: phones, now: end.addingTimeInterval(20)) == running)
        #expect(entry(phones, index, running)?.draft.stage == .running)
    }

    /// Going on after some lifting would count it as cardio. Undone, it was never done.
    @Test func keepGoingIsNotOfferedOnceSomethingElseIsLogged() throws {
        let (live, index) = try session()
        let lift = try #require(live.items.firstIndex { $0.plan.isStrength })
        let stopped = try #require(entry(live, index, clock(live, index, ended: end)))
        let later = end.addingTimeInterval(120)
        func lifting(at date: Date) -> LiveSession {
            var after = live
            after.log(item: lift, set: 0, reps: 5, loadKg: 60, rating: .orange, environment: DockSupport.environment, now: date)
            return after
        }
        // The phone's button goes by the session's rule with its own entry, the Watch's by its own.
        let before = lifting(at: end.addingTimeInterval(-20))
        #expect(stopped.offersKeepGoing(in: before) && before.offersKeepGoing(stopped.draft, item: index))
        #expect(stopped.keptGoing(in: before, now: later) == clock(live, index))
        var since = lifting(at: end.addingTimeInterval(60))
        #expect(!stopped.offersKeepGoing(in: since) && !since.offersKeepGoing(stopped.draft, item: index))
        #expect(stopped.keptGoing(in: since, now: later) == nil)
        let undone = since.undoLastSet(now: later)
        #expect(undone && stopped.offersKeepGoing(in: since))
        #expect(!live.offersKeepGoing(stopped.draft, item: 99))
    }

    /// From an iPhone with the version before: no target, so the first time on the machine, and a plan done another way than
    /// its exercise asks for the time alone.
    @Test func aPlanWithNoTargetIsAskedAsAFirstTime() throws {
        var (live, index) = try session()
        live.items[index].plan.conditioning = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        var first = try #require(entry(live, index, clock(live, index, ended: end))).draft
        #expect(first.needsNumbers && first.missingNumbers == "Fill in the level and the floors: next time builds on them.")
        first.step(.intensity, by: 1)
        #expect(first.number(.intensity) == "6" && first.number(.amount) == "–")

        live.items[index].exerciseID = Self.intervals
        var easy = try #require(entry(live, index, clock(live, index, ended: end))).draft
        #expect(easy.fields == [.minutes] && !easy.needsNumbers && easy.noteForTheEnd == nil)
        let logged = easy.rate(.orange, now: end.addingTimeInterval(5))
        #expect(logged?.minutes == 15 && logged?.result == CardioResult(rating: .orange, seconds: 900))
    }

    /// A session kept from before a cardio item had a plan of its own: its minutes are all there is.
    @Test func aPieceWithOnlyMinutesCanStillBeDone() throws {
        var (live, index) = try session()
        live.items[index].plan.conditioning = nil
        live.items[index].plan.seconds = 1200
        #expect(live.items[index].cardioPlan == ConditioningPlan(minutes: 20, zones: 2...3, style: .steady))
        #expect(entry(live, index, nil)?.draft.number(.minutes) == "20")
        #expect(live.items.first { $0.plan.isStrength }?.cardioPlan == nil)
    }

    // MARK: Ended at "How did it go?"

    /// The Watch's own session: its clock isn't in the session, and Done on it was no change to the session, so one nobody came
    /// back to is over at Done.
    @Test func endingItsOwnSessionKeepsAPieceNobodyRated() throws {
        let zones = SessionEndingTests.zones
        var (live, index) = try session()
        live.record(heartRate: 140, zones: zones, now: start.addingTimeInterval(60))
        live.record(heartRate: 100, zones: zones, now: end.addingTimeInterval(60))
        let done = clock(live, index, ended: end)
        func finish(_ timer: ItemTimer?) -> SessionEnding {
            SessionEnding.finish(
                live, timer: timer, feedback: nil, now: end.addingTimeInterval(600), timeZone: .gmt, zones: zones, strength: nil)
        }
        func close(_ timer: ItemTimer?) -> SessionEnding {
            SessionEnding.closing(live, timer: timer, timeZone: .gmt, zones: zones, strength: nil)
        }
        for ending in [finish(done), close(done)] {
            #expect(ending.keeps && ending.record.conditioning.count == 1)
            let log = try #require(ending.record.conditioning.first)
            #expect(log.minutes == 15 && log.seconds == 900 && log.averageHeartRate == 140 && log.numbers == nil && log.rating == nil)
            #expect(ending.session.items[index].sets[0].logged?.date == end)
        }
        #expect(live.updatedAt < end && close(done).record.end == end)
        // Something done after it: over then.
        live.updatedAt = end.addingTimeInterval(120)
        #expect(close(done).record.end == live.updatedAt)

        // Still running, a drill's, or none: nobody said a piece was done.
        let drill = try #require(live.items.firstIndex { $0.plan.role == .mobility && $0.mobilityTest == nil })
        for timer in [clock(live, index), ItemTimer(item: live.items[drill].id, set: 0, started: start, ended: end), nil] {
            #expect(!finish(timer).keeps && !close(timer).keeps)
        }
    }

    /// The iPhone's session: the phone doesn't know this Watch's clock, so it's sent the piece before it's asked to finish, and
    /// logs it once, whatever clock it has of its own.
    @Test func thePhoneIsSentAPieceNobodyRated() throws {
        let zones = SessionEndingTests.zones
        let (before, index) = try session()
        for phonesToo in [false, true] {
            var phone = before
            if phonesToo {
                phone.startConditioning(item: index, now: start)
                phone.endConditioning(item: index, now: end.addingTimeInterval(60))
            }
            var here = MirroredSession(phone, sentAt: end)
            here.record(heartRate: 140, zones: zones, now: start.addingTimeInterval(60))
            let kinds = here.session.loggingUnrated(clock(phone, index, ended: end), zones: zones)
            #expect(kinds.count == 1)
            for kind in kinds { _ = here.make(kind, environment: environment, now: end.addingTimeInterval(600)) }
            for change in here.pending { phone.take(change, environment: environment) }
            let ending = SessionEnding.finish(
                phone, feedback: nil, now: end.addingTimeInterval(610), timeZone: .gmt, zones: zones, strength: nil)
            #expect(ending.record.conditioning.count == 1)
            let log = try #require(ending.record.conditioning.first)
            #expect(log.minutes == 15 && log.averageHeartRate == 140 && log.numbers == nil && log.rating == nil)
            #expect(ending.session.items[index].sets[0].logged?.date == end)
            // It's landed, so there's nothing more to send.
            #expect(phone.loggingUnrated(nil, zones: zones).isEmpty)
        }
        // Not one that's running, skipped or logged.
        var (skipped, logged) = (before, before)
        skipped.skip(item: index)
        logged.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:])
        let (running, done) = (clock(before, index), clock(before, index, ended: end))
        for (live, timer) in [(before, running), (before, nil), (skipped, done), (logged, done)] {
            #expect(live.loggingUnrated(timer, zones: zones).isEmpty)
        }
    }

    /// The Watch's Finish face offers only to close without saving when nothing's logged.
    @Test func aPieceNobodyRatedIsSomethingToSave() throws {
        var (live, index) = try session()
        let done = clock(live, index, ended: end)
        #expect(!live.keepsAnything(nil) && !live.keepsAnything(clock(live, index)) && live.keepsAnything(done))
        #expect(!live.isAllDone(done))
        for other in live.items.indices where other != index { live.skip(item: other) }
        #expect(live.isAllDone(done) && !live.isAllDone(clock(live, index)) && !live.isComplete)
        live.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:])
        #expect(live.keepsAnything() && live.isAllDone())
    }

    // MARK: What it's for

    /// "of 15 min" and the tap at the end are for a piece that's for a time. The sentence says which it is.
    @Test func onlyAPieceForATimeIsTimed() {
        let plan = { CardioDraftTests.plan($0, $1, $2, $3) }
        let until = [plan(Self.stairs, .progress, 8, 120), plan(Self.stairs, .easy, 8, 90), plan("rower-zone-2", .progress, 150, 3000)]
        let timed = [
            plan(Self.stairs, .baseline, nil, nil), plan(Self.stairs, .held, 8, nil), plan(Self.intervals, .baseline, nil, 7),
            plan(Self.intervals, .progress, 10, 8), plan(Self.intervals, .held, 10, 7), ConditioningPlan(minutes: 20, zones: 2...2, style: .steady),
            ConditioningPlan(minutes: 10, zones: 4...5, style: .intervals, workSeconds: 30, restSeconds: 30),
        ]
        for plan in until { #expect(!plan.isTimed && plan.summary.contains(" until "), "\(plan.summary)") }
        for plan in timed { #expect(plan.isTimed && !plan.summary.contains(" until "), "\(plan.summary)") }
    }

    /// With the clock, the phase and "of 8 min" on the face there's no room for an interval's whole sentence, nor need.
    @Test func whileItRunsIntervalsSayOnlyWhatTheClockDoesnt() {
        #expect(CardioDraftTests.plan(Self.intervals, .progress, 10, 8).runningSummary == "Level 10 for 8 rounds")
        #expect(CardioDraftTests.plan(Self.intervals, .baseline, nil, 7).runningSummary == "7 rounds at a level you can hold")
        for plan in [
            CardioDraftTests.climb, CardioDraftTests.plan(Self.stairs, .held, 8), ConditioningPlan(minutes: 20, zones: 2...2, style: .steady),
        ] {
            #expect(plan.runningSummary == plan.summary)
        }
    }

    @Test func aTimedPieceTapsAtItsMinutesAndOneUntilAnAmountNever() {
        let held = CardioDraftTests.plan(Self.stairs, .held, 8)
        #expect(held.nextCue(started: start, after: start)?.date == start.addingTimeInterval(900))
        #expect(held.nextCue(started: start, after: start)?.cue == .timeUp)
        #expect(held.nextCue(started: start, after: start.addingTimeInterval(900)) == nil)
        for seconds in [0.0, 600, 899, 901] {
            #expect(CardioDraftTests.climb.nextCue(started: start, after: start.addingTimeInterval(seconds)) == nil)
        }
    }

    @Test func intervalsTapAtEachSwitch() {
        let plan = ConditioningPlan(minutes: 3, zones: 4...5, style: .intervals, workSeconds: 30, restSeconds: 60)
        var cues: [String] = []
        var now = start
        while let next = plan.nextCue(started: start, after: now), cues.count < 10 {
            cues.append("\(Int(next.date.timeIntervalSince(start))) \(next.cue)")
            now = next.date
        }
        // Not a new round at the end: the piece is over.
        #expect(cues == ["30 easy", "90 work", "120 easy", "180 timeUp"])

        let phases = [0.0, 29.6, 30, 89, 90].map { plan.phase(elapsed: $0) }
        #expect(phases.map { $0?.work } == [true, true, false, false, true])
        #expect(phases.map { $0?.left } == [30, 1, 60, 1, 30])
        #expect(CardioDraftTests.climb.phase(elapsed: 10) == nil)
    }

    @Test func aNumbersNameHasTheUnitItDoesntSay() {
        func captions(_ id: String, _ distance: DistanceUnit = .km) -> [String] {
            let draft = CardioDraft(
                setID: UUID(), plan: CardioDraftTests.plan(id, distance: distance), exercise: Fixture.catalog.resolve(id), distance: distance)
            return draft.fields.map(draft.caption)
        }
        #expect(captions(Self.stairs) == ["Level", "Floors", "Time · min"])
        #expect(captions("rower-zone-2") == ["Pace · /500 m", "Distance · m", "Time · min"])
        #expect(captions("treadmill-incline-walk", .mile) == ["Speed · mph", "Distance · mi", "Incline · %", "Time · min"])
        #expect(captions(Self.intervals) == ["Level", "Rounds", "Easy level", "Time · min"])
    }

    // MARK: The crown

    @Test func theCrownTurnsOnlyANumberOnScreen() {
        var numbers = CrownNumbers(CardioDraftTests().done(after: 15))
        // The amount to begin with, which the screen has room for.
        #expect(numbers.first == .amount && numbers.takes(.amount) && !numbers.takes(.intensity))
        numbers.show(.intensity, true)
        numbers.show(.amount, true)
        let (up, down, hardly) = (
            numbers.turn(.amount, from: 0, to: 2.4), numbers.turn(.amount, from: 2.4, to: 1), numbers.turn(.amount, from: 1, to: 1.3)
        )
        #expect(up == 2 && down == -1 && hardly == 0)
        #expect(numbers.takes(.intensity) && !numbers.takes(.minutes))

        // Scrolled up to the ratings: wherever the focus is, or goes by itself, nothing is changed out of sight.
        numbers.show(.intensity, false)
        numbers.show(.amount, false)
        #expect(!numbers.takes(.amount) && !numbers.takes(.intensity))
        let unseen = numbers.turn(.amount, from: 1, to: 4)
        #expect(unseen == nil)
        // And back.
        numbers.show(.amount, true)
        let seen = numbers.turn(.amount, from: 4, to: 5)
        #expect(numbers.takes(.amount) && seen == 1)
    }

    /// At the largest text sizes the one it would begin with can be under the screen's edge: the first turn lets go of it, and
    /// the crown scrolls.
    @Test func aFirstNumberUnderTheEdgeIsLetGoOf() {
        var numbers = CrownNumbers(CardioDraftTests().done(after: 15))
        numbers.show(.intensity, true)
        let first = numbers.turn(.amount, from: 0, to: 1)
        #expect(first == nil && !numbers.takes(.amount) && numbers.first == nil)
    }

    @Test func theCrownBeginsWithWhatsLikeliestToNeedIt() {
        let drafts = CardioDraftTests()
        func first(_ plan: ConditioningPlan, _ id: String = Self.stairs) -> CardioDraft.Field? {
            CrownNumbers(drafts.done(plan, id, after: 15)).first
        }
        #expect(first(CardioDraftTests.climb) == .amount)
        // Blank, or blank but for the rounds the plan gave.
        #expect(first(CardioDraftTests.plan(Self.stairs, .baseline)) == .intensity)
        #expect(first(CardioDraftTests.plan(Self.stairs, .held, 8)) == .amount)
        #expect(first(CardioDraftTests.plan(Self.intervals, .baseline, nil, 7), Self.intervals) == .intensity)
        // With only the time, which the clock has right, the crown scrolls.
        #expect(first(ConditioningPlan(minutes: 10, zones: 4...5, style: .intervals, workSeconds: 30, restSeconds: 30)) == nil)
        var far = drafts.done(after: 15)
        _ = far.rate(.red, now: CardioDraftTests.start.addingTimeInterval(1000))
        #expect(far.stage == .howFar && CrownNumbers(far).first == .amount)
    }

    // MARK: What the phone gets

    @Test func theLogHasTheNumbersTheClocksHeartRateAndWhenItEnded() throws {
        var (phone, index) = try session()
        for earlier in phone.items.indices where earlier < index { phone.skip(item: earlier, now: DockSupport.start) }
        let before = phone
        var watch = MirroredSession(phone, sentAt: DockSupport.start)
        let zones = HeartRateZones.estimated(age: 35, resting: 58)
        // Before Start, while it runs, and a quieter minute while the numbers are put right.
        for (seconds, bpm) in [(-30.0, 90.0), (300, 140), (600, 144), (930, 100)] {
            watch.record(heartRate: bpm, zones: zones, now: start.addingTimeInterval(seconds))
        }
        var draft = try #require(entry(watch.session, index, clock(phone, index, ended: end))).draft
        draft.step(.amount, by: 1)
        let confirmed = end.addingTimeInterval(300)
        let rated = draft.rate(.green, now: confirmed)
        let logged = try #require(rated)
        let kind = try #require(watch.session.logging(logged, item: index, zones: zones))
        let stairs = phone.items[index]
        #expect(
            kind
                == .logConditioning(
                    item: stairs.id, minutes: 15, averageHeartRate: 142, zoneMinutes: watch.session.zoneMinutes(from: start, to: end, zones: zones),
                    result: CardioResult(numbers: CardioNumbers(intensity: 8, amount: 130), rating: .green, seconds: 900),
                    exerciseID: Self.stairs, doneAt: end))
        #expect(watch.session.logging(logged, item: 99, zones: zones) == nil)

        // Five minutes to confirm: the piece ended at Done, and the session moved on to mobility when it was logged.
        let made = watch.make(kind, environment: environment, now: confirmed)
        let sent = try JSONDecoder().decode(SessionChange.self, from: JSONEncoder().encode(try #require(made)))
        phone.take(sent, environment: environment)
        for live in [phone, watch.session] {
            #expect(live.items[index].conditioning?.numbers?.amount == 130 && live.items[index].conditioning?.averageHeartRate == 142)
            #expect(live.items[index].sets[0].logged?.date == end && live.updatedAt == confirmed)
            #expect(live.mobilityReached(since: nil) == confirmed)
        }

        // A Watch a version behind doesn't say when, and it's logged as of the change.
        var old = before
        old.apply(
            .logConditioning(item: stairs.id, minutes: 15, averageHeartRate: nil, zoneMinutes: [:]), environment: environment, now: confirmed)
        #expect(old.items[index].sets[0].logged?.date == confirmed && old.updatedAt == confirmed)
        let silent = SessionChange(
            .logConditioning(item: stairs.id, minutes: 15, averageHeartRate: nil, zoneMinutes: [:]), session: old.id, sequence: 1, date: start)
        #expect(!String(decoding: try JSONEncoder().encode(silent), as: UTF8.self).contains("doneAt"))
    }

    /// As a phone a version behind reads this one's: what it doesn't know, it leaves.
    @Test func aPhoneThatDoesntKnowAWordOfItStillTakesTheRest() throws {
        let id = UUID()
        let newer = """
            {"kind":{"logConditioning":{"item":"\(id)","minutes":12,"zoneMinutes":{},"doneAt":0,"aLaterVersions":true}},
            "session":"\(UUID())","sequence":1,"date":0}
            """
        let change = try JSONDecoder().decode(SessionChange.self, from: Data(newer.utf8))
        #expect(
            change.kind
                == .logConditioning(
                    item: id, minutes: 12, averageHeartRate: nil, zoneMinutes: [:], doneAt: Date(timeIntervalSinceReferenceDate: 0)))
    }

    // MARK: Another machine

    @Test func cardioNotDoneOffersASwapAsALiftDoes() throws {
        var (live, index) = try session()
        #expect(live.items[index].offersSwap && live.items.first { $0.plan.isStrength }?.offersSwap == true)
        #expect(live.items.filter { $0.plan.role == .mobility }.allSatisfy { !$0.offersSwap })
        live.logConditioning(item: index, minutes: 15, averageHeartRate: nil, zoneMinutes: [:])
        live.skip(item: 0)
        #expect(!live.items[index].offersSwap && !live.items[0].offersSwap)
    }

    /// The Watch shows eight, so which come first matters more there.
    @Test func theWatchOffersWhatThePhoneDoesInItsOrder() throws {
        let context = PhoneContext(
            plan: nil, upNext: nil, gym: DockSupport.gym, trust: TrustState(experience: .experienced),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: [:], enduranceScore: 50, heartRateGuidedRest: false,
            zones: .estimated(age: 35, resting: 58), units: UnitPreference(weight: .kg, length: .cm))
        for id in [Self.stairs, Self.intervals, "barbell-bench-press"] {
            let exercise = Fixture.catalog.resolve(id)
            let phone = SwapOptions.options(
                for: exercise, query: "", catalog: Fixture.catalog, availability: DockSupport.gym.availability, injuries: [], avoid: [])
            let watch = context.swaps(for: exercise, catalog: Fixture.catalog, limit: 8)
            #expect(watch.map(\.id) == phone.prefix(8).map(\.id) && watch.count == 8, "\(id)")
        }
        let first = context.swaps(for: Fixture.catalog.resolve(Self.stairs), catalog: Fixture.catalog, limit: 3)
        #expect(first.allSatisfy { $0.conditioning?.style == .steady })
    }
}
