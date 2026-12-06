import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A rest-pause or drop set counted as the two sets it stands for wherever sets are counted, its
/// style and parts in the export, the weeks the Plan screens show it in, and strength read from its
/// first set alone.
@Suite("Rest-pause and drop sets counted and shown")
struct SetStyleCountingTests {
    static let start = Fixture.start.date().addingTimeInterval(18 * 3600)
    static let drops = [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)]
    static let bursts = [SetPart(loadKg: 60, reps: 4), SetPart(loadKg: 60, reps: 4), SetPart(loadKg: 60, reps: 3)]

    static func set(
        _ id: String, _ kg: Double, _ reps: Int, kind: SetKind = .working, on date: Date = start, style: SetStyle? = nil,
        parts: [SetPart]? = nil
    ) -> LoggedSet {
        LoggedSet(
            exerciseID: id, date: date, kind: kind, loadKg: kg, reps: reps, targetReps: 12, rating: kind == .warmup ? nil : .orange,
            style: style, parts: parts)
    }

    /// A seated leg curl: a warm-up, a straight set at 45 × 12, then a drop set with its two drops.
    static func record(_ more: [ExerciseLog] = []) -> SessionRecord {
        let id = "seated-leg-curl"
        let curl = ExerciseLog(
            exerciseID: id, sets: [set(id, 25, 10, kind: .warmup), set(id, 45, 12), set(id, 45, 12, style: .dropSet, parts: drops)])
        return SessionRecord(start: start, end: start.addingTimeInterval(1800), title: "Lower A", exercises: [curl] + more)
    }

    static func state(_ sessions: [SessionRecord]) -> LiftState {
        LiftState(
            profile: Fixture.profile(), settings: LiftSettings(), gym: Gym.preset(.fullGym, unit: .kg), catalog: Fixture.catalog,
            sessions: sessions, today: Fixture.start, now: start.addingTimeInterval(3600))
    }

    @Test func aStyledSetCountsTwoEverywhere() throws {
        let record = Self.record()
        #expect(record.workSetCount == 3)
        let lifted: Double = 45 * 12 * 2 + 35 * 8 + 25 * 7
        #expect(record.liftedKg == lifted)
        #expect(SessionTally(record, plannedMinutes: nil, plannedSets: nil, earlier: []).sets == 3)
        let rows = HistoryRow.rows(sessions: [record], activities: [], catalog: Fixture.catalog, trust: TrustState(experience: .intermediate))
        #expect(rows.first?.workSets == 3)
        let state = Self.state([record])
        let shared = try #require(Analyst.summary(state, Analyst.analyse(state)).sessions.first)
        #expect(shared.metrics["sets"] == 3)
        #expect(shared.metrics["volumeKg"] == record.liftedKg)
        let sessions = try #require(Export.tables(state).first { $0.name == "sessions" })
        let workSets = try #require(sessions.header.firstIndex(of: "work_sets"))
        #expect(sessions.rows.first?[workSets] == "3")
        // From a Watch a version behind, the drop set keeps its style but none of its parts: it counts once.
        var older = record
        older.exercises[0].sets[2].parts = nil
        #expect(older.workSetCount == 2)
    }

    @Test func theExportCarriesStyleAndParts() throws {
        let pulldown = ExerciseLog(
            exerciseID: "lat-pulldown", sets: [Self.set("lat-pulldown", 60, 12, style: .restPause, parts: Self.bursts)])
        let sets = try #require(Export.tables(Self.state([Self.record([pulldown])])).first { $0.name == "sets" })
        #expect(Array(sets.header.suffix(2)) == ["style", "parts"])
        #expect(sets.rows.map { Array($0.suffix(2)) } == [["", ""], ["", ""], ["dropSet", "35x8;25x7"], ["restPause", "4+4+3"]])
        #expect(sets.rows.allSatisfy { $0.count == sets.header.count })
    }

    @Test func theLedgerCountsAndMarksIt() throws {
        let curl = SlotPlan(exerciseID: "seated-leg-curl", role: .accessory, sets: [2], repRange: RepRange(10, 15), restSeconds: 90)
        let day = PlannedDay(name: "Lower A", focus: .lower, blocks: [SessionBlockPlan(kind: .accessory, minutes: 20, slots: [curl])])
        let m = Mesocycle(
            block: TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 4), split: .upperLower, days: [day], priorities: [],
            rationale: Rationale(headline: ""), minutesPerSession: 60, phase: .assumedMaintenance)
        // Week 1: the drop set alone, with its drops.
        let done = Self.start.addingTimeInterval(24 * 3600)
        let record = SessionRecord(
            start: done, end: done.addingTimeInterval(1800), title: "Lower A", mesocycleID: m.id, dayID: day.id,
            exercises: [
                ExerciseLog(
                    slotID: curl.id, exerciseID: curl.exerciseID,
                    sets: [Self.set(curl.exerciseID, 45, 12, on: done, style: .dropSet, parts: Self.drops)])
            ])
        // Week 2 is next: a straight set, then a drop set.
        let today = Fixture.start.adding(days: 8)
        let sets = [
            SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 1),
            SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 1, style: .dropSet, parts: Self.drops),
        ]
        let next = SessionPlan(
            day: today, title: "Lower A", mesocycleID: m.id, dayID: day.id, week: 1, deload: false, checkIn: false, assessment: false,
            minimumEffectiveDose: false,
            items: [
                PlannedItem(
                    slotID: curl.id, block: .accessory, exerciseID: curl.exerciseID, role: .accessory, sets: sets, repRange: curl.repRange,
                    rest: RestPlan(target: 90, minimum: 60, heartRateGuided: false))
            ], notes: [], quests: [])
        let cells = ProgramLayout.ledger(slot: curl, day: day, of: m, records: [record], next: next, today: today, styles: [3: .dropSet])
        #expect(cells.map(\.state) == [.done, .next, .planned, .planned, .planned])
        #expect(cells.map(\.sets) == [2, 3, 2, 2, 1])
        #expect(cells.map(\.style) == [.dropSet, .dropSet, nil, .dropSet, nil])
    }

    @Test func byWeekMatchesThePlanner() throws {
        let fixture = try StyledDay()
        let context = fixture.context
        let byWeek = SetStyles.byWeek(
            fixture.day, of: fixture.mesocycle, catalog: Fixture.catalog, experience: context.profile.experience, settings: context.settings,
            history: context.history)
        for week in 0..<fixture.mesocycle.block.loadingWeeks {
            var planned: [UUID: SetStyle] = [:]
            for item in fixture.plan(on: fixture.mesocycle.block.start.adding(weeks: week)).items {
                if let slotID = item.slotID, let style = item.workSets.last?.style { planned[slotID] = style }
            }
            let shown: [UUID: SetStyle] = byWeek.compactMapValues { $0[week] }
            #expect(shown == planned, "week \(week + 1)")
        }
        // Week 4 is styled, and the easy weeks aren't.
        #expect(byWeek.values.contains { $0[3] != nil })
        #expect(byWeek.values.allSatisfy { $0[0] == nil && $0[1] == nil })
    }

    /// A slot of `sets` sets of 12 across a four-week block and its deload, styled in the weeks given.
    func weeks(styled: [Int], sets: Int, style: SetStyle = .dropSet) -> [ProgramLayout.WeekSets] {
        weeks(styled: styled, sets: [sets], style: style)
    }

    func weeks(styled: [Int], sets: [Int], style: SetStyle = .dropSet) -> [ProgramLayout.WeekSets] {
        let slot = SlotPlan(exerciseID: "seated-leg-curl", role: .accessory, sets: sets, repRange: RepRange(12, 12), restSeconds: 90)
        let block = TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 4)
        return ProgramLayout.setsByWeek(slot, block: block, styles: Dictionary(uniqueKeysWithValues: styled.map { ($0, style) }))
    }

    @Test func styleLines() {
        #expect(ProgramLayout.styleLine(weeks(styled: [2, 3], sets: 3), reps: "12") == "Weeks 3–4: 2 × 12, then a drop set")
        #expect(ProgramLayout.styleLine(weeks(styled: [3], sets: 2, style: .restPause), reps: "12") == "Week 4: 1 × 12, then rest-pause")
        #expect(ProgramLayout.styleLine(weeks(styled: [], sets: 3), reps: "12") == nil)
        // A week with more sets, or a gap between the weeks, starts a new run.
        #expect(
            ProgramLayout.styleLine(weeks(styled: [2, 3], sets: [3, 3, 3, 4]), reps: "12")
                == "Week 3: 2 × 12, then a drop set; Week 4: 3 × 12, then a drop set")
        #expect(
            ProgramLayout.styleLine(weeks(styled: [1, 3], sets: 3), reps: "12")
                == "Week 2: 2 × 12, then a drop set; Week 4: 2 × 12, then a drop set")
        // The sets are what the week plans, the styled one counted as two; the deload is never styled.
        let styled = weeks(styled: [2, 3], sets: 3)
        #expect(styled.map(\.sets) == [3, 3, 3, 3, 2])
        #expect(styled.map(\.style) == [nil, nil, .dropSet, .dropSet, nil])
    }

    /// One lifter through the block's four loading weeks, every day of each: every set as prescribed
    /// and rated Just right, styled sets logged with their planned parts or with none, and what was
    /// logged (and the trust it earns) fed back into the next day's planning.
    struct Run {
        var plans: [SessionPlan] = []
        var records: [SessionRecord] = []
        var history: [String: [LoggedSet]]
        var trust: TrustState
    }

    func run(_ fixture: StyledDay, withParts: Bool) -> Run {
        var context = fixture.context
        var run = Run(history: context.history, trust: context.trust)
        let block = fixture.mesocycle.block
        for week in 0..<block.loadingWeeks {
            for (index, day) in fixture.mesocycle.days.enumerated() {
                let date = block.start.adding(weeks: week).adding(days: index * 2)
                context.history = run.history
                context.trust = run.trust
                context.sessionIndexInWeek = index
                let plan = SessionPlanner.plan(day, of: fixture.mesocycle, on: date, context: context)
                let environment = SessionEnvironment(
                    catalog: Fixture.catalog, gym: context.todaysGym, trust: run.trust, phase: context.phase.effects,
                    bodyweightKg: context.bodyweightKg, history: run.history, enduranceScore: context.enduranceScore,
                    heartRateGuidedRest: false)
                var now = date.date().addingTimeInterval(18 * 3600)
                var live = LiveSession(plan: plan, device: "Test", now: now)
                for item in live.items.indices where live.items[item].plan.isStrength {
                    while let set = live.items[item].sets.firstIndex(where: \.isOpen) {
                        now += 150
                        let prescription = live.items[item].sets[set].prescription
                        // A weight still to be found is picked at 40 kg, the same in both runs.
                        live.log(
                            item: item, set: set, reps: prescription.targetReps, loadKg: prescription.loadKg ?? 40,
                            rating: prescription.kind == .warmup ? nil : .orange, parts: withParts ? prescription.parts : nil,
                            environment: environment, now: now)
                    }
                }
                let record = live.record(feedback: nil, now: now.addingTimeInterval(60))
                for log in record.exercises {
                    run.history[log.exerciseID, default: []] += log.sets
                    run.trust.record(Calibration.observations(sets: log.sets, exercise: Fixture.catalog.resolve(log.exerciseID)))
                }
                run.plans.append(plan)
                run.records.append(record)
            }
        }
        return run
    }

    @Test func stylesLeaveStrengthAlone() throws {
        let fixture = try StyledDay()
        let a = run(fixture, withParts: true)
        let b = run(fixture, withParts: false)
        // Not vacuous: A logged styled sets with their parts, and B the same sets with none.
        #expect(a.records.flatMap(\.sets).contains { $0.style != nil && !($0.parts ?? []).isEmpty })
        #expect(b.records.flatMap(\.sets).allSatisfy { $0.parts == nil })
        #expect(a.records.map(\.workSetCount).reduce(0, +) > b.records.map(\.workSetCount).reduce(0, +))
        for (id, sets) in a.history {
            let basis = Fixture.catalog.resolve(id).loadBasis
            #expect(
                StrengthEstimator.current(sets, basis: basis, trust: a.trust)
                    == StrengthEstimator.current(b.history[id] ?? [], basis: basis, trust: b.trust), "\(id)")
        }
        #expect(a.records.count == b.records.count)
        for (recordA, recordB) in zip(a.records, b.records) {
            #expect(recordA.exercises.map(\.exerciseID) == recordB.exercises.map(\.exerciseID))
            for (logA, logB) in zip(recordA.exercises, recordB.exercises) {
                let exercise = Fixture.catalog.resolve(logA.exerciseID)
                #expect(
                    Calibration.observations(sets: logA.sets, exercise: exercise) == Calibration.observations(sets: logB.sets, exercise: exercise),
                    "\(recordA.title) \(logA.exerciseID)")
            }
        }
        #expect(a.trust == b.trust)
        let work = { (plan: SessionPlan) -> [String] in
            plan.items.flatMap(\.workSets).map { (set: SetPrescription) -> String in "\(set.loadKg ?? -1) × \(set.targetReps)" }
        }
        #expect(a.plans.map(work) == b.plans.map(work))
    }
}
