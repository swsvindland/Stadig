import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Entering a cardio piece: its clock, the numbers read off the machine and how it went, and putting them right after.
@Suite("Entering a cardio piece")
struct CardioDraftTests {
    static let stairs = "stairmaster-zone-2"
    static let start = DockSupport.start

    static func exercise(_ id: String) -> Exercise { Fixture.catalog.resolve(id) }

    static func plan(
        _ id: String = stairs, _ kind: CardioTarget.Kind = .progress, _ intensity: Double? = nil, _ amount: Double? = nil, setting: Double? = nil,
        minutes: Int = 15, distance: DistanceUnit = .km
    ) -> ConditioningPlan {
        let spec = exercise(id).conditioning!
        return ConditioningPlan(
            minutes: minutes, zones: spec.zones, style: spec.style, workSeconds: spec.workSeconds, restSeconds: spec.restSeconds,
            target: CardioTarget(
                kind: kind, spec: spec.progression!, distance: distance, intensity: intensity, amount: amount, setting: setting, slice: 20,
                window: 10...20))
    }

    /// Level 8 until 120 floors, about 15 minutes.
    static let climb = plan(stairs, .progress, 8, 120)

    func draft(_ plan: ConditioningPlan = climb, _ id: String = stairs, distance: DistanceUnit = .km) -> CardioDraft {
        CardioDraft(setID: UUID(), plan: plan, exercise: Self.exercise(id), distance: distance)
    }

    /// Done after `minutes` on the clock.
    func done(_ plan: ConditioningPlan = climb, _ id: String = stairs, after minutes: Double, distance: DistanceUnit = .km) -> CardioDraft {
        var draft = draft(plan, id, distance: distance)
        draft.start(now: Self.start)
        draft.finish(now: Self.start.addingTimeInterval(minutes * 60))
        return draft
    }

    /// What a rating logs, and where it leaves the entry: `#expect` can't call a mutating function itself.
    func rated(_ draft: CardioDraft, _ rating: SetRating) -> (logged: CardioDraft.Logged?, draft: CardioDraft) {
        var draft = draft
        let logged = draft.rate(rating)
        return (logged, draft)
    }

    func numbers(_ intensity: Double, _ amount: Double) -> CardioNumbers { CardioNumbers(intensity: intensity, amount: amount) }

    // MARK: The numbers

    @Test func theNumbersStartAtTheTarget() throws {
        var draft = draft()
        #expect(draft.stage == .ready && draft.fields == [.intensity, .amount, .minutes] && !draft.needsNumbers)
        #expect(draft.value(.intensity) == 8 && draft.value(.amount) == 120 && draft.value(.minutes) == 15)
        #expect(draft.fields.map(draft.label) == ["Level", "Floors", "Time"])
        #expect(draft.fields.map(draft.number) == ["8", "120", "15"])
        #expect(draft.fields.map(draft.symbol) == [nil, "floors", "min"])
        // Nothing to rate until it's done.
        #expect(rated(draft, .orange).logged == nil && rated(draft, .orange).draft == draft)

        draft.start(now: Self.start)
        // A second tap doesn't start it again.
        draft.start(now: Self.start.addingTimeInterval(60))
        #expect(draft.stage == .running && draft.started == Self.start)
        #expect(rated(draft, .orange).logged == nil && rated(draft, .orange).draft == draft)
        let end = Self.start.addingTimeInterval(14 * 60 + 31)
        draft.finish(now: end)
        // Nor does Done tapped again, or Start, move the end.
        draft.finish(now: end.addingTimeInterval(600))
        draft.start(now: end.addingTimeInterval(600))
        #expect(draft.stage == .confirming && draft.finished == end && draft.started == Self.start)

        let logged = try #require(rated(draft, .orange).logged)
        #expect(logged.result == CardioResult(numbers: numbers(8, 120), rating: .orange, seconds: 871))
        #expect(logged.minutes == 14 && logged.from == Self.start && logged.to == end)
    }

