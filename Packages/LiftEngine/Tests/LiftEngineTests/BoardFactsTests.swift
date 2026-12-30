import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The scoreboard beside the tape: what fills it, and what it says about the set in front of you.
@Suite("The scoreboard")
struct BoardFactsTests {
    typealias Dock = DockSupport
    typealias Tape = TapeFactsTests

    /// The board of the set in front, at `loadKg` (its own weight unless it's given).
    static func board(
        _ live: LiveSession, loadKg: Double? = nil, timing: Bool = false, lastTime: (Int) -> LoggedSet? = { _ in nil }
    ) throws -> BoardFacts {
        let (item, set) = try #require(live.current)
        let exercise = Fixture.catalog.resolve(live.items[item].exerciseID)
        let kind = try #require(FloorSet(current: live, catalog: Fixture.catalog))
        return BoardFacts.of(
            live, item: item, set: set, kind: kind, exercise: exercise, loadKg: loadKg ?? live.items[item].sets[set].prescription.loadKg ?? 0,
            timing: timing, increments: Dock.increments(exercise.id), lastTime: lastTime)
    }

    static func pane(_ live: LiveSession, _ look: SessionLook = SessionLook(), after seconds: Double = 0, asks: Bool = false) -> BoardPane {
        BoardPane.of(live, look: look, rest: live.activeRest(now: Dock.at(seconds)), asksMobility: asks, catalog: Fixture.catalog)
    }

    @Test("An exercise that's opened comes first, then the rest, the question before mobility, the set, and else the logger")
    func whatFillsIt() throws {
        var live = Dock.session([Tape.item("cable-fly", sets: [Tape.work, Tape.work]), Tape.cardio, Tape.test, Tape.drill, Tape.sauna])
        #expect(Self.pane(live) == .set(item: 0, set: 0, .rated))
        live.log(item: 0, set: 0, reps: 5, loadKg: 80, rating: .orange, environment: Dock.environment, now: Dock.at(10))
        let rest = try #require(live.rest)
        #expect(Self.pane(live, after: 11) == .rest(rest) && Self.pane(live, after: 11, asks: true) == .rest(rest))
        #expect(Self.pane(live, after: 600) == .set(item: 0, set: 1, .rated), "the rest's time is up")
        var look = SessionLook()
        look.open(3, in: live)
        #expect(Self.pane(live, look, after: 11) == .exercise(3))
        #expect(Self.pane(live, after: 600, asks: true) == .mobility)
        // What the board has no size of its own for.
        live.skip(item: 0, now: Dock.at(700))
        live.endRest(now: Dock.at(700))
        #expect(Self.pane(live, after: 700) == .logger(1))
        live.skip(item: 1, now: Dock.at(700))
        #expect(Self.pane(live, after: 700) == .logger(2))
        live.skip(item: 2, now: Dock.at(700))
        #expect(Self.pane(live, after: 700) == .set(item: 3, set: 0, .timed(seconds: 45)))
        live.skip(item: 3, now: Dock.at(700))
        #expect(Self.pane(live, after: 700) == .logger(4))
        live.skip(item: 4, now: Dock.at(700))
        #expect(Self.pane(live, after: 700) == .logger(nil))
    }

    @Test("Each kind of set asks for its own")
    func prompts() throws {
        func prompt(_ set: SetPrescription, timing: Bool = false) throws -> BoardFacts.Prompt {
            try Self.board(Dock.session([Tape.item("cable-fly", sets: [set])]), timing: timing).prompt
        }
        #expect(try prompt(Tape.work) == .rate && prompt(Dock.set(.findingWeight, nil, 8)) == .rate && prompt(Dock.set(.deload, 40, 8)) == .rate)
        #expect(try prompt(Dock.set(.warmup, 20, 10)) == .warmup && prompt(Dock.set(.fast, 20, 3)) == .fast)
        #expect(try prompt(Dock.set(.repOut, 20, 10)) == .asManyAsYouCan)
        var careful = Dock.set(.repOut, 20, 10)
        careful.stopAtFormBreakdown = true
        #expect(try prompt(careful) == .stopAtFormBreakdown)
        let hold = Dock.session([Tape.drill])
        #expect(try Self.board(hold).prompt == .hold(seconds: 45) && Self.board(hold, timing: true).prompt == .holding)
        let reps = Dock.session([Tape.item("dead-bug", .cooldown, .mobility, sets: [Dock.set(.working, nil, 10)])])
        #expect(try Self.board(reps).prompt == .logWhenDone)
    }

