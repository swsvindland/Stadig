import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A block's days and slots as the program desk lists them.
@Suite("The program's rows")
struct ProgramRowsTests {
    let catalog = ExerciseCatalog()
    /// Four loading weeks and a deload.
    let block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 2), loadingWeeks: 4)

    func slot(
        _ id: String, _ role: SlotRole = .accessory, sets: [Int] = [2, 3, 3, 4], reps: RepRange = RepRange(8, 12), rest: Int = 90,
        group: Int? = nil
    ) -> SlotPlan {
        SlotPlan(exerciseID: id, role: role, sets: sets, repRange: reps, restSeconds: rest, supersetGroup: group)
    }

    func row(_ slot: SlotPlan, in kind: SessionBlockKind = .accessory, groups: [Int] = [], avoid: Set<String> = []) -> ProgramRow {
        let day = PlannedDay(name: "Upper A", focus: .upper, blocks: [SessionBlockPlan(kind: kind, minutes: 20, slots: [slot])])
        return ProgramRows.row(slot, in: kind, day: day, block: block, groups: groups, catalog: catalog, avoid: avoid)
    }

    @Test func daysKeepTheirOrderAndLetterTheirPairs() {
        let bench = slot("barbell-bench-press", .main)
        // The groups are the plan's own numbers: the lowest is A, whichever slot comes first.
        let curl = slot("db-hammer-curl", group: 7)
        let raise = slot("db-lateral-raise", group: 3)
        let pressdown = slot("db-curl", group: 7)
        let upper = PlannedDay(
            name: "Upper A", focus: .upper,
            blocks: [
                SessionBlockPlan(kind: .main, minutes: 24, slots: [bench]),
                SessionBlockPlan(kind: .accessory, minutes: 20, slots: [curl, raise, pressdown]),
                SessionBlockPlan(kind: .cooldown, minutes: 8, slots: [slot("couch-stretch", .stretch)]),
            ])
        let lower = PlannedDay(
            name: "Lower A", focus: .lower, blocks: [SessionBlockPlan(kind: .main, minutes: 30, slots: [slot("barbell-back-squat", .main)])])
        let mesocycle = Mesocycle(
            block: block, split: .upperLower, days: [upper, lower], priorities: [], rationale: Rationale(headline: ""), minutesPerSession: 60,
            phase: .assumedMaintenance)
        let days = ProgramRows.days([upper, lower], of: mesocycle, nextDayID: lower.id, catalog: catalog, avoid: ["db-curl"])

        #expect(days.map(\.name) == ["Upper A", "Lower A"] && days.map(\.id) == [upper.id, lower.id])
        #expect(days.map(\.minutes) == [44, 30], "mobility is after the session's time")
        #expect(days.map(\.isNext) == [false, true])
        #expect(days[0].rows.map(\.id) == upper.slots.map(\.id) && days[0].rows.allSatisfy { $0.dayID == upper.id })
        #expect(days[0].rows.map(\.superset) == ["", "B", "A", "B", ""])
        #expect(days[0].rows.map(\.setAside) == [false, false, false, true, false])
        #expect(days[0].rows.map(\.isStrength) == [true, true, true, true, false])
        #expect(days[0].rows.map(\.role) == ["Main lifts", "Accessories", "Accessories", "Accessories", "Mobility"])
        #expect(days[0].rows.map(\.blockKind) == [.main, .accessory, .accessory, .accessory, .cooldown])
    }

    @Test func aLiftsRowSaysItsSetsRepsAndRest() {
        let curl = row(slot("db-hammer-curl", rest: 75))
        #expect(curl.exercise == catalog.resolve("db-hammer-curl").name && curl.exerciseID == "db-hammer-curl")
        #expect(curl.sets == "2·3·3·4 · 2" && curl.reps == "8–12")
        #expect(curl.rest == "1:15")
        #expect(row(slot("db-hammer-curl", rest: 45)).rest == "45 s" && row(slot("db-hammer-curl", rest: 120)).rest == "2 min")
        #expect(row(slot("db-hammer-curl", rest: 65)).rest == "1:05")
        #expect(row(slot("db-hammer-curl", rest: 0)).rest.isEmpty)
        // A compound lift rests as long as it needs, whatever its slot was planned with.
        let bench = slot("barbell-bench-press", .main, rest: 60)
        #expect(bench.startingRest(catalog.resolve(bench.exerciseID)) > 60 && row(bench, in: .main).rest != "1 min")
    }

    @Test func aHoldAndCardioSayTheirTime() {
        var stretch = slot("couch-stretch", .stretch, sets: [1])
        stretch.seconds = 90
        let held = row(stretch, in: .cooldown)
        #expect(held.reps == "1:30" && held.sets.isEmpty && held.rest.isEmpty && !held.isStrength)

        var ride = slot("bike-zone-2", .conditioning, sets: [1])
        ride.conditioning = ConditioningPlan(minutes: 14, zones: 2...3, style: .steady)
        let cardio = row(ride, in: .conditioning)
        #expect(cardio.sets == "14 min · steady" && cardio.reps.isEmpty && cardio.rest.isEmpty)
    }

    @Test func whyIsTheSlotsOwnThenItsFastSetsAndItsFiller() {
        var bench = slot("barbell-bench-press", .main)
        #expect(row(bench, in: .main).why == "A main lift: the day's heaviest work, progressed first.")
        bench.reason = "Behind your squat."
        bench.fastSets = 2
        bench.restFiller = "couch-stretch"
        #expect(row(bench, in: .main).why == "Behind your squat. Then 2 fast sets of 3. In the rests: \(catalog.resolve("couch-stretch").name).")
    }

    @Test func defaultReasons() {
        let reasons: [(SlotRole, String)] = [
            (.main, "A main lift: the day's heaviest work, progressed first."),
            (.accessory, "An accessory: volume for the muscles the main lifts leave short."),
            (.mobility, "Your weak area: a few minutes after the lifting."), (.warmup, "Warms up what the day trains."),
            (.conditioning, "Conditioning after the lifting."), (.stretch, "Stretches for what you trained, after your hour."),
            (.recovery, "Heat after training, outside the session's time."),
        ]
        for (role, reason) in reasons { #expect(ProgramRows.defaultReason(role) == reason) }
    }
}