    @Test func aBaselineStartsBlank() throws {
        let plan = Self.plan(Self.stairs, .baseline, minutes: 20)
        var draft = done(plan, after: 20)
        #expect(draft.number(.intensity) == "–" && draft.number(.amount) == "–" && draft.needsNumbers)
        #expect(draft.value(.intensity) == nil && draft.value(.amount) == nil)
        // It can be left at that.
        let unsaid = try #require(rated(draft, .green).logged)
        #expect(unsaid.result == CardioResult(rating: .green, seconds: 1200))

        // A blank one begins where the measure does, whichever way it's stepped.
        draft.step(.intensity, by: 1)
        #expect(draft.value(.intensity) == 6 && draft.needsNumbers)
        draft.step(.intensity, by: 1)
        #expect(draft.value(.intensity) == 7)
        // One of the two says nothing by itself.
        #expect(rated(draft, .orange).logged?.result.numbers == nil)
        draft.step(.amount, by: -1)
        #expect(draft.value(.amount) == 50 && !draft.needsNumbers)
        // A baseline asked for no amount, so there's none to have fallen short of.
        #expect(rated(draft, .red).logged?.result == CardioResult(numbers: numbers(7, 50), rating: .red, seconds: 1200))
    }

    @Test func aBaselinesRoundsComeFromTheTarget() throws {
        let plan = Self.plan("stairmaster-intervals", .baseline, nil, 5, minutes: 10)
        var draft = done(plan, "stairmaster-intervals", after: 10)
        #expect(draft.number(.intensity) == "–" && draft.number(.amount) == "5" && draft.needsNumbers)
        // How far it got has nowhere to be kept without a level, so it's logged without numbers, like any rating with a blank.
        let blank = rated(draft, .red)
        #expect(blank.logged?.result == CardioResult(rating: .red, seconds: 600) && blank.draft.stage == .confirming)
        draft.step(.intensity, by: 1)
        #expect(rated(draft, .orange).logged?.result.numbers == numbers(10, 5))
        let missed = rated(draft, .red)
        #expect(missed.logged == nil && missed.draft.stage == .howFar && missed.draft.value(.amount) == 4)
    }

    @Test func theNumberShownIsWhatSteps() {
        var rower = done(Self.plan("rower-zone-2", .progress, 150, 2500), "rower-zone-2", after: 12)
        #expect(rower.number(.intensity) == "2:30" && rower.symbol(.intensity) == "/500 m")
        // A slower pace is a bigger number.
        rower.step(.intensity, by: 1)
        #expect(rower.number(.intensity) == "2:35")
        rower.step(.amount, by: -2)
        #expect(rower.value(.amount) == 2000)
        rower.step(.amount, by: -50)
        #expect(rower.value(.amount) == 250)
    }

    @Test func inMilesTheNumbersAreRound() {
        let walk = "treadmill-incline-walk"
        var draft = done(Self.plan(walk, .baseline, minutes: 20, distance: .mile), walk, after: 20, distance: .mile)
        draft.step(.intensity, by: 1)
        #expect(draft.number(.intensity) == "3" && draft.symbol(.intensity) == "mph")
        draft.step(.intensity, by: 1)
        #expect(draft.number(.intensity) == (3.3).formatted())
        draft.step(.amount, by: 1)
        #expect(draft.number(.amount) == (0.6).formatted() && draft.symbol(.amount) == "mi")
        // Both ends can be reached, and left again.
        draft.step(.intensity, by: 50)
        #expect(draft.value(.intensity) == 9 && draft.number(.intensity) == (5.6).formatted())
        draft.step(.intensity, by: -1)
        #expect(draft.number(.intensity) == (5.4).formatted())
        draft.step(.intensity, by: -50)
        #expect(draft.value(.intensity) == 2)
        draft.step(.intensity, by: 1)
        #expect(draft.number(.intensity) == (1.5).formatted())
    }

    @Test func typingTakesAGoodNumberAndRefusesTheRest() {
        var draft = done(after: 15)
        let took = [draft.type("9", .intensity), draft.type("94", .amount), draft.type(" 16 ", .minutes)]
        #expect(took == [true, true, true])
        #expect(draft.value(.intensity) == 9 && draft.value(.amount) == 94 && draft.value(.minutes) == 16)
        for (text, field) in [
            ("0", .intensity), ("abc", .intensity), ("", .amount), ("5000", .amount), ("505", .amount), ("0", .minutes), ("2000", .minutes),
            ("5", .setting),
        ] as [(String, CardioDraft.Field)] {
            let took = draft.type(text, field)
            #expect(!took, "\(text) as \(field)")
        }
        #expect(draft.value(.intensity) == 9 && draft.value(.amount) == 94 && draft.value(.minutes) == 16 && draft.value(.setting) == nil)
    }

