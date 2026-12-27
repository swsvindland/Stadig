import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the iPad and Mac screens are built from: the block laid out week by week, an exercise's own
/// history, the History table's rows, and a session reordered by dragging.
@Suite("Program layout")
struct ProgramLayoutTests {
    @Test func setsRunWeekByWeekThenTheDeload() throws {
        let block = TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 4)
        let slot = SlotPlan(exerciseID: "barbell-back-squat", role: .main, sets: [3, 3, 4, 4], repRange: RepRange(5, 8), restSeconds: 180)
        let weeks = ProgramLayout.setsByWeek(slot, block: block)
        #expect(weeks.map(\.sets) == [3, 3, 4, 4, 2])
        #expect(weeks.map(\.isDeload) == [false, false, false, false, true])
        #expect(ProgramLayout.summary(weeks) == "3·3·4·4 · 2")

        // A plan shorter than the block repeats its last week; an odd last week rounds the deload up.
        let short = SlotPlan(exerciseID: "db-curl", role: .accessory, sets: [3], repRange: RepRange(10, 15), restSeconds: 60)
        #expect(ProgramLayout.setsByWeek(short, block: block).map(\.sets) == [3, 3, 3, 3, 2])
        // Drills and conditioning aren't counted in sets.
        let drill = SlotPlan(exerciseID: "hip-90-90", role: .mobility, sets: [], repRange: RepRange(1, 1), restSeconds: 0)
        #expect(ProgramLayout.setsByWeek(drill, block: block).isEmpty)
    }

    @Test func theDeloadHalvesSetsAsTheSessionPrescribesThem() throws {
        // The program's deload column must say what the deload session will actually give.
        let exercise = try #require(Fixture.catalog["barbell-bench-press"])
        let history = (0..<3).map { week in
            LoggedSet(
                exerciseID: exercise.id, date: Fixture.start.adding(weeks: week).date(), kind: .working, loadKg: 90, reps: 6,
                targetReps: 6, rating: .orange)
        }
        for lastWeek in 1...6 {
            let context = ProgressionContext(
                exercise: exercise, increments: Gym.preset(.fullGym, unit: .kg).increments(for: exercise.equipment),
                trust: TrustState(prior: 0.5), phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history)
            let deload = Progression.prescribe(SlotTarget(sets: lastWeek, repRange: RepRange(5, 8), targetRIR: 2, deload: true), context)
            #expect(deload.sets.count == ProgramLayout.deloadSets(lastLoadingWeek: lastWeek), "\(lastWeek) sets")
        }
    }

    @Test func theCalendarMarksTrainingDaysVacationsTheDeloadAndToday() throws {
        // Starts on a Monday: four loading weeks, then the deload.
        let block = TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 4)
        let trainingDays: Set<Weekday> = [.monday, .wednesday, .friday]
        let trained: Set<Day> = [Fixture.start, Fixture.start.adding(days: 2)]
        let away = DayRange(Fixture.start.adding(days: 14), Fixture.start.adding(days: 18))
        let today = Fixture.start.adding(days: 9)
        let weeks = ProgramLayout.calendar(block: block, trainingDays: trainingDays, trained: trained, vacations: [away], today: today)
        #expect(weeks.count == 5)
        #expect(weeks.allSatisfy { $0.days.count == 7 })
        #expect(weeks.map(\.week) == [.loading(0), .loading(1), .loading(2), .loading(3), .deload])
        let days = weeks.flatMap(\.days)
        #expect(days.filter(\.isToday).map(\.day) == [today])
        #expect(days.filter(\.trained).map(\.day) == Array(trained).sorted())
        // No training expected on a vacation day, even a Monday.
        #expect(days.first { $0.day == away.start }?.vacation == true)
        #expect(days.first { $0.day == away.start }?.training == false)
        #expect(days.filter(\.training).allSatisfy { trainingDays.contains($0.day.weekday) && !$0.vacation })
        // The check-in is the deload's last day.
        #expect(days.filter(\.checkIn).map(\.day) == [block.end])
    }

    /// A four-week block of one day, bench then row, with week one done and week two's session next.
    private func ledgerFixture() -> (Mesocycle, PlannedDay, SlotPlan, SlotPlan, SessionRecord) {
        let bench = SlotPlan(exerciseID: "barbell-bench-press", role: .main, sets: [3, 3, 4], repRange: RepRange(5, 8), restSeconds: 150)
        let row = SlotPlan(exerciseID: "barbell-row", role: .main, sets: [3], repRange: RepRange(6, 10), restSeconds: 150)
        let day = PlannedDay(name: "Upper A", focus: .upper, blocks: [SessionBlockPlan(kind: .main, minutes: 30, slots: [bench, row])])
        let m = Mesocycle(
            block: TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 3), split: .upperLower, days: [day], priorities: [],
            rationale: Rationale(headline: ""), minutesPerSession: 60, phase: .assumedMaintenance)
        let start = Fixture.start.adding(days: 1).date().addingTimeInterval(18 * 3600)
        let sets = [(70.0, 7, SetRating.orange), (70, 7, .orange), (70, 6, .red)].map { load, reps, rating in
            LoggedSet(exerciseID: bench.exerciseID, date: start, loadKg: load, reps: reps, rating: rating)
        }
        let warmup = LoggedSet(exerciseID: bench.exerciseID, date: start, kind: .warmup, loadKg: 40, reps: 5)
        let record = SessionRecord(
            start: start, end: start.addingTimeInterval(3600), title: "Upper A", mesocycleID: m.id, dayID: day.id,
            exercises: [ExerciseLog(slotID: bench.id, exerciseID: bench.exerciseID, sets: [warmup] + sets)])
        return (m, day, bench, row, record)
    }

    @Test func theLedgerShowsWhatWasDoneWhatsNextAndWhatsToCome() throws {
        let (m, day, bench, _, record) = ledgerFixture()
        let today = Fixture.start.adding(days: 8)
        let next = SessionPlan(
            day: today, title: "Upper A", mesocycleID: m.id, dayID: day.id, week: 1, deload: false, checkIn: false, assessment: false,
            minimumEffectiveDose: false,
            items: [
                PlannedItem(
                    slotID: bench.id, block: .main, exerciseID: bench.exerciseID, role: .main,
                    sets: [SetPrescription(kind: .warmup, loadKg: 40, targetReps: 5, targetRIR: 4)]
                        + Array(repeating: SetPrescription(kind: .working, loadKg: 72.5, targetReps: 6, targetRIR: 2), count: 3),
                    repRange: bench.repRange, rest: RestPlan(target: 150, minimum: 90, heartRateGuided: false))
            ], notes: [], quests: [])
        let cells = ProgramLayout.ledger(slot: bench, day: day, of: m, records: [record], next: next, today: today)
        #expect(cells.map(\.week) == [.loading(0), .loading(1), .loading(2), .deload])
        #expect(cells.map(\.state) == [.done, .next, .planned, .planned])
        // Done: the work sets only, the heaviest one's reps and load, each set's rating in order.
        #expect(cells[0].sets == 3)
        #expect(cells[0].reps == "7")
        #expect(cells[0].loadKg == 70)
        #expect(cells[0].ratings == [.orange, .orange, .red])
        // Next: today's work sets and load, against the week before.
        #expect(cells[1].sets == 3)
        #expect(cells[1].reps == "6")
        #expect(cells[1].loadKg == 72.5)
        #expect(cells[1].changeKg == 2.5)
        // To come: the block's sets and rep range, and no load: that's worked out on the day.
        #expect(cells[2].sets == 4)
        #expect(cells[2].reps == "5–8")
        #expect(cells[2].loadKg == nil)
        #expect(cells[3].sets == 2)

        let weeks = ProgramLayout.ledger(day: day, of: m, records: [record], next: next, today: today)
        #expect(weeks.map(\.done) == [record.day, nil, nil, nil])
        #expect(weeks.map(\.isNext) == [false, true, false, false])
        #expect(weeks.allSatisfy { !$0.missed })
    }

    /// Another exercise in the lift's place, 50 lb or 25 kg a hand: neither its sets nor its load are the lift's, and nothing's
    /// compared with the week before.
    @Test(arguments: [(WeightUnit.lb, 50.0), (.kg, 25)]) func aStandInsNumbersArentTheLifts(unit: WeightUnit, load: Double) throws {
        let (m, day, bench, _, record) = ledgerFixture()
        let today = Fixture.start.adding(days: 8)
        func cells(_ exerciseID: String, slot: UUID? = nil) -> [ProgramLayout.LedgerCell] {
            let set = SetPrescription(kind: .working, loadKg: unit.toKilograms(load), targetReps: 11, targetRIR: 2)
            let next = SessionPlan(
                day: today, title: "Upper A", mesocycleID: m.id, dayID: day.id, week: 1, deload: false, checkIn: false, assessment: false,
                minimumEffectiveDose: false,
                items: [
                    PlannedItem(
                        slotID: slot ?? bench.id, block: .main, exerciseID: exerciseID, role: .main, sets: [set, set], repRange: bench.repRange,
                        rest: RestPlan(target: 150, minimum: 90, heartRateGuided: false))
                ], notes: [], quests: [])
            return ProgramLayout.ledger(slot: bench, day: day, of: m, records: [record], next: next, today: today)
        }
        let own = cells(bench.exerciseID)[1]
        #expect(own.state == .next && own.sets == 2 && own.reps == "11" && own.loadKg == unit.toKilograms(load))
        // As the weeks after it: the block's sets and rep range, and no load.
        let cell = cells("db-bench-press")[1]
        #expect(cell.state == .planned && cell.sets == 3 && cell.reps == "5–8" && cell.loadKg == nil)
        #expect(cell.change(unit: unit) == nil && cell.share(ofEstimateKg: 90, basis: .external) == nil)
        #expect(cells("db-bench-press").map(\.state) == [.done, .planned, .planned, .planned])
        #expect(cells(bench.exerciseID, slot: UUID())[1] == cell, "the same lift in another slot of the day has numbers of its own")
    }

    @Test func aWeekGoneWithoutTheDayIsMissedAndASlotLeftOutToo() throws {
        let (m, day, bench, row, record) = ledgerFixture()
        // Week three, nothing done in week two, and another day is next.
        let today = Fixture.start.adding(days: 15)
        let cells = ProgramLayout.ledger(slot: bench, day: day, of: m, records: [record], next: nil, today: today)
        #expect(cells.map(\.state) == [.done, .missed, .planned, .planned])
        // The session in week one never got to the row.
        let rows = ProgramLayout.ledger(slot: row, day: day, of: m, records: [record], next: nil, today: today)
        #expect(rows.map(\.state) == [.missed, .missed, .planned, .planned])
        #expect(ProgramLayout.ledger(day: day, of: m, records: [record], next: nil, today: today).map(\.missed) == [false, true, false, false])
        // The rulers over the weeks: the heaviest week is the whole, the deload about half.
        let loads: [Double] = [6 / 7, 6 / 7, 1, 4 / 7]
        #expect(ProgramLayout.weekLoads(m) == loads)
    }

    @Test func aBlockCutShortLeavesItsLastDaysOutside() throws {
        var block = TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 4)
        block.endOverride = Fixture.start.adding(days: 30)
        let weeks = ProgramLayout.calendar(block: block, trainingDays: [.monday], trained: [], vacations: [], today: Fixture.start)
        let last = try #require(weeks.last)
        #expect(last.days.filter(\.inBlock).map(\.day).last == block.end)
        #expect(last.days.filter { !$0.inBlock }.allSatisfy { !$0.training })
    }

    @Test("The calendar names no week of the block twice: a row takes the first of its days' weeks not named above, or none")
    func theCalendarNamesNoWeekTwice() {
        func rows(_ block: TrainingBlock) -> [ProgramLayout.CalendarWeek] {
            ProgramLayout.calendar(block: block, trainingDays: [.monday], trained: [], vacations: [], today: block.start)
        }
        func from(_ day: Int, kind: BlockKind = .standard, loadingWeeks: Int = 5) -> TrainingBlock {
            BlockScheduler.aligned(
                TrainingBlock(
                    kind: kind, start: Day(year: 2026, month: 11, day: day), loadingWeeks: loadingWeeks, deloadWeeks: kind == .assessment ? 0 : 1))
        }
        let loading: [BlockWeek?] = (0..<5).map(BlockWeek.loading)
        // From a Friday, week 5's three days more share a row with the deload's first four.
        let friday = from(6)
        #expect(rows(friday).map(\.week) == loading + [.deload, nil])
        // The rows are still seven days each from the block's first, for as long as it runs.
        #expect(rows(friday).flatMap(\.days).map(\.day) == DayRange(friday.start, friday.start.adding(days: 48)).days)
        #expect(rows(friday).flatMap(\.days).filter(\.inBlock).map(\.day) == friday.range.days)
        // From a Thursday, week 5's row has the deload's first days, and the deload is named on its own.
        #expect(rows(from(5)).map(\.week) == loading + [.deload])
        #expect(rows(from(2)).map(\.week) == loading + [.deload])
        // An assessment's days more have no name of their own.
        #expect(rows(from(6, kind: .assessment, loadingWeeks: 4)).map(\.week) == Array(loading.prefix(4)) + [nil])
        // A deload two weeks long is named on its first row.
        var long = from(2)
        long.endOverride = long.end.adding(days: 7)
        #expect(rows(long).map(\.week) == loading + [.deload, nil])
    }
}

