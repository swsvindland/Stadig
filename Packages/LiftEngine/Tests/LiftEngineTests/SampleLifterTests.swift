import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("The sample lifter")
struct SampleLifterTests {
    let environment = DockSupport.environment
    let now = DockSupport.at(0)

    static let utc = TimeZone(identifier: "UTC")!

    @Test func theTrialSessionsDayIsReadInTheZoneGiven() throws {
        // 2026-10-19 23:30 UTC is already the 20th in Kiritimati (UTC+14) and still the 19th in Pago Pago (UTC-11).
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.utc
        let night = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 19, hour: 23, minute: 30)))
        var live = plan()
        live.startedAt = night
        let kiritimati = try #require(TimeZone(identifier: "Pacific/Kiritimati"))
        let pago = try #require(TimeZone(identifier: "Pacific/Pago_Pago"))
        let east = SampleLifter.trialRecord(live, end: night.addingTimeInterval(3600), timeZone: kiritimati)
        let west = SampleLifter.trialRecord(live, end: night.addingTimeInterval(3600), timeZone: pago)
        #expect(east.timeZoneID == "Pacific/Kiritimati" && west.timeZoneID == "Pacific/Pago_Pago")
        #expect(east.day == Day(night, timeZone: kiritimati))
        #expect(west.day == Day(night, timeZone: pago))
        #expect(east.day == Day(year: 2026, month: 10, day: 20) && west.day == Day(year: 2026, month: 10, day: 19))
    }

    func plan() -> LiveSession {
        let lift = DockSupport.item(
            "barbell-bench-press", [DockSupport.set(.warmup, 40, 8), DockSupport.set(.working, nil, 8), DockSupport.set(.working, nil, 8)],
            block: .main)
        return DockSupport.session([DockSupport.curl(), lift, DockSupport.pulldown()])
    }

    func load(_ set: LiveSet, _ index: Int, _ item: LiveItem, _ exercise: Exercise) -> Double { 20 }

    func advanced(_ point: SampleLifter.Point, from live: LiveSession? = nil) -> LiveSession {
        var live = live ?? plan()
        SampleLifter.advance(
            &live, to: point, environment: environment, catalog: Fixture.catalog, startingLoad: load, now: now.addingTimeInterval(100))
        return live
    }

    @Test func theSampleLifterIsTheSameEveryRun() {
        let a0 = plan()
        var a = a0
        var b = a0
        let first = SampleLifter.perform(&a, growth: 1.02, environment: environment, begin: now)
        let second = SampleLifter.perform(&b, growth: 1.02, environment: environment, begin: now)
        #expect(first == second)
        #expect(
            a.items.flatMap(\.loggedSets).map { [$0.loadKg, Double($0.reps)] } == b.items.flatMap(\.loggedSets).map { [$0.loadKg, Double($0.reps)] })
        #expect(a.items.flatMap(\.loggedSets).map(\.date) == b.items.flatMap(\.loggedSets).map(\.date))
        #expect(a.current == nil, "every set done")
        #expect(a.items.flatMap(\.loggedSets).count >= 7)
        // Growth changes what's lifted.
        var c = a0
        SampleLifter.perform(&c, growth: 1.2, environment: environment, begin: now)
        let bench = { (s: LiveSession) in s.items.first { $0.exerciseID == "barbell-bench-press" }!.loggedSets.last!.loadKg }
        #expect(bench(c) > bench(a))
    }

    /// Four weeks of the sample: each cardio piece planned from the ones before, done as asked and logged with its numbers.
    @Test func theSampleLiftersCardioProgresses() throws {
        let gym = Gym.preset(.fullGym, unit: .kg)
        let profile = Fixture.profile()
        let mesocycle = ProgramGenerator.generate(Fixture.input(profile))
        var sessions: [SessionRecord] = []
        for day in (0..<28).map({ mesocycle.block.start.adding(days: $0) }) where profile.schedule.trainingDays.contains(day.weekday) {
            let state = LiftState(
                profile: profile, settings: LiftSettings(), gym: gym, catalog: Fixture.catalog, sessions: sessions, mesocycles: [mesocycle],
                bodyweightKg: 82, today: day)
            let analysis = Analyst.analyse(state)
            let next = try #require(analysis.next)
            var context = PlanningContext(
                catalog: Fixture.catalog, gym: gym, profile: profile, settings: LiftSettings(), trust: analysis.trust, phase: analysis.phase,
                life: analysis.life, history: analysis.history, bodyweightKg: 82, enduranceScore: nil, sessionIndexInWeek: next.doneThisWeek)
            context.cardio = analysis.cardio
            let begin = day.date().addingTimeInterval(17.5 * 3600)
            var live = LiveSession(plan: SessionPlanner.plan(next.day, of: mesocycle, on: day, context: context), device: "Test", now: begin)
            SampleLifter.perform(&live, growth: SampleLifter.growth(after: sessions.count), environment: environment, begin: begin)
            sessions.append(live.record(feedback: nil, now: begin.addingTimeInterval(3600)))
        }
        let pieces = sessions.flatMap(\.conditioning).filter { $0.exerciseID == "stairmaster-zone-2" }
        #expect(pieces.count >= 8 && pieces.allSatisfy { $0.numbers != nil && $0.rating == .orange && $0.seconds == $0.minutes * 60 })
        let first = try #require(pieces.first)
        let last = try #require(pieces.last)
        #expect(first.asked == nil && first.counts == true && first.numbers?.intensity == 6)
        #expect(last.asked == last.numbers && (last.numbers?.intensity ?? 0) > 6, "\(pieces.compactMap(\.numbers))")
        #expect(pieces.dropFirst().filter { $0.counts == true }.allSatisfy { $0.asked == $0.numbers })
    }

    @Test func truthAndGrowth() {
        #expect(SampleLifter.truth["barbell-bench-press"] == 92)
        #expect(SampleLifter.truth.count == 7)
        #expect(SampleLifter.growth(after: 0) == 1)
        #expect(abs(SampleLifter.growth(after: 10) - 1.04) < 1e-12)
    }

    @Test func liftIsTheFirstMainLift() throws {
        let live = advanced(.lift)
        let current = try #require(live.current)
        #expect(live.items[current.item].plan.block == .main)
        #expect(live.items[current.item].sets[current.set].prescription.kind == .warmup)
        #expect(live.items[0].isDone, "the curl before it was skipped")
    }

    @Test func setStopsAtTheFirstWorkSet() throws {
        let live = advanced(.set)
        let current = try #require(live.current)
        #expect(live.items[current.item].plan.block == .main)
        #expect(live.items[current.item].sets[current.set].prescription.kind == .working)
        #expect(current.set == 1)
        #expect(live.items[current.item].loggedSets.count == 1, "the warm-up was logged")
        #expect(live.rest == nil)
    }

    @Test func restIsTheRestAfterIt() throws {
        let live = advanced(.rest)
        let at = now.addingTimeInterval(100)
        #expect(live.activeRest(now: at) != nil)
        let item = try #require(live.items.first { $0.exerciseID == "barbell-bench-press" })
        #expect(item.loggedSets.filter { $0.kind == .working }.count == 1)
        #expect(item.loggedSets.last?.rating == .orange)
        // The set just logged is the latest by date, as it's what the rest panel names.
        let dates = live.items.flatMap(\.loggedSets).map(\.date)
        #expect(dates.max() == item.loggedSets.last?.date)
        #expect(Set(dates).count == dates.count)
    }

    @Test func fastIsPastTheWorkAtTheFirstFastSet() throws {
        var session = plan()
        let index = try #require(session.items.firstIndex { $0.exerciseID == "barbell-bench-press" })
        let count = session.items[index].sets.count
        session.items[index].sets.append(LiveSet(prescription: SetPrescription(kind: .fast, loadKg: 60, targetReps: 3, targetRIR: 5)))
        let live = advanced(.fast, from: session)
        let current = try #require(live.current)
        #expect(current.item == index && current.set == count && live.rest == nil)
        #expect(live.items[index].loggedSets.count == count && live.items[index].loggedSets.last?.rating == .green)
        // A lift without any stops where `set` does.
        #expect(advanced(.fast).current?.set == advanced(.set).current?.set)
    }

    @Test func restLogsTheStartingLoadOfASetWithNoWeightYet() throws {
        // A fresh assessment's work sets have no load until the person finds one; the set the sample logs takes the starting load
        // (20 here), as the styled path does, rather than a nil that every screen reads as 0.
        let live = advanced(.rest)
        let item = try #require(live.items.first { $0.exerciseID == "barbell-bench-press" })
        let logged = try #require(item.loggedSets.last { $0.kind == .working })
        #expect(logged.loadKg == 20)
        #expect(item.loggedSets.first { $0.kind == .warmup }?.loadKg == 40, "the warm-up keeps its own weight")
    }

    @Test func mobilityIsAskedAt0055() throws {
        let cooldown = DockSupport.item("90-90-hip-switch", [DockSupport.set(.working, nil, 8)], block: .cooldown)
        var live = DockSupport.session([DockSupport.curl(), cooldown])
        live.plan.minutesBudget = 55
        let at = now.addingTimeInterval(3 * 3600)
        SampleLifter.advance(&live, to: .mobility, environment: environment, catalog: Fixture.catalog, startingLoad: load, now: at)
        #expect(live.startedAt == at.addingTimeInterval(-55 * 60))
        let current = try #require(live.current)
        #expect(live.items[current.item].plan.block == .cooldown)
        var question = MobilityQuestion()
        question.note(live)
        #expect(question.asks(live), "55 minutes in, with drills still to do, is past a 55 minute budget")
        // A person who set aside two hours isn't asked at 0:55.
        var roomy = live
        roomy.plan.minutesBudget = 120
        var roomyQuestion = MobilityQuestion()
        roomyQuestion.note(roomy)
        #expect(!roomyQuestion.asks(roomy))
    }

    @Test func aDropSetIsInFront() throws {
        let live = advanced(.dropSet)
        let current = try #require(live.current)
        #expect(live.items[current.item].sets[current.set].prescription.style == .dropSet)
        #expect(
            live.items[current.item].exerciseID == "seated-leg-curl"
                || SetStyles.style(for: Fixture.catalog.resolve(live.items[current.item].exerciseID)) == .dropSet)
        // A plan whose last accessory takes neither style is swapped for the stand-in.
        let row = DockSupport.item("barbell-row", [DockSupport.set(.working, 60, 8), DockSupport.set(.working, 60, 8)])
        let swapped = advanced(.dropSet, from: DockSupport.session([row]))
        let at = try #require(swapped.current)
        #expect(swapped.items[at.item].exerciseID == "seated-leg-curl")
        #expect(swapped.items[at.item].sets[at.set].prescription.style == .dropSet)
        #expect(swapped.items[at.item].sets[at.set].prescription.parts?.isEmpty == false)
    }

    @Test func restPauseSwapsToAPulldown() throws {
        let row = DockSupport.item("barbell-row", [DockSupport.set(.working, 60, 8), DockSupport.set(.working, 60, 8)])
        let live = advanced(.restPause, from: DockSupport.session([row]))
        let at = try #require(live.current)
        #expect(live.items[at.item].exerciseID == "lat-pulldown")
        #expect(live.items[at.item].sets[at.set].prescription.style == .restPause)
    }

    @Test func aStandInWithNoLoadGetsTheStartingLoadAsked() throws {
        let row = DockSupport.item("barbell-row", [DockSupport.set(.working, nil, 8), DockSupport.set(.working, nil, 8)])
        let live = advanced(.dropSet, from: DockSupport.session([row]))
        let at = try #require(live.current)
        #expect(live.items[at.item].sets[at.set].prescription.loadKg == 20)
    }

    @Test func heatSkipsToTheSauna() throws {
        let sauna = DockSupport.item("sauna", [DockSupport.set(.working, nil, 1)], block: .recovery)
        let live = advanced(.heat, from: DockSupport.session([DockSupport.curl(), sauna]))
        let current = try #require(live.current)
        #expect(live.items[current.item].plan.block == .recovery)
        #expect(live.items[0].isDone)
    }

    /// The session in front of its cardio: with the target it came with, or as the first time on the machine.
    @Test func cardioSkipsToTheMachine() throws {
        let before = ConditioningLog(
            exerciseID: CardioPlanningTests.stairs, minutes: 15, zone: 2, numbers: CardioNumbers(intensity: 8, amount: 110), rating: .orange,
            seconds: 900, counts: true)
        let planning = CardioPlanningTests()
        let started = LiveSession(plan: planning.plan(planning.block(), planning.context(cardio: [before])), device: "test", now: now)
        let asked = try #require(started.items.compactMap(\.plan.conditioning?.target).first)
        #expect(asked.kind == .progress)
        for point in [SampleLifter.Point.cardio, .cardioBaseline] {
            let live = advanced(point, from: started)
            let current = try #require(live.current)
            let target = try #require(live.items[current.item].plan.conditioning?.target)
            #expect(target.kind == (point == .cardio ? .progress : .baseline) && target.numbers == (point == .cardio ? asked.numbers : nil))
            #expect(live.items[..<current.item].allSatisfy(\.skipped) && live.rest == nil)
        }
        // A session with none stays as it was.
        let without = plan()
        #expect(advanced(.cardio, from: without) == without && advanced(.cardioBaseline, from: without) == without)
    }

    @Test func summaryIsLeftToDoneToday() {
        let live = plan()
        #expect(advanced(.summary, from: live) == live)
    }

    @Test func everyPointHasItsLaunchName() {
        #expect(
            SampleLifter.Point.allCases.map(\.rawValue) == [
                "lift", "set", "rest", "fast", "mobility", "heat", "summary", "rest-pause", "drop-set", "mobility-test", "mobility-hold",
                "cardio", "cardioBaseline",
            ])
        #expect(SampleLifter.todaysFeedback == SessionFeedback(soreness: 1, jointPain: [], energy: 4))
    }

    @Test func doneTodayEndsNow() throws {
        let gym = Gym.preset(.fullGym, unit: .kg)
        let profile = Fixture.profile()
        let mesocycle = ProgramGenerator.generate(Fixture.input(profile))
        let day = mesocycle.block.start.adding(days: 1)
        let state = LiftState(
            profile: profile, settings: LiftSettings(), gym: gym, catalog: Fixture.catalog, mesocycles: [mesocycle], bodyweightKg: 82,
            today: day)
        let analysis = Analyst.analyse(state)
        let next = try #require(analysis.next)
        let context = PlanningContext(
            catalog: Fixture.catalog, gym: gym, profile: profile, settings: LiftSettings(), trust: analysis.trust, phase: analysis.phase,
            life: analysis.life, history: analysis.history, bodyweightKg: 82, enduranceScore: nil, sessionIndexInWeek: next.doneThisWeek)
        let plan = SessionPlanner.plan(next.day, of: next.mesocycle, on: day, context: context)
        let begun = day.date().addingTimeInterval(9 * 3600)
        let started = LiveSession(plan: plan, device: "Test", now: begun)
        let env = SessionEnvironment(
            catalog: Fixture.catalog, gym: gym, trust: analysis.trust, phase: analysis.phase.effects, bodyweightKg: 82,
            history: analysis.history, enduranceScore: nil, heartRateGuidedRest: false)
        let zones = HeartRateZones.estimated(age: 35, resting: 60)
        let end = begun.addingTimeInterval(5 * 3600)
        let done = SampleLifter.doneToday(
            started, state: state, analysis: analysis, environment: env, zones: zones, sessionsDone: 0, now: end, timeZone: Self.utc)
        #expect(done.current == nil, "every set done")
        let last = try #require(done.items.flatMap(\.loggedSets).map(\.date).max())
        #expect(abs(last.timeIntervalSince(end)) < 1)
        #expect(done.startedAt < end && done.startedAt != begun)
        // The same start gives the same session.
        let again = SampleLifter.doneToday(
            started, state: state, analysis: analysis, environment: env, zones: zones, sessionsDone: 0, now: end, timeZone: Self.utc)
        #expect(again.startedAt == done.startedAt)
        #expect(again.items.flatMap(\.loggedSets).map(\.loadKg) == done.items.flatMap(\.loggedSets).map(\.loadKg))
        // A later now moves the whole session later, by the same length.
        let later = SampleLifter.doneToday(
            started, state: state, analysis: analysis, environment: env, zones: zones, sessionsDone: 0, now: end.addingTimeInterval(600),
            timeZone: Self.utc)
        #expect(later.startedAt.timeIntervalSince(done.startedAt) == 600)
    }
}