    /// What the keypad needs: a level has no decimals, and a pace is minutes and seconds.
    @Test func eachNumberSaysHowItsTyped() {
        func typing(_ id: String) -> [CardioTyping] {
            let draft = draft(Self.plan(id, .baseline, nil, nil), id)
            return draft.fields.map(draft.typing)
        }
        #expect(typing(Self.stairs) == [.whole, .whole, .whole])
        #expect(typing("rower-zone-2") == [.minutesAndSeconds, .whole, .whole])
        #expect(typing("outdoor-run") == [.minutesAndSeconds, .decimal, .whole])
        // An incline is noted to a decimal, though it's counted in ones.
        #expect(typing("treadmill-incline-walk") == [.decimal, .decimal, .decimal, .whole])
        #expect(typing("stairmaster-intervals") == [.whole, .whole, .whole, .whole])
    }

    /// Opened to type over and left as it was, every number is the same one: "2,500" would be read as two and a half.
    @Test func typingStartsFromTheNumberItself() {
        for (id, intensity, amount, setting) in [
            (Self.stairs, 8, 120, nil), ("rower-zone-2", 150, 2500, nil), ("bike-zone-2", 9, 5500, nil), ("outdoor-run", 360, 2400, nil),
            ("treadmill-incline-walk", 5.5, 1600, 7.5),
        ] as [(String, Double, Double, Double?)] {
            let draft = done(Self.plan(id, .progress, intensity, amount, setting: setting), id, after: 15)
            for field in draft.fields {
                var typed = draft
                let took = typed.type(draft.typedText(field), field)
                #expect(took && typed.value(field) == draft.value(field), "\(id), \(field): \(draft.typedText(field))")
            }
        }
        #expect(draft(Self.plan(Self.stairs, .baseline)).typedText(.intensity).isEmpty)
    }

    // MARK: The setting

    @Test func anInclineIsNotedAndCarriedOver() throws {
        let walk = "treadmill-incline-walk"
        var first = done(Self.plan(walk, .baseline, minutes: 20), walk, after: 20)
        #expect(first.fields == [.intensity, .amount, .setting, .minutes])
        #expect(first.label(.setting) == "Incline" && first.symbol(.setting) == "%" && first.number(.setting) == "–")
        // It's no reason to say the numbers are missing, and they are.
        #expect(first.needsNumbers)
        first.step(.setting, by: 1)
        #expect(first.number(.setting) == "5")
        first.step(.setting, by: 1)
        #expect(first.number(.setting) == "6")
        first.step(.setting, by: 40)
        #expect(first.value(.setting) == 30)
        first.step(.setting, by: -40)
        #expect(first.value(.setting) == 0)
        let half = first.type("7,5", .setting)
        let steep = first.type("31", .setting)
        #expect(half && !steep && first.number(.setting) == (7.5).formatted())

        let next = done(Self.plan(walk, .progress, 5, 1600, setting: 10, minutes: 19), walk, after: 19)
        #expect(next.number(.setting) == "10")
        #expect(rated(next, .orange).logged?.result.setting == 10)
    }

    @Test func theEasyPartOfAnIntervalReadsLikeTheWork() {
        for (id, label, start, symbol) in [
            ("stairmaster-intervals", "Easy level", "10", nil), ("rower-500m-repeats", "Easy pace", "2:06", "/500 m"),
            ("treadmill-intervals", "Easy speed", "11", "km/h"),
        ] as [(String, String, String, String?)] {
            var draft = done(Self.plan(id, .baseline, nil, 4, minutes: 10), id, after: 10)
            #expect(draft.fields == [.intensity, .amount, .setting, .minutes])
            #expect(draft.label(.setting) == label && draft.symbol(.setting) == symbol)
            draft.step(.setting, by: 1)
            #expect(draft.number(.setting) == start)
        }
        #expect(draft(Self.plan("jump-rope-intervals", .baseline, nil, 8), "jump-rope-intervals").fields == [.intensity, .amount, .minutes])
    }