@Suite("An exercise's own history")
struct ExerciseRecordTests {
    func set(_ day: Day, hour: Double = 18, load: Double, reps: Int, kind: SetKind = .working, rating: SetRating? = .orange) -> LoggedSet {
        LoggedSet(
            exerciseID: "barbell-bench-press", date: day.date().addingTimeInterval(hour * 3600), kind: kind, loadKg: load, reps: reps,
            targetReps: reps, rating: rating, bodyweightKg: 80)
    }

    @Test func sessionsBestSetsAndTheTrend() throws {
        let exercise = try #require(Fixture.catalog["barbell-bench-press"])
        let trust = TrustState(prior: 0.5)
        let sets = [
            set(Fixture.start, load: 60, reps: 5, kind: .warmup, rating: nil), set(Fixture.start, load: 80, reps: 6),
            set(Fixture.start, load: 80, reps: 6),
            set(Fixture.start.adding(days: 7), load: 82.5, reps: 6), set(Fixture.start.adding(days: 7), load: 82.5, reps: 5),
            set(Fixture.start.adding(days: 14), load: 85, reps: 6),
            // Another exercise's set never counts.
            LoggedSet(exerciseID: "barbell-back-squat", date: Fixture.start.date(), kind: .working, loadKg: 140, reps: 5, rating: .orange),
        ]
        let record = ExerciseRecord.of(sets, exercise: exercise, trust: trust)
        #expect(record.sessions == 3)
        #expect(record.lastDone == Fixture.start.adding(days: 14))
        #expect(record.trend.map(\.day) == [Fixture.start, Fixture.start.adding(days: 7), Fixture.start.adding(days: 14)])
        #expect(record.trend.map(\.e1rm) == record.trend.map(\.e1rm).sorted())
        // One best set per session, best first: the heaviest day leads, and the warm-up never shows.
        #expect(record.bestSets.map(\.set.loadKg) == [85, 82.5, 80])
        #expect(record.bestSets.allSatisfy { $0.set.kind != .warmup })
        let change = try #require(record.change)
        #expect(change > 0)
        #expect(
            record.current
                == StrengthEstimator.current(sets.filter { $0.exerciseID == exercise.id && $0.kind != .warmup }, basis: .external, trust: trust))
    }

    @Test func nothingDoneYetIsEmpty() throws {
        let exercise = try #require(Fixture.catalog["barbell-bench-press"])
        let record = ExerciseRecord.of([], exercise: exercise, trust: TrustState(prior: 0.5))
        #expect(record.isEmpty)
        #expect(record.trend.isEmpty && record.bestSets.isEmpty && record.current == nil && record.change == nil)
    }

    @Test func theLineInOneSentence() throws {
        let exercise = try #require(Fixture.catalog["barbell-bench-press"])
        let trust = TrustState(prior: 0.5)
        // Six weeks from the first session to the last, the estimate rising.
        let rising = [
            set(Fixture.start, load: 80, reps: 6), set(Fixture.start.adding(days: 21), load: 82.5, reps: 6),
            set(Fixture.start.adding(days: 42), load: 85, reps: 6),
        ]
        let record = ExerciseRecord.of(rising, exercise: exercise, trust: trust)
        let movement = try #require(record.movement)
        #expect(movement.days == 42)
        #expect(movement.kg == (record.current ?? 0) - (record.trend.first?.e1rm ?? 0))
        let kg = (movement.kg / 0.5).rounded() * 0.5
        #expect(record.trendSentence(unit: .kg) == "Up \(kg.formatted(.number.precision(.fractionLength(0...1)))) kg in 6 weeks")
        #expect(record.trendSentence(unit: .lb)?.hasPrefix("Up ") == true)
        #expect(record.trendSentence(unit: .lb)?.hasSuffix(" lb in 6 weeks") == true)

        // The current estimate is the best of the last three sessions, so one off day reads as level and
        // three lighter ones as down; the same set again reads as level.
        let offDay = ExerciseRecord.of(
            [set(Fixture.start, load: 85, reps: 6), set(Fixture.start.adding(days: 10), load: 75, reps: 6)], exercise: exercise, trust: trust)
        #expect(offDay.trendSentence(unit: .kg) == "Level over 10 days")
        let falling = ExerciseRecord.of(
            [0, 7, 14, 21].map { set(Fixture.start.adding(days: $0), load: $0 == 0 ? 85 : 75, reps: 6) }, exercise: exercise, trust: trust)
        #expect(falling.trendSentence(unit: .kg)?.hasPrefix("Down ") == true)
        #expect(falling.trendSentence(unit: .kg)?.hasSuffix(" kg in 3 weeks") == true)
        let level = ExerciseRecord.of(
            [set(Fixture.start, load: 80, reps: 6), set(Fixture.start.adding(days: 120), load: 80, reps: 6)], exercise: exercise, trust: trust)
        #expect(level.trendSentence(unit: .kg) == "Level over 4 months")

        // One session isn't a line yet; nothing at all says nothing.
        let once = ExerciseRecord.of([set(Fixture.start, load: 80, reps: 6)], exercise: exercise, trust: trust)
        #expect(once.movement == nil)
        #expect(once.trendSentence(unit: .kg) == "One session so far: the line starts with the next.")
        #expect(ExerciseRecord.of([], exercise: exercise, trust: trust).trendSentence(unit: .kg) == nil)
    }

    @Test func spansReadInTheirOwnUnit() {
        #expect(ExerciseRecord.span(days: 1) == "1 day")
        #expect(ExerciseRecord.span(days: 13) == "13 days")
        #expect(ExerciseRecord.span(days: 14) == "2 weeks")
        #expect(ExerciseRecord.span(days: 84) == "12 weeks")
        #expect(ExerciseRecord.span(days: 91) == "3 months")
        #expect(ExerciseRecord.span(days: 365) == "12 months")
        #expect(ExerciseRecord.span(days: 730) == "2 years")
    }

    @Test func aMappedLiftScoresItsOwnEstimate() throws {
        let bench = try #require(Fixture.catalog["barbell-bench-press"])
        let trust = TrustState(prior: 0.5)
        let sets = [set(Fixture.start, load: 80, reps: 6), set(Fixture.start.adding(days: 7), load: 82.5, reps: 6)]
        let record = ExerciseRecord.of(sets, exercise: bench, trust: trust)
        let score = try #require(record.score(for: bench, bodyweightKg: 80, sex: .male))
        // The same number Progress gives the category when this is the only lift in it.
        let profile = StrengthEstimator.profile(
            history: [bench.id: sets], exercises: [bench.id: bench], trust: trust, bodyweightKg: 80, sex: .male, today: Fixture.start.adding(days: 7))
        #expect(abs(score - (profile[.horizontalPress]?.score ?? 0)) < 0.001)
        // Nothing the standards don't know, and nothing without an estimate.
        let curl = try #require(Fixture.catalog["db-curl"])
        #expect(ExerciseRecord.of([], exercise: bench, trust: trust).score(for: bench, bodyweightKg: 80, sex: .male) == nil)
        #expect(curl.strength == nil)
        #expect(record.score(for: curl, bodyweightKg: 80, sex: .male) == nil)
    }

    @Test func timedWorkRanksByRepsWithoutAnEstimate() throws {
        let plank = try #require(Fixture.catalog["plank"])
        let sets = [10, 30, 20].enumerated().map { index, reps in
            LoggedSet(exerciseID: plank.id, date: Fixture.start.adding(days: index * 7).date(), kind: .working, loadKg: 0, reps: reps)
        }
        let record = ExerciseRecord.of(sets, exercise: plank, trust: TrustState(prior: 0.5))
        #expect(record.sessions == 3)
        #expect(record.bestSets.map(\.set.reps) == [30, 20, 10])
        #expect(record.trend.isEmpty)
    }
}

