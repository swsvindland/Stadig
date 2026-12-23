import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A session's mobility test: logged, undone, skipped, sent from the Watch, kept with the session and
/// counted in Agility, over one session and over weeks of them.
@Suite("Logging a mobility test")
struct MobilityLoggingTests {
    static let start = SessionOrderTests.t0
    static let zone = TimeZone(identifier: "Europe/Oslo")!
    static let environment = SessionOrderTests.environment

    /// A session with one lift and a mobility block: the test, then a drill.
    static func session(_ test: MobilityTest, day: Day = Day(start, timeZone: zone)) -> LiveSession {
        let none = RestPlan(target: 0, minimum: 0, heartRateGuided: false)
        let hold = test.measure == .seconds ? MobilityTest.longestHold : nil
        let items = [
            PlannedItem(
                slotID: UUID(), block: .main, exerciseID: "barbell-bench-press", role: .main,
                sets: [SetPrescription(kind: .working, loadKg: 60, targetReps: 8, targetRIR: 2)], repRange: RepRange(6, 10), rest: none),
            PlannedItem(
                slotID: UUID(), block: .cooldown, exerciseID: test.exerciseID, role: .mobility,
                sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 10, targetRIR: 5, seconds: hold)], repRange: RepRange(10, 10),
                rest: none, seconds: hold),
            PlannedItem(
                slotID: UUID(), block: .cooldown, exerciseID: "couch-stretch", role: .mobility,
                sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: 45)], repRange: RepRange(1, 1), rest: none,
                seconds: 45),
        ]
        let plan = SessionPlan(
            day: day, title: "Upper A", mesocycleID: UUID(), dayID: UUID(), week: 0, deload: false, checkIn: false, assessment: false,
            minimumEffectiveDose: false, items: items, notes: [], quests: [], minutesBudget: 60)
        return LiveSession(plan: plan, device: "iPhone", now: start)
    }

    static func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    // MARK: One session

    @Test("a result finishes the test and goes with the session, in its day")
    func logs() throws {
        var live = Self.session(.hip9090)
        live.skip(item: 0, now: Self.start)
        #expect(live.current?.item == 1 && live.items[1].mobilityTest == .hip9090 && live.items[2].mobilityTest == nil)
        live.logMobility(item: 1, value: 2, painful: true, now: Self.after(50))
        #expect(live.items[1].isDone && live.current?.item == 2 && live.rest == nil && live.updatedAt == Self.after(50))
        #expect(live.mobilityDone.isEmpty, "a test isn't a drill done")
        #expect(live.loggedMobility && live.mobilityBegun)

        let record = live.record(feedback: nil, now: Self.after(60), timeZone: Self.zone)
        let result = try #require(record.tests.first)
        #expect(record.tests.count == 1 && result.test == .hip9090 && result.value == 2 && result.painful)
        #expect(result.day == record.day && record.mobility.isEmpty)
        #expect(record.hasContent, "a test alone is something to keep")
        #expect(live.record(feedback: nil, now: Self.after(60), timeZone: Self.zone).tests == record.tests, "the same result each time it's recorded")
    }

    @Test("a session planned for an earlier day and done today counts its test today")
    func doneOnALaterDay() throws {
        var live = Self.session(.toeTouch, day: Day(Self.start, timeZone: Self.zone).adding(days: -3))
        live.logMobility(item: 1, value: 3, painful: false, now: Self.after(5))
        let record = live.record(feedback: nil, now: Self.after(6), timeZone: Self.zone)
        #expect(record.tests.map(\.day) == [Day(Self.start, timeZone: Self.zone)])
    }

    @Test("a hold keeps its seconds, no more than count")
    func holds() {
        var live = Self.session(.deepSquatHold)
        live.logMobility(item: 1, value: 48, painful: false, now: Self.after(5))
        #expect(live.items[1].mobility?.value == 48 && live.items[1].loggedSets.first?.seconds == 48)
        live.logMobility(item: 1, value: 300, painful: false, now: Self.after(5))
        #expect(live.items[1].mobility?.value == 60)
    }

    @Test("undo opens the test again, with nothing kept")
    func undo() {
        var live = Self.session(.openBook)
        live.skip(item: 0, now: Self.start)
        let before = live.items
        live.logMobility(item: 1, value: 1, painful: false, now: Self.after(5))
        #expect(live.undoableSet?.item == 1)
        let undone = live.undoLastSet(now: Self.after(6))
        #expect(undone)
        #expect(live.items == before && live.record(feedback: nil, now: Self.after(7)).tests.isEmpty)
    }

    @Test("a saved test is taken again after the session has moved on: it comes back in front with nothing kept")
    func retaken() throws {
        var live = Self.session(.deepSquatHold)
        live.skip(item: 0, now: Self.start)
        #expect(!live.canRetakeMobility(item: 1), "nothing to take again yet")
        live.logMobility(item: 1, value: 4, painful: true, now: Self.after(5))
        // The drill after it is done, so Undo is the drill's: the test's own page is the only way back.
        live.log(item: 2, set: 0, reps: 1, loadKg: nil, rating: nil, seconds: 45, environment: Self.environment, now: Self.after(6))
        try #require(live.isComplete)
        let test = live.items[1].id
        #expect(live.canRetakeMobility(item: 1) && !live.canRetakeMobility(item: 2))

        live.retakeMobility(item: 1, now: Self.after(7))
        let current = try #require(live.current?.item)
        #expect(live.items[current].id == test && live.items[current].mobility == nil && live.items[current].sets.allSatisfy(\.isOpen))
        #expect(live.undoableSet == nil && live.updatedAt == Self.after(7))
        #expect(live.record(feedback: nil, now: Self.after(8), timeZone: Self.zone).tests.isEmpty)

        live.logMobility(item: current, value: 40, painful: false, now: Self.after(9))
        let results = live.record(feedback: nil, now: Self.after(9), timeZone: Self.zone).tests
        #expect(results.map(\.value) == [40] && results.first?.painful == false, "one result, the second")
    }

    @Test("only a saved test can be taken again: a skipped one, a drill and a lift are left as they are")
    func nothingToRetake() {
        var live = Self.session(.hip9090)
        live.skip(item: 1, now: Self.start)
        for index in -1...live.items.count {
            let before = live
            live.retakeMobility(item: index, now: Self.after(1))
            #expect(live == before && !live.canRetakeMobility(item: index))
        }
    }

    @Test("skipping it records nothing, and costs the session nothing")
    func skipped() {
        var live = Self.session(.hip9090)
        live.log(item: 0, set: 0, reps: 8, loadKg: 60, rating: .orange, environment: Self.environment, now: Self.start)
        let progress = live.progress
        live.skipMobility(now: Self.after(50))
        #expect(live.isComplete && live.progress == progress && live.progress == 1)
        let record = live.record(feedback: nil, now: Self.after(50))
        #expect(record.tests.isEmpty && record.mobilityTests == nil && record.mobility.isEmpty)
    }

    @Test("a test isn't a set: it has its own controls, takes no more sets and can't be swapped")
    func notASet() {
        var live = Self.session(.deepSquatHold)
        let exercise = Fixture.catalog.resolve(live.items[1].exerciseID)
        #expect(exercise.name == "Deep squat hold" && LoggerControls.of(live.items[1], exercise: exercise) == .test)
        #expect(FloorSet(item: live.items[1], set: live.items[1].sets[0], exercise: exercise) == nil)
        #expect(!live.items[1].takesMoreSets)
        let before = live
        live.swap(item: 1, to: Fixture.catalog.resolve("couch-stretch"), environment: Self.environment)
        live.logMobility(item: 2, value: 1, painful: false)
        #expect(live == before, "and a drill has no result")
        #expect(LoggerControls.of(live.items[2], exercise: Fixture.catalog.resolve("couch-stretch")) == .timed)
    }

    @Test("a test logged some other way (a Watch a version behind) is done, with no result and no drill counted")
    func loggedAsADrill() {
        var live = Self.session(.hip9090)
        live.log(item: 1, set: 0, reps: 10, loadKg: nil, rating: nil, environment: Self.environment, now: Self.start)
        #expect(live.items[1].isDone && live.items[1].mobility == nil && live.mobilityDone.isEmpty)
    }

    @Test("the session's pages name a test by its block, never as sets and reps")
    func onThePage() {
        var live = Self.session(.hip9090)
        let exercise = Fixture.catalog.resolve(live.items[1].exerciseID)
        #expect(ItemLine.of(live.items[1], exercise: exercise, unit: .kg) == .block(.cooldown))
        #expect(ItemProgress.of(live.items[1], distance: .km) == .block(.cooldown))
        // After the last lift's rest there's no set to name.
        live.log(item: 0, set: 0, reps: 8, loadKg: 60, rating: .orange, environment: Self.environment, now: Self.start)
        let rest = RestState(
            started: Self.start, plan: RestPlan(target: 60, minimum: 0, heartRateGuided: false), itemID: live.items[0].id, endsAt: Self.after(1))
        #expect(live.current?.item == 1)
        #expect(NextSetFacts.after(rest, in: live, catalog: Fixture.catalog, increments: { Self.environment.increments(for: $0) }) == nil)
        live.skip(item: 1, now: Self.start)
        #expect(ItemProgress.of(live.items[1], distance: .km) == .skipped)
    }

    // MARK: The sample lifter

    @Test("the sample lifter takes the test, and the debug points open on a rated test and on a hold")
    func sampleLifter() throws {
        var done = Self.session(.deepSquatHold)
        SampleLifter.perform(&done, growth: 1, environment: Self.environment, begin: Self.start)
        #expect(done.isComplete && done.items[1].mobility?.value == SampleLifter.mobility[.deepSquatHold])
        #expect(Set(SampleLifter.mobility.keys) == Set(MobilityTest.current))
        for (point, test) in [(SampleLifter.Point.mobilityTest, MobilityTest.hip9090), (.mobilityHold, .deepSquatHold)] {
            for planned in [MobilityTest.kneeToWallFist, .deepSquatHold] {
                var live = Self.session(planned)
                SampleLifter.advance(
                    &live, to: point, environment: Self.environment, catalog: Fixture.catalog, startingLoad: { _, _, _, _ in 20 }, now: Self.start)
                let current = try #require(live.current)
                #expect(live.items[current.item].mobilityTest == test && live.rest == nil)
                #expect(live.items[current.item].sets.map(\.prescription.seconds) == [test == .deepSquatHold ? 60 : nil])
            }
        }
        // A session with no test stays as it was.
        var without = Self.session(.hip9090)
        without.items.remove(at: 1)
        let before = without
        SampleLifter.advance(
            &without, to: .mobilityTest, environment: Self.environment, catalog: Fixture.catalog, startingLoad: { _, _, _, _ in 20 }, now: Self.start)
        #expect(without == before)
    }

    // MARK: The Watch

    @Test("logged on the Watch it reaches the phone, the same result on both")
    func fromTheWatch() throws {
        var phone = Self.session(.kneeToWallFist)
        phone.skip(item: 0, now: Self.start)
        var watch = MirroredSession(phone, sentAt: Self.start)
        let made = watch.make(.logMobility(item: phone.items[1].id, value: 1, painful: true), environment: Self.environment, now: Self.after(50))
        let change = try #require(made)
        let sent = try JSONDecoder().decode(SessionChange.self, from: JSONEncoder().encode(change))
        let taken = phone.take(sent, environment: Self.environment)
        #expect(sent == change && taken)
        #expect(phone.items[1].mobility == watch.session.items[1].mobility && phone.items[1].mobility?.painful == true)
        #expect(phone.undoableSet == nil, "the phone doesn't take back the Watch's result")
        // The phone had logged it too: the Watch's corrects it rather than counting twice.
        var again = phone
        again.apply(.logMobility(item: phone.items[1].id, value: 2, painful: false), environment: Self.environment, now: Self.after(51))
        #expect(again.record(feedback: nil, now: Self.after(60)).tests.map(\.value) == [2])
        let onADrill = again.apply(.logMobility(item: phone.items[2].id, value: 2, painful: false), environment: Self.environment)
        let onNothing = again.apply(.logMobility(item: UUID(), value: 2, painful: false), environment: Self.environment)
        #expect(!onADrill && !onNothing)
    }

    // MARK: Saved

    @Test("sessions saved before tests open and read as they did, and one with a test round-trips")
    func saved() throws {
        var live = Self.session(.openBook)
        live.logMobility(item: 1, value: 2, painful: false, now: Self.after(5))
        let data = try JSONEncoder().encode(live)
        #expect(try JSONDecoder().decode(LiveSession.self, from: data) == live)

        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["items"] = (json["items"] as? [[String: Any]])?.map { $0.filter { $0.key != "mobility" } }
        let old = try JSONDecoder().decode(LiveSession.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.items.allSatisfy { $0.mobility == nil } && old.items[1].isDone)

        let record = live.record(feedback: nil, now: Self.after(10))
        var stored = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        #expect(try JSONDecoder().decode(SessionRecord.self, from: JSONSerialization.data(withJSONObject: stored)) == record)
        // A test a later version adds is left out, not the session with it.
        var tests = try #require(stored["mobilityTests"] as? [[String: Any]])
        var unknown = tests[0]
        unknown["test"] = "wristCircle"
        tests.insert(unknown, at: 0)
        stored["mobilityTests"] = tests
        #expect(try JSONDecoder().decode(SessionRecord.self, from: JSONSerialization.data(withJSONObject: stored)).tests == record.tests)
        stored["mobilityTests"] = nil
        let before = try JSONDecoder().decode(SessionRecord.self, from: JSONSerialization.data(withJSONObject: stored))
        #expect(before.tests.isEmpty && before.id == record.id)
    }

    // MARK: Counted

    static func state(_ sessions: [SessionRecord], checkIn: [MobilityResult], mesocycle: Mesocycle, today: Day) -> LiftState {
        LiftState(
            profile: Fixture.profile(), settings: LiftSettings(), gym: Gym.preset(.fullGym, unit: .kg), catalog: Fixture.catalog,
            sessions: sessions, mobility: checkIn, mesocycles: [mesocycle], today: today, now: today.date().addingTimeInterval(43_200))
    }

    @Test("a session's result and a check-in's are one history: Agility, the export and what's published")
    func oneHistory() throws {
        let day = Fixture.start
        var record = SessionRecord(start: day.date().addingTimeInterval(36_000), end: day.date().addingTimeInterval(39_600), title: "Upper A")
        record.mobilityTests = MobilityTestResults([MobilityResult(test: .hip9090, day: day, value: 2)])
        let checkIn = [
            MobilityResult(test: .hip9090, day: day.adding(days: -5), value: 1), MobilityResult(test: .toeTouch, day: day.adding(days: -5), value: 3),
        ]
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile()))
        let state = Self.state([record], checkIn: checkIn, mesocycle: m, today: day)
        let analysis = Analyst.analyse(state)
        #expect(analysis.agility.counted[.hip9090]?.value == 2 && analysis.agility.counted[.toeTouch]?.value == 3)
        #expect(Set(Analyst.summary(state, analysis).mobility) == Set(analysis.agility.results))
        let table = try #require(Export.tables(state).first { $0.name == "tests" })
        #expect(table.rows.filter { $0.contains("90/90 hip switch") }.count == 2)
    }

    /// Someone who trains four days a week and does the mobility each time: stiff hips and hamstrings,
    /// everything else at standard. An area worked on gets a place better every third session.
    @Test("over twelve weeks the weak area is tested and drilled until it's up, then the next, then they cycle")
    func twelveWeeks() throws {
        var able: [MobilityTest: Double] = [.hip9090: 1, .deepSquatHold: 60, .kneeToWallFist: 3, .toeTouch: 0, .overheadReach: 3, .openBook: 3]
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile()))
        let first = Fixture.start
        let checkIn = able.map { MobilityResult(test: $0, day: first, value: $1) }
        var sessions: [SessionRecord] = []
        var worked: [MobilityTarget: Int] = [:]
        var tested: [MobilityTest] = []
        var drilled: [[String]] = []
        var scores: [Double] = []
        var lows: [[MobilityTest: Double]] = []
        for offset in 1..<84 {
            let today = first.adding(days: offset)
            guard [.monday, .tuesday, .thursday, .friday].contains(today.weekday) else { continue }
            let analysis = Analyst.analyse(Self.state(sessions, checkIn: checkIn, mesocycle: m, today: today))
            scores.append(try #require(analysis.agility.score))
            lows.append(analysis.agility.counted.mapValues(\.score))
            var context = MobilityTodayTests.context([], on: today)
            context.adopt(analysis)
            let plan = SessionPlanner.plan(m.days[sessions.count % m.days.count], of: m, on: today, context: context, budgetMinutes: 60)
            var live = LiveSession(plan: plan, device: "iPhone", now: today.date().addingTimeInterval(61_200))
            let index = try #require(live.items.firstIndex { $0.mobilityTest != nil })
            let test = try #require(live.items[index].mobilityTest)
            live.logMobility(item: index, value: able[test] ?? 0, painful: false, now: live.startedAt)
            let drills = live.items.indices.filter {
                live.items[$0].plan.block == .cooldown && Fixture.catalog.resolve(live.items[$0].exerciseID).kind == .mobility
                    && live.items[$0].mobilityTest == nil
            }
            for i in drills {
                for s in live.items[i].sets.indices {
                    live.log(item: i, set: s, reps: 8, loadKg: nil, rating: nil, environment: Self.environment, now: live.startedAt)
                }
            }
            sessions.append(live.record(feedback: nil, now: live.startedAt.addingTimeInterval(3_600)))
            tested.append(test)
            drilled.append(drills.map { live.items[$0].exerciseID })
            worked[test.target, default: 0] += 1
            if worked[test.target, default: 0].isMultiple(of: 3), let value = able[test], value < 3 { able[test] = value + 1 }
        }
        // Always the lowest area under 90 as it stood that day, the first in order on a tie, until both are up.
        let mended = try #require(scores.firstIndex(of: 100))
        #expect((14...20).contains(mended), "\(mended) sessions")
        #expect(tested.first == .toeTouch && Set(tested.prefix(mended)) == [.toeTouch, .hip9090], "\(tested)")
        for (index, test) in tested.prefix(mended).enumerated() {
            let lowest = try #require([MobilityTest.hip9090, .toeTouch].min { lows[index][$0] ?? 0 < lows[index][$1] ?? 0 })
            #expect(test == lowest, "session \(index)")
        }
        // Then round every area.
        let cycle = tested.dropFirst(mended)
        #expect(cycle.count >= 10 && Set(cycle.prefix(5).map(\.target)) == Set(MobilityTest.current.map(\.target)), "\(cycle)")
        // Two sessions running never have the same drills, and Agility never falls for someone who only gets better.
        #expect(zip(drilled, drilled.dropFirst()).allSatisfy { Set($0).isDisjoint(with: $1) })
        #expect(zip(scores, scores.dropFirst()).allSatisfy { $0 <= $1 } && scores.last == 100, "\(scores)")
    }
}