    // MARK: How it went

    @Test func aMissAsksHowFar() throws {
        // Review Focus 2: tapped with the numbers still at the target.
        var draft = done(after: 9)
        let rating = draft.rate(.red)
        #expect(rating == nil)
        #expect(draft.stage == .howFar && draft.value(.amount) == 70 && draft.value(.intensity) == 8)
        let logged = try #require(draft.logHowFar())
        #expect(logged.result == CardioResult(numbers: numbers(8, 70), rating: .red, seconds: 540))
        #expect(logged.minutes == 9 && logged.from == Self.start && logged.to == Self.start.addingTimeInterval(540))
        draft.step(.amount, by: 1)
        #expect(draft.logHowFar()?.result.numbers?.amount == 80)
    }

    /// "Didn't finish" tapped for "Just right", or a number seen to be wrong.
    @Test func backFromHowFarIsAsItWas() {
        var draft = done(after: 9)
        let took = draft.type("130", .amount)
        let before = draft
        let rating = draft.rate(.red)
        #expect(took && rating == nil && draft.stage == .howFar && draft.value(.amount) == 70)
        draft.step(.amount, by: 1)
        draft.back()
        #expect(draft == before && draft.stage == .confirming && draft.value(.amount) == 130)
        #expect(rated(draft, .orange).logged?.result.numbers == numbers(8, 130))
        #expect(rated(draft, .red).draft.value(.amount) == 70)
    }

    @Test func onlyHowFarHasABackAndAnAmountToLog() throws {
        var running = draft()
        running.start(now: Self.start)
        let correcting = try #require(CardioDraft.correcting(afterTheClimb().items[0], exercise: Self.exercise(Self.stairs), distance: .km))
        for before in [draft(), running, done(after: 9), correcting] {
            var draft = before
            draft.back()
            #expect(draft == before && draft.logHowFar() == nil, "\(before.stage)")
        }
    }

    /// However long the clock says, a miss is under the target, and something.
    @Test(arguments: [(47.0, 110.0), (15, 110), (14, 110), (9, 70), (1, 10)])
    func howFarStaysUnderTheTarget(clock: Double, floors: Double) {
        var draft = done(after: clock)
        // More than asked is no miss of it either.
        draft.step(.amount, by: 1)
        let missed = rated(draft, .red)
        #expect(missed.logged == nil && missed.draft.value(.amount) == floors)
    }

    @Test func howFarWithoutTheClockIsAStepUnder() {
        var draft = draft()
        draft.finish(now: Self.start)
        let missed = rated(draft, .red)
        #expect(missed.logged == nil && missed.draft.value(.amount) == 110)
    }

    @Test func aMissAlreadyCorrectedLogsStraightAway() {
        var draft = done(after: 12)
        draft.step(.amount, by: -3)
        #expect(rated(draft, .red).logged?.result == CardioResult(numbers: numbers(8, 90), rating: .red, seconds: 720))
        #expect(rated(draft, .red).draft.stage == .confirming)
    }

    @Test func aPieceHeldForTheTimeHasNoAmountToMiss() {
        let draft = done(Self.plan(Self.stairs, .held, 8, minutes: 11), after: 11)
        #expect(draft.number(.intensity) == "8" && draft.number(.amount) == "–" && draft.needsNumbers)
        #expect(rated(draft, .red).logged?.result == CardioResult(rating: .red, seconds: 660))
    }

    // MARK: The time

    @Test func theTimeCanBePutRight() throws {
        // Review Focus 1: Done tapped in the changing room.
        var draft = done(after: 47)
        #expect(draft.number(.minutes) == "47")
        let took = draft.type("15", .minutes)
        #expect(took)
        let end = Self.start.addingTimeInterval(47 * 60)
        let logged = try #require(rated(draft, .orange).logged)
        #expect(logged.minutes == 15 && logged.result.seconds == 900)
        #expect(logged.from == Self.start && logged.to == end)
        draft.step(.minutes, by: -20)
        #expect(rated(draft, .orange).logged?.minutes == 1)

        // A step there and back is the clock's own time again.
        var exact = done(after: 14.5)
        exact.step(.minutes, by: 1)
        #expect(rated(exact, .orange).logged?.result.seconds == 900)
        exact.step(.minutes, by: -1)
        #expect(rated(exact, .orange).logged?.result.seconds == 870)
    }