@Suite("What a session moved")
struct EstimateMoveTests {
    func set(_ id: String, _ day: Day, load: Double, reps: Int, kind: SetKind = .working, rating: SetRating? = .orange) -> LoggedSet {
        LoggedSet(
            exerciseID: id, date: day.date().addingTimeInterval(18 * 3600), kind: kind, loadKg: load, reps: reps, targetReps: reps, rating: rating,
            bodyweightKg: 80)
    }

    @Test func aHeavierSessionMovesTheEstimateAndAMatchingOneDoesNot() throws {
        let trust = TrustState(prior: 0.5)
        let today = Fixture.start.adding(days: 21)
        let history = [
            "barbell-bench-press": [0, 7, 14].map { set("barbell-bench-press", Fixture.start.adding(days: $0), load: 80, reps: 6) },
            "barbell-row": [0, 7, 14].map { set("barbell-row", Fixture.start.adding(days: $0), load: 70, reps: 8) },
        ]
        let session = [
            set("barbell-bench-press", today, load: 60, reps: 5, kind: .warmup, rating: nil),
            set("barbell-bench-press", today, load: 82.5, reps: 6),
            // The row only matches what it did before.
            set("barbell-row", today, load: 70, reps: 8),
            // Nothing to move from: never done before.
            set("db-curl", today, load: 14, reps: 12),
        ]
        let moves = EstimateMove.moves(history: history, session: session, trust: trust) { Fixture.catalog[$0]?.loadBasis }
        #expect(moves.map(\.exerciseID) == ["barbell-bench-press"])
        let bench = try #require(moves.first)
        #expect(bench.beforeKg == StrengthEstimator.current(history["barbell-bench-press"] ?? [], basis: .external, trust: trust))
        #expect(bench.afterKg > bench.beforeKg)
        // A lighter day leaves the estimate where the recent best had it.
        let lighter = [set("barbell-bench-press", today, load: 75, reps: 6)]
        let none = EstimateMove.moves(history: history, session: lighter, trust: trust) { Fixture.catalog[$0]?.loadBasis }
        #expect(none.isEmpty)
    }
}

