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

        // Put aside for another exercise, its clock goes, and so do the numbers it led to; started again, it's a new piece.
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
        #expect(live.phonesCardioClock == clock(live, index))

        // Done here is this Watch's, from the phone's start.
        let timer = try #require(running.done(now: end))
        #expect(timer == clock(live, index, ended: end))
        var done = try #require(entry(live, index, timer)).draft
        let logged = done.rate(.orange, now: end.addingTimeInterval(5))
        #expect(logged?.minutes == 15 && logged?.from == start && logged?.to == end)

        // Done on the phone too, with the numbers still to confirm on either; started here again, this one's clock is the one.
        live.endConditioning(item: index, now: end)
        #expect(entry(live, index, nil)?.draft.stage == .confirming && live.phonesCardioClock?.ended == end)
        let later = start.addingTimeInterval(120)
        #expect(entry(live, index, ItemTimer(item: live.items[index].id, set: 0, started: later))?.draft.started == later)

        // Done on the phone without Start: the plan's minutes, and no clock to go on with.
        var unstarted = before
        unstarted.endConditioning(item: index, now: end)
        let planned = try #require(entry(unstarted, index, nil))
        #expect(planned.draft.stage == .confirming && planned.draft.number(.minutes) == "15" && !planned.canKeepGoing)
        #expect(planned.keptGoing(now: end.addingTimeInterval(5)) == nil && planned.done(now: end) == nil)
        // Nothing to tap for, and nothing when a lift is in front.
        #expect(unstarted.phonesCardioClock == nil && before.phonesCardioClock == nil)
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
        #expect(entry(live, index, running)?.canKeepGoing == false && entry(live, index, nil)?.canKeepGoing == false)
        var held = try #require(entry(live, index, clock(live, index, ended: end)))
        #expect(held.canKeepGoing)
        // Not by the tap that pressed Done.
        #expect(held.keptGoing(now: end.addingTimeInterval(0.4)) == nil)
        held.draft.step(.amount, by: -3)
        let timer = try #require(held.keptGoing(now: end.addingTimeInterval(20)))
        #expect(timer == running)

        // The same start, the time since the mistake counted, and the numbers the target's again.
        let on = try #require(entry(live, index, timer, held: held))
        #expect(on.draft.stage == .running && on.draft.started == start && on.draft.number(.amount) == "120")
        let again = try #require(on.done(now: start.addingTimeInterval(1200)))
        #expect(entry(live, index, again, held: held)?.draft.number(.minutes) == "20")

        // Asked how far, it's Back first.
        var full = try #require(entry(live, index, clock(live, index, ended: end)))
        let far = full.draft.rate(.red, now: end.addingTimeInterval(5))
        #expect(far == nil && full.draft.stage == .howFar && !full.canKeepGoing && full.keptGoing(now: end.addingTimeInterval(20)) == nil)

        // Stopped on the phone, gone on with here.
        var phones = live
        phones.startConditioning(item: index, now: start)
        phones.endConditioning(item: index, now: end)
        #expect(entry(phones, index, nil)?.keptGoing(now: end.addingTimeInterval(20)) == running)
        #expect(entry(phones, index, running)?.draft.stage == .running)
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