    /// Until it's done there's no time to put right, and one set early would stand in for the clock's.
    @Test func theTimeIsOnlySetOnceItsDone() {
        var running = draft()
        running.start(now: Self.start)
        for before in [draft(), running] {
            var draft = before
            draft.step(.minutes, by: 3)
            let took = draft.type("12", .minutes)
            #expect(!took && draft == before)
            // The machine's numbers can be, while it's still on.
            draft.step(.intensity, by: 1)
            #expect(draft.value(.intensity) == 9)
        }
    }

    @Test func doneWithoutTheClock() throws {
        var draft = draft()
        draft.finish(now: Self.start)
        #expect(draft.stage == .confirming && draft.started == nil)
        let logged = try #require(rated(draft, .orange).logged)
        // The plan's minutes, and no time: nothing measured one, so the rules mustn't hold the numbers to it.
        #expect(logged.minutes == 15 && logged.result.seconds == nil)
        #expect(logged.from == Self.start.addingTimeInterval(-900) && logged.to == Self.start)
        draft.step(.minutes, by: 2)
        let corrected = try #require(rated(draft, .orange).logged)
        #expect(corrected.minutes == 17 && corrected.result.seconds == 1020 && corrected.from == logged.from && corrected.to == logged.to)
        // Said by the person it's a time, the plan's own minutes too.
        let took = draft.type("15", .minutes)
        #expect(took)
        #expect(rated(draft, .orange).logged?.minutes == 15 && rated(draft, .orange).logged?.result.seconds == 900)
    }

    /// Start tapped to see what it does, or the phone's time set back: the piece took what it was planned to.
    @Test(arguments: [0, 0.5, -30]) func aClockOfSecondsIsNoTime(minutes: Double) throws {
        var draft = done(after: minutes)
        let end = Self.start.addingTimeInterval(minutes * 60)
        let logged = try #require(rated(draft, .orange).logged)
        #expect(logged.minutes == 15 && logged.result.seconds == nil)
        #expect(logged.from == end.addingTimeInterval(-900) && logged.to == end)
        draft.step(.minutes, by: -3)
        #expect(rated(draft, .orange).logged?.result.seconds == 720)
        // A whole minute is one.
        let short = done(after: 1)
        #expect(short.value(.minutes) == 1 && rated(short, .orange).logged?.result.seconds == 60)
    }

    // MARK: Plans without a target

    @Test func aPieceFromBeforeThisVersionCanBeLoggedWithNumbers() throws {
        let before = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        var draft = done(before, after: 20)
        #expect(draft.target?.kind == .baseline && draft.fields == [.intensity, .amount, .minutes] && draft.needsNumbers)
        let took = [draft.type("8", .intensity), draft.type("94", .amount)]
        #expect(took == [true, true])
        #expect(rated(draft, .orange).logged?.result.numbers == numbers(8, 94))

        // Its rounds are the ones its minutes hold.
        let rounds = ConditioningPlan(minutes: 15, zones: 4...5, style: .intervals, workSeconds: 60, restSeconds: 60)
        #expect(self.draft(rounds, "stairmaster-intervals").value(.amount) == 7)
    }

    @Test func aPieceWithNothingToMeasureHasOnlyItsTime() {
        var plain = Self.exercise(Self.stairs)
        plain.conditioning?.progression = nil
        let plan = ConditioningPlan(minutes: 12, zones: 2...2, style: .steady)
        var draft = CardioDraft(setID: UUID(), plan: plan, exercise: plain, distance: .km)
        draft.finish(now: Self.start)
        #expect(draft.fields == [.minutes] && draft.target == nil && !draft.needsNumbers)
        draft.step(.amount, by: 1)
        let took = draft.type("8", .intensity)
        #expect(!took && draft.value(.intensity) == nil && draft.value(.amount) == nil)
        #expect(rated(draft, .red).logged?.result == CardioResult(rating: .red))
    }