@Suite("History rows")
struct HistoryRowTests {
    @Test func sessionsAndActivitiesNewestFirstWithTheirColumns() throws {
        let catalog = Fixture.catalog
        let monday = Fixture.start.date().addingTimeInterval(18 * 3600)
        let bench = LoggedSet(exerciseID: "barbell-bench-press", date: monday, kind: .working, loadKg: 90, reps: 5, rating: .orange)
        let curl = LoggedSet(exerciseID: "db-curl", date: monday, kind: .working, loadKg: 16, reps: 12, rating: .orange)
        let warmup = LoggedSet(exerciseID: "barbell-bench-press", date: monday, kind: .warmup, loadKg: 120, reps: 1)
        let session = SessionRecord(
            start: monday, end: monday.addingTimeInterval(55 * 60), title: "Upper A",
            exercises: [
                ExerciseLog(exerciseID: "barbell-bench-press", sets: [warmup, bench]), ExerciseLog(exerciseID: "db-curl", sets: [curl]),
            ], device: "Mac")
        let bjj = ActivityLog(
            type: .bjj, start: monday.addingTimeInterval(86_400), minutes: 75, intensity: 7, source: .health(UUID(), sourceName: "Trail Log"))
        let rows = HistoryRow.rows(sessions: [session], activities: [bjj], catalog: catalog, trust: TrustState(prior: 0.5))
        #expect(rows.map(\.id) == [bjj.id, session.id])

        let lifting = try #require(rows.last)
        #expect(lifting.isSession && lifting.name == "Upper A" && lifting.minutes == 55)
        #expect(lifting.workSets == 2)
        #expect(lifting.source == "Mac")
        // The heaviest work by estimate, never a warm-up however heavy.
        #expect(lifting.topSet?.set.exerciseID == "barbell-bench-press")
        #expect(lifting.topSet?.set.loadKg == 90)
        #expect(lifting.topSetE1RM > 90)

        let outside = try #require(rows.first)
        #expect(!outside.isSession && outside.kind == .activity(.bjj))
        #expect(outside.workSets == 0 && outside.topSet == nil && outside.topSetE1RM == 0)
        #expect(outside.source == "Health · Trail Log" && outside.effort == 7)
    }

