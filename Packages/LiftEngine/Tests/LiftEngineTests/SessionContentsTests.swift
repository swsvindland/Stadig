import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// "In today's session", which a wide window's Today shows under its card: which rows the plan makes, before any words.
@Suite("What's in today's session")
struct SessionContentsTests {
    let catalog = Fixture.catalog
    let none = RestPlan(target: 0, minimum: 0, heartRateGuided: false)

    func contents(_ items: [PlannedItem]) -> SessionContentsFacts {
        SessionContentsFacts.of(DockSupport.session(items).plan, catalog: catalog)
    }

    func item(_ block: SessionBlockKind, _ id: String, role: SlotRole, seconds: Int? = nil) -> PlannedItem {
        PlannedItem(
            slotID: nil, block: block, exerciseID: id, role: role,
            sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: seconds)], repRange: RepRange(1, 1), rest: none,
            seconds: seconds)
    }

    var warmup: PlannedItem { item(.warmup, "wall-slides", role: .mobility) }
    var bench: PlannedItem {
        DockSupport.item(
            "barbell-bench-press", [DockSupport.set(.warmup, 40, 8), DockSupport.set(.working, 80, 6), DockSupport.set(.working, 85, 5)],
            block: .main)
    }
    var bike: PlannedItem {
        var bike = item(.conditioning, CardioSwapTests.bike, role: .conditioning)
        bike.conditioning = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        return bike
    }
    var stretch: PlannedItem { item(.cooldown, "couch-stretch", role: .stretch, seconds: 60) }
    func sauna(_ seconds: Int?) -> PlannedItem { item(.recovery, "sauna", role: .recovery, seconds: seconds) }

    @Test func splitsAPlanAsTodayDoes() {
        // An accessory before the main lift, as someone who dragged it there has it.
        let items = [warmup, DockSupport.curl(), bench, DockSupport.pulldown(), bike, stretch, sauna(900)]
        let all = contents(items)
        #expect(all.lifts.map(\.id) == [items[1].id, items[2].id, items[3].id], "the lifts, in the session's order")
        #expect(all.lifts.map(\.exercise.id) == ["seated-leg-curl", "barbell-bench-press", "lat-pulldown"])
        #expect(all.lifts.map(\.block) == [.accessory, .main, .accessory])
        #expect(all.lifts.map(\.styled) == [true, false, true], "a rest-pause or drop set makes its line another one")
        #expect(all.lifts.map(\.firstSet?.loadKg) == [45, 80, 60], "the first work set's, after its warm-up")
        #expect(all.mobilityMinutes == DockSupport.session(items).plan.mobilityMinutes)
        #expect(all.heat.map(\.id) == [items[6].id])
        #expect(all.others == [.warmup, .conditioning])
        // The hour is what's trained: what's offered after it says its own minutes.
        #expect(all.minutes == contents(Array(items.prefix(5))).minutes && all.minutes > 20)
    }

    /// Off in Settings, or a day without any: no row, and nothing among the others to say so.
    @Test func mobilityOffHasNoRow() {
        let without = contents([bench, bike])
        #expect(without.mobilityMinutes == nil && without.others == [.conditioning])
        #expect(contents([bench, stretch]).mobilityMinutes != nil)
        // One row for the block, however many stretches it has.
        #expect(contents([bench, stretch, stretch]).others.isEmpty)
    }

    /// "Optional, after", by the room's name: never among the others, nor in the session's minutes.
    @Test func aSaunaIsLastAndOptional() {
        let hot = contents([bench, sauna(900)])
        #expect(hot.heat.map(\.exercise.id) == ["sauna"] && hot.heat.map(\.minutes) == [15])
        #expect(hot.others.isEmpty && hot.lifts.count == 1)
        #expect(hot.minutes == contents([bench]).minutes)
        #expect(contents([bench, sauna(nil)]).heat.map(\.minutes) == [nil], "a room with no time set is still a row")
        #expect(contents([bench]).heat.isEmpty)
    }

    /// "Warm-up · Mobility drills · Conditioning", whatever order the plan has them in and however many of each.
    @Test func theOthersAreNamedOnceInOrder() {
        let drill = item(.limiter, "hip-90-90-switches", role: .mobility)
        #expect(contents([bike, bench, drill, warmup, drill, warmup]).others == [.warmup, .limiter, .conditioning])
        #expect(contents([bench]).others.isEmpty)
    }

    func line(_ id: String, _ sets: [SetPrescription], unit: WeightUnit = .kg) -> ItemLine? {
        ItemLine.planned(DockSupport.item(id, sets), exercise: catalog.resolve(id), unit: unit)
    }

    @Test func aLiftsLineIsItsSetsAndTheFirstOnesWeight() {
        let bench = "barbell-bench-press"
        let warm = DockSupport.set(.warmup, 40, 8)
        // The lightest of them, as when the weight goes up from set to set: it still speaks for all.
        let first = DockSupport.set(.working, 80, 6)
        let heavier = DockSupport.set(.working, 90, 4)
        #expect(line(bench, [warm, warm, first, heavier, heavier]) == .sets(count: 3, reps: 6, styled: nil, load: .external(80)))
        #expect(line(bench, [first, DockSupport.set(.working, 70, 9)]) == .sets(count: 2, reps: 6, styled: nil, load: .external(80)))
        #expect(line("db-curl", [DockSupport.set(.working, 12, 10)]) == .sets(count: 1, reps: 10, styled: nil, load: .perHand(12)))
        #expect(line("pull-up", [DockSupport.set(.working, 0, 6)]) == .sets(count: 1, reps: 6, styled: nil, load: .bodyweight))
        // No weight yet, and an exercise that takes none: the sets alone.
        #expect(line(bench, [DockSupport.set(.working, nil, 8)]) == .sets(count: 1, reps: 8, styled: nil, load: nil))
        #expect(line("band-row", [DockSupport.set(.working, 20, 10)]) == .sets(count: 1, reps: 10, styled: nil, load: nil))
        #expect(line(bench, [warm]) == nil && line(bench, []) == nil, "no work sets, no line")
        // Held for a time, whatever it's held with.
        var held = DockSupport.set(.working, 10, 1)
        held.seconds = 45
        #expect(line("plank", [held, held]) == .timed(count: 2, line: SetLineFacts(amount: .duration(seconds: 45), parts: [])))
    }

    @Test func aLiftsLineSaysItsFastSetsOrItsStyle() {
        let work = DockSupport.set(.working, 80, 5)
        let fast = DockSupport.set(.fast, 60, 3)
        #expect(
            line("barbell-bench-press", [work, work, work, fast, fast])
                == .sets(count: 3, reps: 5, styled: "3 × 5, then 2 fast", load: .external(80)))
        // A drop set counts as the two it stands for, and is what's said when there are fast sets too.
        let curl = [DockSupport.set(.working, 45, 12), DockSupport.set(.working, 45, 12, style: .dropSet)]
        let said = ItemLine.sets(count: 2, reps: 12, styled: "2 × 12, then a drop set", load: .external(45))
        #expect(line("seated-leg-curl", curl) == said)
        #expect(line("seated-leg-curl", curl + [fast]) == said)
    }
}