    /// An easy week's intervals on a machine with no steady piece are done steady. Numbers given for that would be read as
    /// the intervals', so it asks for none.
    @Test func anEasyIntervalPieceLeavesTheProgressionAlone() throws {
        let planning = CardioPlanningTests()
        let id = CardioPlanningTests.intervals
        let m = planning.block(id)
        let before = [planning.log(id, 10, 6, minutes: 12, asked: numbers(10, 6))]
        func asks(_ logs: [ConditioningLog], on day: Day) throws -> PlannedItem {
            try planning.cardio(planning.plan(m, on: day, planning.context(cardio: logs, avoid: [CardioPlanningTests.stairs])))
        }
        let usual = try #require(asks(before, on: Fixture.start).conditioning?.target)
        #expect(usual.kind == .progress)

        let easy = try asks(before, on: planning.deload(m))
        #expect(easy.exerciseID == id && easy.conditioning?.style == .steady && easy.conditioning?.target == nil)
        var live = DockSupport.session([easy])
        var draft = try CardioDraft(
            setID: live.items[0].sets[0].id, plan: #require(easy.conditioning), exercise: Self.exercise(id), distance: .km)
        draft.start(now: Self.start)
        draft.finish(now: Self.start.addingTimeInterval(600))
        #expect(draft.fields == [.minutes])
        draft.step(.intensity, by: 1)
        draft.step(.amount, by: 1)
        let logged = try #require(rated(draft, .green).logged)
        live.logConditioning(
            item: 0, minutes: logged.minutes, averageHeartRate: nil, zoneMinutes: [:], result: logged.result, now: logged.to)
        // Nor can a correction give it any.
        #expect(live.canCorrectConditioning(item: 0))
        live.correctConditioning(item: 0, minutes: 12, result: CardioResult(numbers: numbers(3, 2), setting: 2, rating: .orange, seconds: 720))
        let log = try #require(live.items[0].conditioning)
        #expect(log.numbers == nil && log.setting == nil && log.rating == .orange && log.minutes == 12)
        #expect(CardioDraft.correcting(live.items[0], exercise: Self.exercise(id), distance: .km)?.fields == [.minutes])

        #expect(try asks(before + [log], on: Fixture.start.adding(weeks: 6)).conditioning?.target == usual)
    }

    // MARK: Putting a finished piece right

    /// A squat, the climb and a curl, with the climb logged as asked and the rest after the curl's first set running.
    func afterTheClimb() throws -> LiveSession {
        var piece = DockSupport.item(Self.stairs, [DockSupport.set(.working, nil, 1)], block: .conditioning)
        piece.role = .conditioning
        piece.conditioning = Self.climb
        var live = DockSupport.session([piece, DockSupport.pulldown()])
        live.logConditioning(
            item: 0, minutes: 15, averageHeartRate: 131, zoneMinutes: [2: 12, 3: 3],
            result: CardioResult(numbers: numbers(8, 120), rating: .orange, seconds: 900), now: Self.start.addingTimeInterval(900))
        live.log(
            item: 1, set: 0, reps: 12, loadKg: 60, rating: .green, environment: DockSupport.environment, now: Self.start.addingTimeInterval(1000))
        return live
    }

    @Test func aFinishedPieceCanBeCorrected() throws {
        var live = try afterTheClimb()
        #expect(live.canCorrectConditioning(item: 0))
        var draft = try #require(CardioDraft.correcting(live.items[0], exercise: Self.exercise(Self.stairs), distance: .km))
        #expect(draft.stage == .confirming && draft.rated == .orange && draft.setID == live.items[0].sets[0].id)
        #expect(draft.fields.map(draft.number) == ["8", "120", "15"])

        // "Didn't finish" with the numbers as they were: they're on the screen to change, so it doesn't ask.
        #expect(rated(draft, .red).logged?.result.numbers == numbers(8, 120))
        let took = draft.type("100", .amount)
        #expect(took)
        let logged = try #require(rated(draft, .red).logged)
        live.correctConditioning(item: 0, minutes: logged.minutes, result: logged.result, now: Self.start.addingTimeInterval(1100))

        let log = try #require(live.items[0].conditioning)
        #expect(log.numbers == numbers(8, 100) && log.rating == .red && log.minutes == 15 && log.seconds == 900)
        #expect(log.asked == numbers(8, 120) && log.counts == true)
        let record = live.record(feedback: nil, now: Self.start.addingTimeInterval(2000), timeZone: .current)
        #expect(record.conditioning == [log])
        // The same again, where the piece as first logged would have asked for 130.
        let next = CardioProgression.plan(
            for: Self.exercise(Self.stairs), slice: 20, window: 10...20, easy: false, logs: record.conditioning, distance: .km)
        #expect(next.target?.numbers == numbers(8, 120))
    }

    @Test func correctingTouchesNothingElse() throws {
        let before = try afterTheClimb()
        var live = before
        let now = Self.start.addingTimeInterval(1010)
        live.correctConditioning(
            item: 0, minutes: 12, result: CardioResult(numbers: numbers(7, 90), setting: nil, rating: .green, seconds: 725), now: now)
        #expect(live.items[0].conditioning != before.items[0].conditioning)
        #expect(live.items[0].conditioning?.averageHeartRate == 131 && live.items[0].conditioning?.zoneMinutes == [2: 12, 3: 3])
        #expect(live.items[0].sets[0].logged?.date == before.items[0].sets[0].logged?.date && live.items[0].sets[0].logged?.seconds == 720)
        #expect(live.rest != nil && live.rest == before.rest && live.message == before.message && live.undo == before.undo)
        #expect(live.undoableSet?.item == 1)
        #expect(live.current?.item == before.current?.item && live.items[1] == before.items[1])
        #expect(live.updatedAt == now)
    }

    @Test func onlyALoggedCardioPieceIsCorrected() throws {
        let logged = try afterTheClimb()
        #expect(!logged.canCorrectConditioning(item: 1) && !logged.canCorrectConditioning(item: 7))
        var open = DockSupport.session([logged.items[0].plan])
        for skipped in [false, true] {
            if skipped { open.skip(item: 0, now: Self.start) }
            let before = open
            #expect(!open.canCorrectConditioning(item: 0))
            #expect(CardioDraft.correcting(open.items[0], exercise: Self.exercise(Self.stairs), distance: .km) == nil)
            open.correctConditioning(item: 0, minutes: 10, result: CardioResult(rating: .green), now: Self.start.addingTimeInterval(5))
            #expect(open == before)
        }
        // Marked done without numbers: they can be added.
        open = DockSupport.session([logged.items[0].plan])
        open.logConditioning(item: 0, minutes: 15, averageHeartRate: nil, zoneMinutes: [:], now: Self.start)
        let draft = try #require(CardioDraft.correcting(open.items[0], exercise: Self.exercise(Self.stairs), distance: .km))
        #expect(draft.needsNumbers && draft.rated == nil && draft.value(.minutes) == 15)
    }

    /// From a Watch that only sends the minutes: read off the machine's screen and put in on the phone after.
    @Test func numbersAddedToAWatchsLogMoveTheTarget() throws {
        let piece = try afterTheClimb().items[0].plan
        var live = DockSupport.session([piece])
        live.apply(
            .logConditioning(item: live.items[0].id, minutes: 15, averageHeartRate: 131, zoneMinutes: [2: 15]), environment: DockSupport.environment,
            now: Self.start.addingTimeInterval(900))
        func next() throws -> CardioTarget? {
            CardioProgression.plan(
                for: Self.exercise(Self.stairs), slice: 20, window: 10...20, easy: false, logs: [try #require(live.items[0].conditioning)],
                distance: .km
            ).target
        }
        #expect(try next()?.kind == .baseline)

        var draft = try #require(CardioDraft.correcting(live.items[0], exercise: Self.exercise(Self.stairs), distance: .km))
        let took = [draft.type("8", .intensity), draft.type("120", .amount)]
        let logged = try #require(rated(draft, .orange).logged)
        live.correctConditioning(item: 0, minutes: logged.minutes, result: logged.result, now: Self.start.addingTimeInterval(1000))
        let log = try #require(live.items[0].conditioning)
        #expect(took == [true, true] && log.numbers == numbers(8, 120) && log.rating == .orange && log.minutes == 15)
        #expect(log.asked == numbers(8, 120) && log.counts == true && log.averageHeartRate == 131)
        #expect(try next()?.kind == .progress && next()?.numbers == numbers(8, 130))
    }
}
