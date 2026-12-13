import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the dock says and starts from: the starting load, last time, the header, the next set and the
/// set just logged, the mobility question and the rest still running.
@Suite("The dock's facts")
struct DockFactsTests {
    let bench = Fixture.catalog.resolve("barbell-bench-press")
    let benchSteps = DockSupport.increments("barbell-bench-press")
    let profile = Fixture.profile()

    func benchItem(sets: [SetPrescription]) -> LiveItem {
        LiveItem(plan: DockSupport.item("barbell-bench-press", sets, block: .main))
    }

    func startingLoad(
        _ item: LiveItem, at index: Int, exercise: Exercise? = nil, last: Double? = nil, profile: SharedProfile? = nil, unit: WeightUnit = .kg
    ) -> Double {
        let exercise = exercise ?? bench
        let gym = Gym.preset(.fullGym, unit: unit)
        return StartingLoad.forSet(
            item.sets[index], at: index, of: item, exercise: exercise, increments: gym.increments(for: exercise), lastLoadKg: last,
            bodyweightKg: 80, profile: profile, gymUnit: unit)
    }

    // MARK: The starting load

    @Test func theStartingLoadOrder() {
        var item = benchItem(sets: [DockSupport.set(.working, nil, 8), DockSupport.set(.working, nil, 8)])
        // Prescribed first.
        item.sets[1].prescription.loadKg = 42.5
        #expect(startingLoad(item, at: 1, last: 60, profile: profile) == 42.5)
        item.sets[1].prescription.loadKg = nil
        // Then this session's own earlier set of this exercise, not one from before a swap.
        item.sets[0].logged = LoggedSet(exerciseID: bench.id, loadKg: 55, reps: 8, rating: .orange)
        #expect(startingLoad(item, at: 1, last: 60, profile: profile) == 55)
        item.sets[0].logged = LoggedSet(exerciseID: "some-other-exercise", loadKg: 155, reps: 8, rating: .orange)
        // Then the history's last.
        #expect(startingLoad(item, at: 1, last: 60, profile: profile) == 60)
        // Then a guess, rounded down to the gym's steps.
        let guess = startingLoad(item, at: 1, profile: profile)
        #expect(guess > 0 && benchSteps.round(guess, down: true) == guess)
    }

    @Test func theBasisDefaultComesLast() {
        func load(_ id: String, unit: WeightUnit = .kg) -> Double {
            let exercise = Fixture.catalog.resolve(id)
            let item = LiveItem(plan: DockSupport.item(id, [DockSupport.set(.working, nil, 8)], block: .main))
            return startingLoad(item, at: 0, exercise: exercise, unit: unit)
        }
        let gym = DockSupport.gym
        // Bodyweight-plus and assisted start at none.
        #expect(load("pull-up") == 0)
        // Per hand: 8 kg, or 8.5 lb in pounds, on the gym's steps.
        let dumbbell = Fixture.catalog.resolve("db-curl")
        #expect(load("db-curl") == gym.increments(for: dumbbell).round(8, down: false))
        let pounds = Gym.preset(.fullGym, unit: .lb)
        #expect(load("db-curl", unit: .lb) == pounds.increments(for: dumbbell).round(8.5, down: false))
        // A bar: one and a half bars; other loaded work 20 kg.
        let bar = gym.increments(for: bench)
        #expect(load("barbell-bench-press") == bar.round(bar.gym.unit.toKilograms(bar.gym.barWeight) * 1.5, down: false))
        let press = Fixture.catalog.resolve("leg-extension")
        #expect(load("leg-extension") == gym.increments(for: press).round(20, down: false))
    }

    // MARK: Last time

    func history(_ days: [(Day, Double)]) -> [LoggedSet] {
        days.map { day, kg in
            LoggedSet(
                exerciseID: "barbell-bench-press", date: day.date(timeZone: TimeZone(identifier: "UTC")!).addingTimeInterval(12 * 3600),
                kind: .working, loadKg: kg, reps: 8,
                rating: .orange)
        }
    }

    @Test func lastTimeIsTheSameSetBeforeToday() throws {
        let today = Fixture.start
        let sets = history([(today.adding(days: -9), 40), (today.adding(days: -7), 50), (today.adding(days: -7), 52), (today, 99)])
        let utc = try #require(TimeZone(identifier: "UTC"))
        #expect(LastTime.set(sets, setNumber: 1, today: today, timeZone: utc)?.loadKg == 50)
        #expect(LastTime.set(sets, setNumber: 2, today: today, timeZone: utc)?.loadKg == 52)
        // More sets than last time had: its last.
        #expect(LastTime.set(sets, setNumber: 9, today: today, timeZone: utc)?.loadKg == 52)
        #expect(LastTime.set([], setNumber: 1, today: today, timeZone: utc) == nil)
    }

