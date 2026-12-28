import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the desk's inspector says of a slot.
@Suite("A slot's facts")
struct SlotFactsTests {
    let states = LiftSnapshotTests()

    /// The first block's next day, its last two accessories a pair, and what the next session asks.
    func desk(pairs: Bool = true) throws -> (snapshot: LiftSnapshot, block: Mesocycle, day: PlannedDay, plan: SessionPlan) {
        var snapshot = states.snapshot(analysed: true)
        snapshot.settings.pairsSupersets = pairs
        let next = try #require(snapshot.analysis?.next)
        return (snapshot, try #require(snapshot.mesocycles.first), next.day, try #require(snapshot.plan()))
    }

    @Test func whatTheNextSessionAsks() throws {
        let (snapshot, block, day, plan) = try desk()
        let item = try #require(plan.items.first { $0.role == .main })
        let slot = try #require(day.slots.first { $0.id == item.slotID })
        let next = try #require(SlotFacts.of(slot, day: day, of: block, current: true, in: snapshot).next)
        #expect(next.today == snapshot.analysis?.next?.scheduledToday)
        #expect(next.sets == item.workSets.map(\.volumeSets).reduce(0, +))
        #expect(next.reps == item.workSets.first?.targetReps && next.loadKg == item.workSets.first?.loadKg)
    }

    /// The first work set speaks for all of them, whichever is the heaviest, and a drop set is the two it stands in for.
    @Test func theFirstWorkSetSpeaksForAll() {
        let warmup = DockSupport.set(.warmup, 40, 12)
        let sets = [DockSupport.set(.working, 60, 9), DockSupport.set(.working, 70, 6), DockSupport.set(.working, 70, 6, style: .dropSet)]
        let next = SlotFacts.Next(DockSupport.item("seated-leg-curl", [warmup] + sets), today: true)
        #expect(next?.sets == 4 && next?.reps == 9 && next?.loadKg == 60 && next?.today == true)
        #expect(SlotFacts.Next(DockSupport.item("seated-leg-curl", [warmup]), today: true) == nil)
    }

    /// With the lift set aside the session has another in its place, and what that one's asked is its own.
    @Test(arguments: WeightUnit.allCases) func nothingWhenAnotherStandsIn(unit: WeightUnit) throws {
        var (snapshot, _, day, _) = try desk()
        snapshot.gym = Gym.preset(snapshot.profile.equipment, unit: unit)
        let (slot, other) = (try #require(day.strengthSlots.first), try #require(day.strengthSlots.last))
        #expect(SlotFacts.next(slot, day: day, current: true, in: snapshot) != nil)
        snapshot.settings.avoid = [slot.exerciseID]
        let item = try #require(snapshot.plan()?.items.first { $0.slotID == slot.id })
        #expect(item.exerciseID != slot.exerciseID && !item.workSets.isEmpty)
        #expect(SlotFacts.next(slot, day: day, current: true, in: snapshot) == nil)
        #expect(SlotFacts.next(other, day: day, current: true, in: snapshot) != nil, "the others are asked what they were")
    }

    /// They're in the session, as a set of one each, or of the drill's repetitions with no load: "1 × 1" over a stretch or a bike.
    @Test func aDrillAndCardioAreAskedNoSets() throws {
        let (snapshot, block, day, plan) = try desk()
        let others = snapshot.shown(day, minutes: block.minutesPerSession).slots.filter { !$0.isLift }
        #expect(others.contains { plan.item(for: $0)?.workSets.isEmpty == false })
        #expect(others.allSatisfy { SlotFacts.next($0, day: day, current: true, in: snapshot) == nil })
    }

    /// On a rest day the next session is another day's.
    @Test func nextWhenItIsntTodays() throws {
        var (snapshot, _, day, _) = try desk()
        let slot = try #require(day.strengthSlots.first)
        for scheduled in [true, false] {
            snapshot.analysis?.next?.scheduledToday = scheduled
            #expect(SlotFacts.next(slot, day: day, current: true, in: snapshot)?.today == scheduled)
        }
    }

    @Test func nothingForAnotherDayOrABlockToCome() throws {
        let (snapshot, block, day, _) = try desk()
        let slot = try #require(day.strengthSlots.first)
        #expect(SlotFacts.next(slot, day: day, current: false, in: snapshot) == nil)
        let another = try #require(block.days.first { $0.id != day.id })
        #expect(SlotFacts.next(try #require(another.strengthSlots.first), day: another, current: true, in: snapshot) == nil)
        var twin = day
        twin.id = UUID()
        #expect(SlotFacts.next(slot, day: twin, current: true, in: snapshot) == nil, "the same slot, on a day that isn't next")
    }

    /// By the id its row has on the desk: a session's mobility is worked out for today, so the program's own drill in the same place is
    /// another exercise, and while a test is offered every one is a place further on.
    @Test(arguments: [true, false]) func aSlotIsFoundAsItsDayShowsIt(offersTest: Bool) throws {
        var (snapshot, block, _, _) = try desk()
        snapshot.offersMobilityTests = offersTest
        var moved = 0
        for day in block.days {
            let shown = snapshot.shown(day, minutes: block.minutesPerSession)
            for slot in shown.slots {
                let found = try #require(snapshot.slot(slot.id, in: block))
                #expect(found.slot == slot && found.day == day, "the stored day, which is what's fitted to another length and saved")
                if day.slots.first(where: { $0.id == slot.id })?.exerciseID != slot.exerciseID { moved += 1 }
            }
            let tests = shown.blocks.first { $0.kind == .cooldown }?.slots.filter { MobilityTest(exerciseID: $0.exerciseID) != nil }
            #expect(tests?.count == (offersTest ? 1 : 0))
        }
        #expect(moved > 0, "the program's own mobility is another")
        #expect(snapshot.slot(UUID(), in: block) == nil)
    }

    /// The program's own drills aren't on the desk of somebody who has mobility off.
    @Test func aSlotThatIsntShownIsNone() throws {
        var (snapshot, block, day, _) = try desk()
        let drill = try #require(day.blocks.first { $0.kind == .cooldown }?.slots.first)
        #expect(snapshot.slot(drill.id, in: block) != nil)
        snapshot.settings.offersMobility = false
        #expect(snapshot.slot(drill.id, in: block) == nil)
        #expect(snapshot.slot(try #require(day.strengthSlots.first).id, in: block)?.slot == day.strengthSlots.first)
    }

    @Test func itsRestsItsFillerAndItsPartners() throws {
        var (snapshot, block, day, _) = try desk()
        let index = try #require(day.blocks.firstIndex { $0.kind == .accessory && $0.slots.count >= 2 })
        for s in 0..<2 { day.blocks[index].slots[s].supersetGroup = 9 }
        day.blocks[index].slots[0].restFiller = "couch-stretch"
        let (first, second) = (day.blocks[index].slots[0], day.blocks[index].slots[1])

        let rests = SlotFacts.rests(first, day: day, of: block, in: snapshot)
        #expect(rests.seconds == first.startingRest(snapshot.catalog.resolve(first.exerciseID)))
        #expect(rests.filler?.id == "couch-stretch")
        #expect(rests.partners.map(\.id) == [second.exerciseID])
        #expect(SlotFacts.rests(second, day: day, of: block, in: snapshot).filler == nil)
        var main = try #require(day.strengthSlots.first { $0.supersetGroup == nil && $0.role == .main })
        // A compound lift rests as long as it needs, whatever its slot was planned with.
        main.restSeconds = 20
        let alone = SlotFacts.rests(main, day: day, of: block, in: snapshot)
        #expect(alone.seconds == snapshot.catalog.resolve(main.exerciseID).rest.hypertrophy && alone.seconds > 20)
        #expect(alone.partners.isEmpty, "not all the other slots without a group")

        snapshot.settings.pairsSupersets = false
        #expect(SlotFacts.rests(first, day: day, of: block, in: snapshot).partners.isEmpty)
    }
}