    @Test func searchMatchesTheNameAndTheExercises() throws {
        let start = Fixture.start.date()
        let session = SessionRecord(
            start: start, end: start.addingTimeInterval(3600), title: "Lower B",
            exercises: [ExerciseLog(exerciseID: "barbell-back-squat", sets: [])])
        let row = try #require(HistoryRow.rows(sessions: [session], activities: [], catalog: Fixture.catalog, trust: TrustState(prior: 0.5)).first)
        #expect(row.matches("lower"))
        #expect(row.matches("back squat"))
        #expect(row.matches(""))
        #expect(!row.matches("bench"))
    }
}

@Suite("Reordering a session")
struct ReorderTests {
    /// A session from a real day, its second and third items made a superset.
    func session() throws -> LiveSession {
        let profile = Fixture.profile()
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let context = PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(.fullGym, unit: .kg), profile: profile, settings: LiftSettings(),
            trust: TrustState(experience: .intermediate), phase: .assumedMaintenance, life: LifeModeEffects(), history: [:],
            bodyweightKg: 80, enduranceScore: 50, sessionIndexInWeek: 0)
        var live = LiveSession(plan: SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context), device: "Test")
        for index in live.items.indices { live.items[index].plan.supersetGroup = nil }
        try #require(live.items.count >= 4)
        live.items[1].plan.supersetGroup = 7
        live.items[2].plan.supersetGroup = 7
        return live
    }

    @Test func aDraggedExerciseLandsWhereItWasDropped() throws {
        var live = try session()
        let ids = live.items.map(\.id)
        let last = live.items.count - 1
        live.move(items: [last], to: 0)
        #expect(live.items.map(\.id) == [ids[last]] + ids.dropLast())
        // What's next follows the order: nothing is done yet, so the first item is.
        #expect(live.current?.item == 0)
        // Back again, to the end.
        live.move(items: [0], to: live.items.count)
        #expect(live.items.map(\.id) == ids)
    }

    @Test func aSupersetMovesWholeAndIsNeverSplit() throws {
        var live = try session()
        let pair = live.items.indices.filter { live.items[$0].plan.supersetGroup == 7 }
        let pairIDs = pair.map { live.items[$0].id }
        // Dragging one half takes the other with it, in order.
        live.move(items: [pair[1]], to: 0)
        #expect(Array(live.items.prefix(2).map(\.id)) == pairIDs)
        // Dropping something between the two lands it after the pair.
        let lastID = live.items[live.items.count - 1].id
        live.move(items: [live.items.count - 1], to: 1)
        #expect(Array(live.items.prefix(3).map(\.id)) == pairIDs + [lastID])
    }

    @Test func aRestCarriesOnAndNothingElseChanges() throws {
        var live = try session()
        live.rest = RestState(
            started: Date(), plan: RestPlan(target: 90, minimum: 60, heartRateGuided: false), itemID: live.items[0].id,
            endsAt: Date().addingTimeInterval(90), preSetHeartRate: nil, filler: nil)
        let before = live.items
        live.move(items: [live.items.count - 1], to: 1)
        #expect(live.rest != nil)
        #expect(Set(live.items.map(\.id)) == Set(before.map(\.id)))
        #expect(live.items.count == before.count)
        // A drop where it already was changes nothing.
        let order = live.items.map(\.id)
        let stamp = live.updatedAt
        live.move(items: [2], to: 2)
        #expect(live.items.map(\.id) == order && live.updatedAt == stamp)
    }
}