    @Test func lastTimeReadsTheDayBoundaryInTheZoneGiven() throws {
        // A set at 20:00 UTC is already the next day in Tokyo: the same instant, a different session day.
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let utc = try #require(TimeZone(identifier: "UTC"))
        let instant = Day(year: 2026, month: 10, day: 10).date(timeZone: utc).addingTimeInterval(20 * 3600)
        let set = LoggedSet(exerciseID: "barbell-bench-press", date: instant, kind: .working, loadKg: 70, reps: 8, rating: .orange)
        let tokyoDay = Day(instant, timeZone: tokyo)
        #expect(tokyoDay == Day(year: 2026, month: 10, day: 11))
        // Today is the 11th: in UTC the set is yesterday's; in Tokyo it's today's, so it isn't last time.
        let today = Day(year: 2026, month: 10, day: 11)
        #expect(LastTime.set([set], setNumber: 1, today: today, timeZone: utc)?.loadKg == 70)
        #expect(LastTime.set([set], setNumber: 1, today: today, timeZone: tokyo) == nil)
    }

    // MARK: The header

    func headerItem() -> LiveItem {
        let drops = [SetPart(loadKg: 35, reps: 8)]
        return LiveItem(
            plan: DockSupport.item(
                "barbell-bench-press",
                [
                    DockSupport.set(.warmup, 20, 8), DockSupport.set(.warmup, 40, 5), DockSupport.set(.working, 60, 8),
                    DockSupport.set(.working, 60, 8, style: .dropSet, parts: drops),
                    SetPrescription(kind: .repOut, loadKg: 60, targetReps: 8, targetRIR: 0, stopAtFormBreakdown: true),
                    SetPrescription(kind: .findingWeight, loadKg: nil, targetReps: 7, targetRIR: 3),
                    SetPrescription(kind: .findingWeight, loadKg: 50, targetReps: 7, targetRIR: 3),
                ], block: .main))
    }

    func header(_ index: Int, load: Double = 60, last: LoggedSet? = nil) -> LoggerHeader {
        LoggerHeader.of(
            headerItem(), set: index, exercise: bench, draftLoadKg: load, increments: benchSteps, lastTime: { _ in last })
    }

    @Test func aWarmupIsNumberedAmongWarmupsAndHasNoLastTime() {
        let last = LoggedSet(exerciseID: bench.id, loadKg: 60, reps: 8)
        let first = header(1, last: last)
        #expect(first.label == .warmup(number: 2, count: 2))
        #expect(first.lastTime == nil)
    }

    @Test func theWorkLabels() {
        let last = LoggedSet(exerciseID: bench.id, loadKg: 60, reps: 8)
        #expect(header(2, last: last).label == .work(number: 1, count: 5, style: nil))
        #expect(header(3, last: last).label == .work(number: 2, count: 5, style: .dropSet))
        #expect(header(2, last: last).lastTime == last)
        #expect(header(4).label == .repOut(stopAtFormBreakdown: true))
        #expect(header(5).label == .pickWeight(reps: 7))
        #expect(header(6).label == .findingWeight(number: 5, count: 5))
    }

    @Test func aWarmupCountsFromTheWarmupsAndAWorkSetFromTheWork() {
        // The first of two warm-ups.
        #expect(header(0).label == .warmup(number: 1, count: 2))
    }

    @Test func aPlatePairedLiftHasPlatesAtTheDraftsLoad() {
        #expect(header(2, load: 100).platesPerSide == benchSteps.platesPerSide(100))
        #expect(header(2, load: 100).platesPerSide?.isEmpty == false)
        // Not for a machine.
        let curl = Fixture.catalog.resolve("seated-leg-curl")
        let item = LiveItem(plan: DockSupport.item("seated-leg-curl", [DockSupport.set(.working, 45, 12)]))
        let machine = LoggerHeader.of(
            item, set: 0, exercise: curl, draftLoadKg: 45, increments: DockSupport.increments("seated-leg-curl"), lastTime: { _ in nil })
        #expect(machine.platesPerSide == nil)
    }

    // MARK: The next set and the set just logged

    func resting() -> (LiveSession, RestState) {
        var live = DockSupport.session([DockSupport.curl(), DockSupport.pulldown()])
        live.log(item: 0, set: 0, reps: 10, loadKg: 25, rating: nil, environment: DockSupport.environment, now: DockSupport.at(60))
        return (live, live.rest!)
    }