    @Test("The plates are for a bar, at the weight set now")
    func plates() throws {
        let bench = Dock.session([Tape.bench])
        let load = try #require(try Self.board(bench, loadKg: 70).plates)
        #expect(load.perSide == [25] && load.bar == 20 && load.unit == .kg && load.side == 25 && load.kilograms == [25])
        let heavy = try #require(try Self.board(bench, loadKg: 105).plates)
        #expect(heavy.perSide == [25, 15, 2.5] && heavy.side == 42.5)
        // The empty bar, and a weight the plates don't make.
        #expect(try Self.board(bench, loadKg: 20).plates == nil && Self.board(bench, loadKg: 71.3).plates == nil)
        // A cable stack, dumbbells, and a barbell that isn't lifted for strength.
        for id in ["cable-fly", "dumbbell-row"] {
            #expect(try Self.board(Dock.session([Tape.item(id, sets: [Tape.work])]), loadKg: 70).plates == nil, "\(id)")
        }
        let drill = Dock.session([Tape.item("barbell-bench-press", .warmup, .warmup, sets: [Tape.work])])
        #expect(try Self.board(drill, loadKg: 70).plates == nil)
        // In pounds they're pounds, and the drawing's are kilograms.
        let pounds = Gym.preset(.fullGym, unit: .lb).increments(for: Fixture.catalog.resolve("barbell-bench-press"))
        let item = LiveSession(plan: bench.plan, device: "Test", now: Dock.start).items[0]
        let lb = try #require(
            PlateLoad.of(
                item, exercise: Fixture.catalog.resolve("barbell-bench-press"), loadKg: WeightUnit.lb.toKilograms(135), increments: pounds))
        #expect(lb.perSide == [45] && lb.unit == .lb && abs(lb.bar - 45) < 0.001 && abs(lb.kilograms[0] - 20.41) < 0.01)
    }

    @Test("The last time is a work set's alone, by its number among them")
    func lastTime() throws {
        let last = LoggedSet(exerciseID: "barbell-bench-press", date: Dock.start, loadKg: 77.5, reps: 6)
        var asked: [Int] = []
        func shown(_ live: LiveSession) throws -> LoggedSet? {
            try Self.board(
                live,
                lastTime: {
                    asked.append($0)
                    return last
                }
            ).lastTime
        }
        var live = Dock.session([Tape.bench, Tape.drill])
        #expect(try shown(live) == nil, "a warm-up")
        for set in 0..<3 { live.log(item: 0, set: set, reps: 5, loadKg: 60, rating: .orange, environment: Dock.environment, now: Dock.at(9)) }
        #expect(try shown(live) == last && asked == [2], "the second work set, after two warm-ups")
        live.log(item: 0, set: 3, reps: 5, loadKg: 60, rating: .orange, environment: Dock.environment, now: Dock.at(10))
        #expect(try shown(live) == nil, "a fast set")
        live.skip(item: 0, now: Dock.at(11))
        #expect(try shown(live) == nil, "a drill")
    }

    @Test("What it's called: the style to come before the pair, the pair before the block, and the muscle of a lift")
    func whatItsCalled() throws {
        func called(_ item: PlannedItem) throws -> BoardFacts { try Self.board(Dock.session([item, Tape.bench])) }
        let bench = try called(Tape.bench)
        #expect(bench.lead == .block(.main) && bench.muscle == "Chest" && bench.exercise == 1 && bench.exercises == 2)
        var curl = Dock.curl()
        #expect(try called(curl).lead == .style(.dropSet), "from its first set on")
        curl.supersetGroup = 1
        #expect(try called(curl).lead == .style(.dropSet))
        var paired = Tape.bench
        paired.supersetGroup = 1
        #expect(try called(paired).lead == .superset)
        let drill = try called(Tape.drill)
        #expect(drill.lead == .block(.cooldown) && drill.muscle == nil)
        // A stretch has a muscle of its own, and it isn't trained by it.
        #expect(Fixture.catalog.resolve("doorway-chest-stretch").primaryMuscles == [.chest])
        #expect(try called(Tape.item("doorway-chest-stretch", .cooldown, .mobility, sets: [Dock.set(.working, nil, 1)])).muscle == nil)
        // Once its styled set is done or skipped, it's the block again.
        var live = Dock.session([Dock.item("lat-pulldown", [Dock.set(.working, 60, 12, style: .restPause), Dock.set(.working, 60, 12)])])
        #expect(try Self.board(live).lead == .style(.restPause))
        live.skipSet(item: 0, set: 0, now: Dock.at(5))
        #expect(try Self.board(live).lead == .block(.accessory))
    }

    @Test("Which set it is, with the ones it's counted with")
    func place() throws {
        var live = Dock.session([Tape.bench, Tape.drill])
        #expect(try Self.board(live).place.title == "Warm-up 1 of 2" && Self.board(live).strip == [.now, .open])
        live.skipSet(item: 0, set: 0, now: Dock.at(1))
        #expect(try Self.board(live).strip == [.done, .now], "one that's skipped is over")
        live.skipSet(item: 0, set: 1, now: Dock.at(1))
        live.log(item: 0, set: 2, reps: 5, loadKg: 80, rating: .orange, environment: Dock.environment, now: Dock.at(9))
        let second = try Self.board(live)
        #expect(second.place.title == "Set 2 of 2" && second.strip == [.done, .now] && second.block == nil)
        live.skip(item: 0, now: Dock.at(10))
        // A drill done once is its block; a lift of one set is still a set.
        let drill = try Self.board(live)
        #expect(drill.strip.isEmpty && drill.block == .cooldown)
        let single = try Self.board(Dock.session([Tape.item("cable-fly", sets: [Tape.work])]))
        #expect(single.strip.isEmpty && single.block == nil && single.place.title == "Set 1 of 1")
    }

    @Test("A pair that warms up says how it goes, until its work has begun")
    func supersetLine() throws {
        let lifts = ["barbell-bench-press", "barbell-row"].map {
            Tape.item($0, sets: [Dock.set(.warmup, 40, 5), Tape.work, Tape.work], group: 1)
        }
        var live = Dock.session(lifts)
        #expect(try Self.board(live).supersetLine == "Warm up both, then alternate")
        while let (item, set) = live.current, live.items[item].sets[set].prescription.kind == .warmup {
            live.log(item: item, set: set, reps: 5, loadKg: 40, rating: nil, environment: Dock.environment, now: Dock.at(20))
        }
        live.log(item: 0, set: 1, reps: 5, loadKg: 80, rating: .orange, environment: Dock.environment, now: Dock.at(60))
        #expect(try Self.board(live).supersetLine == nil)
    }
}