    @Test func theNextSetNamesAnotherExerciseOnly() throws {
        var (live, rest) = resting()
        let steps = { (exercise: Exercise) in DockSupport.gym.increments(for: exercise) }
        let next = try #require(NextSetFacts.after(rest, in: live, catalog: Fixture.catalog, increments: steps))
        #expect(!next.otherExercise && next.exerciseID == "seated-leg-curl")
        // Once the curl is done the pulldown is next, another exercise.
        live.log(item: 0, set: 1, reps: 12, loadKg: 45, rating: .orange, environment: DockSupport.environment, now: DockSupport.at(180))
        live.log(item: 0, set: 2, reps: 12, loadKg: 45, rating: .orange, environment: DockSupport.environment, now: DockSupport.at(300))
        rest = try #require(live.rest)
        let other = try #require(NextSetFacts.after(rest, in: live, catalog: Fixture.catalog, increments: steps))
        #expect(other.otherExercise && other.exerciseID == "lat-pulldown")
    }

    @Test func theNextSetIsItsFirstSetAlone() throws {
        var (live, _) = resting()
        live.log(item: 0, set: 1, reps: 12, loadKg: 45, rating: .orange, environment: DockSupport.environment, now: DockSupport.at(180))
        let rest = try #require(live.rest)
        let next = try #require(
            NextSetFacts.after(rest, in: live, catalog: Fixture.catalog, increments: { DockSupport.gym.increments(for: $0) }))
        // The drop set is one set in the count and the target is its first set's numbers.
        #expect(next.style == .dropSet && !next.warmup && !next.repOut)
        #expect(next.number == 2 && next.count == 2)
        let planned = live.items[0].sets[2].prescription
        try #require(planned.parts?.isEmpty == false)
        #expect(next.target.parts == nil)
        #expect(next.target.loadKg == planned.loadKg && next.target.targetReps == planned.targetReps && next.target.style == .dropSet)
        #expect(next.platesPerSide == nil && next.barWeight == nil)
        #expect(next.plateUnit == .kg)
    }

    @Test func aWarmupAndAPlateLiftCarryTheirPlates() throws {
        var live = DockSupport.session([
            DockSupport.item("barbell-bench-press", [DockSupport.set(.working, 80, 8), DockSupport.set(.warmup, 100, 5)], block: .main)
        ])
        live.log(item: 0, set: 0, reps: 8, loadKg: 80, rating: .orange, environment: DockSupport.environment, now: DockSupport.at(60))
        let rest = try #require(live.rest)
        let next = try #require(
            NextSetFacts.after(rest, in: live, catalog: Fixture.catalog, increments: { DockSupport.gym.increments(for: $0) }))
        #expect(next.warmup)
        #expect(next.platesPerSide == benchSteps.platesPerSide(100))
        #expect(next.barWeight == benchSteps.gym.unit.fromKilograms(benchSteps.barKg))
    }

    @Test func justLoggedCountsWorkSets() throws {
        var live = DockSupport.session([DockSupport.curl()])
        live.log(item: 0, set: 0, reps: 10, loadKg: 25, rating: nil, environment: DockSupport.environment, now: DockSupport.at(60))
        let warmup = try #require(JustLoggedFacts.of(item: 0, set: 0, in: live))
        #expect(warmup.warmup && warmup.undoable)
        live.log(item: 0, set: 1, reps: 12, loadKg: 45, rating: .orange, environment: DockSupport.environment, now: DockSupport.at(180))
        let first = try #require(JustLoggedFacts.of(item: 0, set: 1, in: live))
        #expect(!first.warmup && first.number == 1 && first.rating == .orange && first.undoable)
        // Only the last is undoable.
        #expect(try #require(JustLoggedFacts.of(item: 0, set: 0, in: live)).undoable == false)
        #expect(JustLoggedFacts.of(item: 0, set: 2, in: live) == nil)
        #expect(JustLoggedFacts.undoable(in: live) == first)
        #expect(JustLoggedFacts.after(try #require(live.rest), in: live) == first)
    }

    @Test func aRepOutSaysItsReps() throws {
        var live = DockSupport.session([
            DockSupport.item(
                "barbell-bench-press", [DockSupport.set(.working, 80, 8), SetPrescription(kind: .repOut, loadKg: 80, targetReps: 8, targetRIR: 0)],
                block: .main)
        ])
        live.log(item: 0, set: 0, reps: 8, loadKg: 80, rating: .orange, environment: DockSupport.environment, now: DockSupport.at(60))
        live.log(item: 0, set: 1, reps: 11, loadKg: 80, rating: nil, environment: DockSupport.environment, now: DockSupport.at(180))
        let facts = try #require(JustLoggedFacts.of(item: 0, set: 1, in: live))
        #expect(facts.number == 2 && facts.rating == nil && facts.repOutReps == 11)
    }

    @Test func setChips() {
        func chip(_ set: SetPrescription) -> SetChip? { SetChip.of(set) }
        #expect(chip(DockSupport.set(.working, 45, 12, style: .dropSet)) == .style(.dropSet))
        #expect(chip(SetPrescription(kind: .repOut, loadKg: 60, targetReps: 8, targetRIR: 0, stopAtFormBreakdown: true)) == .toFormBreakdown)
        #expect(chip(SetPrescription(kind: .repOut, loadKg: 60, targetReps: 8, targetRIR: 0)) == .asManyAsYouCan)
        #expect(chip(SetPrescription(kind: .findingWeight, loadKg: nil, targetReps: 7, targetRIR: 3)) == .findWeight)
        #expect(chip(SetPrescription(kind: .deload, loadKg: 40, targetReps: 8, targetRIR: 4)) == .easy)
        #expect(chip(DockSupport.set(.working, 45, 12)) == nil)
        #expect(SetKind.working.isRated && !SetKind.warmup.isRated && !SetKind.repOut.isRated)
    }

    // MARK: Mobility

    /// A bench press and then mobility, with 45 minutes set aside; the bench skipped `minutes` in.
    func atMobility(reachedAfter minutes: Double) -> LiveSession {
        let mobility = PlannedItem(
            slotID: UUID(), block: .cooldown, exerciseID: "couch-stretch", role: .mobility,
            sets: [DockSupport.set(.working, nil, 1), DockSupport.set(.working, nil, 1)], repRange: RepRange(1, 1),
            rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false), seconds: 60)
        var live = DockSupport.session([DockSupport.item("barbell-bench-press", [DockSupport.set(.working, 80, 8)], block: .main), mobility])
        live.plan.minutesBudget = 45
        live.skip(item: 0, now: live.startedAt + minutes * 60)
        return live
    }

    @Test func mobilityIsAskedOnlyWhenReachedLate() {
        var question = MobilityQuestion()
        let early = atMobility(reachedAfter: 1)
        question.note(early)
        #expect(question.reached[early.id] == early.startedAt + 60)
        #expect(!question.asks(early))
        // The hour passing afterwards, with the session still at mobility, doesn't turn it into a question.
        var later = early
        later.updatedAt = early.startedAt + 3000 * 60
        question.note(later)
        #expect(question.reached[early.id] == early.startedAt + 60)
        #expect(!question.asks(later))
        #expect(question.text(later, now: later.updatedAt) == nil)

        var late = MobilityQuestion()
        let session = atMobility(reachedAfter: 45)
        late.note(session)
        #expect(late.asks(session))
        let now = session.startedAt + 47 * 60
        #expect(late.text(session, now: now) == session.mobilityPromptText(now: now))
    }

    @Test func doItStopsTheQuestion() {
        var question = MobilityQuestion()
        let session = atMobility(reachedAfter: 45)
        question.note(session)
        #expect(question.asks(session))
        question.accept(session)
        #expect(!question.asks(session))
        #expect(question.text(session, now: session.startedAt + 3000) == nil)
        // Another session isn't answered by it.
        var other = MobilityQuestion()
        other.accept(nil)
        #expect(other == MobilityQuestion())
    }

    @Test func skippingMobilityForgetsTheArrival() {
        var question = MobilityQuestion()
        var session = atMobility(reachedAfter: 45)
        question.note(session)
        #expect(!question.reached.isEmpty)
        session.skipMobility(now: session.startedAt + 46 * 60)
        question.note(session)
        #expect(question.reached.isEmpty)
        #expect(!question.asks(session))
        question.note(nil)
        #expect(question == MobilityQuestion())
    }

    // MARK: The rest

    @Test func activeRestEndsWithItsTime() throws {
        let (live, rest) = resting()
        #expect(live.activeRest(now: rest.endsAt.addingTimeInterval(-1)) == rest)
        #expect(live.activeRest(now: rest.endsAt) == nil)
        #expect(DockSupport.session([DockSupport.curl()]).activeRest(now: DockSupport.start) == nil)
    }
}
