import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine
@testable import SQLiteStore

/// Numbers no control sets and no build has stored, which a damaged or hand-edited backup can hold. Each stopped the app
/// wherever it was read, at every launch, with the person's whole history behind it. They're read as something that can be
/// used, and the record stays as it came. Beside each, what there really is gives what it always has.
@Suite("Damaged stored values")
struct DamagedValuesTests {
    // MARK: Days a week

    /// The sessions the two whole weeks to a Sunday asked for.
    private func planned(daysPerWeek: Int) -> [Day] {
        var profile = Fixture.profile()
        // Past `init`, which allows one to seven, as decoding and Stadig Macro's stepper go.
        profile.schedule.daysPerWeek = daysPerWeek
        let today = Fixture.start.adding(days: 14)
        let state = LiftState(
            profile: profile, settings: LiftSettings(assessmentStart: Fixture.start), gym: .preset(.fullGym, unit: .kg), catalog: Fixture.catalog,
            today: today)
        return Analyst.adherenceItems(state, sessions: [], block: nil, today: today).filter { $0.kind == .session && $0.day < today }.map(\.day)
    }

    /// Stadig Macro's stepper goes from none to seven, and Stadig Lift's choices lie between.
    @Test func eachNumberOfDaysPlansThatMany() {
        #expect(Fixture.start.weekday == .monday)
        let weekdays = [[], [2], [0, 3], [0, 2, 4], [0, 1, 3, 4], [0, 1, 2, 4, 5], [0, 1, 2, 3, 4, 5], [0, 1, 2, 3, 4, 5, 6]]
        for (days, offsets) in weekdays.enumerated() {
            #expect(planned(daysPerWeek: days) == (offsets + offsets.map { $0 + 7 }).map { Fixture.start.adding(days: $0) }, "\(days)")
        }
    }

    @Test(arguments: [-1, -1_000_000_000, -9_007_199_254_740_991, .min]) func daysUnderNonePlanNone(days: Int) {
        #expect(planned(daysPerWeek: days).isEmpty)
    }

    // MARK: A block's weeks

    private let slot = SlotPlan(exerciseID: "barbell-back-squat", role: .main, sets: [3, 3, 4, 4], repRange: RepRange(5, 8), restSeconds: 180)

    private func block(loading: Int, deload: Int = 1) -> TrainingBlock {
        var block = TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 4)
        // Past `init`, which allows no fewer than one and none, as decoding does.
        block.loadingWeeks = loading
        block.deloadWeeks = deload
        return block
    }

    /// The scheduler makes blocks of three to seven weeks before the deload.
    @Test func everyWeekOfARealBlockIsThere() {
        for loading in Array(0...60) + [TrainingBlock.mostWeeks - 1] {
            let block = block(loading: loading)
            let weeks = (0..<loading).map(BlockWeek.loading)
            let sets = ProgramLayout.setsByWeek(slot, block: block)
            #expect(sets.map(\.week) == weeks + [.deload] && sets.map(\.sets) == weeks.indices.map { slot.sets(week: $0) } + [2], "\(loading)")
            #expect(ProgramLayout.weeks(of: block) == (loading == 0 ? [.loading(0)] : weeks) + [.deload], "\(loading)")
            #expect(PlanFacts.weekBars(block, today: Fixture.start, vacations: []).count == loading + 1, "\(loading)")
            #expect(calendar(block).map(\.start) == (0...loading).map { Fixture.start.adding(weeks: $0) }, "\(loading)")
        }
    }

    private func calendar(_ block: TrainingBlock) -> [ProgramLayout.CalendarWeek] {
        ProgramLayout.calendar(block: block, trainingDays: [.monday], trained: [], vacations: [], today: Fixture.start)
    }

    /// The trip's end is any day a calendar goes to, and a block runs on through it. That's its deload, one week however long,
    /// and the calendar has the first ten years of it.
    @Test func aBlockAFarOffTripStretchesKeepsItsWeeks() {
        let trip = DayRange(Fixture.start.adding(weeks: 4), Day(year: 2099, month: 12, day: 31))
        let stretched = BlockScheduler.reflow(block(loading: 4), vacations: [trip])
        #expect(stretched.end >= trip.end && stretched.weeksTotal == 5)
        #expect(PlanFacts.weekBars(stretched, today: Fixture.start, vacations: []).map(\.deload) == [false, false, false, false, true])
        #expect(calendar(stretched).count == TrainingBlock.mostWeeks)
    }

    /// The deload's day or the end's makes a block any length by itself, whatever its weeks say.
    @Test(arguments: [4, 100_000], [(false, true), (true, false), (true, true)])
    func aBlockWithADayThousandsOfYearsOffIsStillDrawn(loading: Int, far: (deload: Bool, end: Bool)) {
        let day = Day(year: 9999, month: 12, day: 31)
        var block = block(loading: loading)
        if far.deload { block.deloadStart = day }
        if far.end { block.endOverride = day }
        let bars = PlanFacts.weekBars(block, today: Fixture.start, vacations: [])
        #expect(bars.count == min(loading, TrainingBlock.mostWeeks) + 1 && bars.first?.current == true && bars.last?.deload == true)
        let rows = calendar(block)
        #expect(rows.count == TrainingBlock.mostWeeks && rows[0].days[0].isToday && rows[0].week == .loading(0))
    }

    /// Past what `init` allows: loading weeks, deload weeks.
    @Test(arguments: [(-1, 1), (-9_007_199_254_740_991, 1), (1_000_000_000, 1), (9_007_199_254_740_991, 1), (4, 1_000_000_000), (4, -1)])
    func aBlockOfNoSuchLengthIsStillDrawn(loading: Int, deload: Int) {
        let block = block(loading: loading, deload: deload)
        let most = TrainingBlock.mostWeeks
        #expect((1...most + 1).contains(ProgramLayout.setsByWeek(slot, block: block).count))
        #expect((1...most + 1).contains(ProgramLayout.weeks(of: block).count))
        // One with no days of its own has no bars. Its calendar has the row it would begin in.
        #expect((block.end < block.start ? 0...0 : 1...most + 1).contains(PlanFacts.weekBars(block, today: Fixture.start, vacations: []).count))
        #expect((1...most).contains(calendar(block).count))
    }

    /// What's planned for a block goes week by week too: which sets are styled, a day refitted, and a new block like it.
    @Test(arguments: [-1, 1_000_000_000]) func aBlockOfNoSuchLengthIsStillPlanned(loading: Int) throws {
        let fixture = try StyledDay()
        var mesocycle = fixture.mesocycle
        mesocycle.block.loadingWeeks = loading
        let styles = SetStyles.byWeek(
            fixture.day, of: mesocycle, catalog: Fixture.catalog, experience: .intermediate, settings: LiftSettings(),
            history: fixture.context.history)
        #expect(styles.values.flatMap(\.keys).allSatisfy { (0..<TrainingBlock.mostWeeks).contains($0) })
        var input = Fixture.input(Fixture.profile())
        input.loadingWeeks = loading
        #expect(ProgramGenerator.refit(fixture.day, minutes: 30, input: input).strengthSlots.isEmpty == false)
        let slots = ProgramGenerator.generate(input).days.flatMap(\.strengthSlots)
        #expect(!slots.isEmpty && slots.allSatisfy { (1...TrainingBlock.mostWeeks).contains($0.sets.count) })
    }

    // MARK: A gym's bar and plates

    /// No control sets a gym's bar or its plates: they're the unit's, 20 kg or 45 lb. The other bars are the equipment's own.
    @Test(arguments: WeightUnit.allCases) func aRealGymsLoadsAreItsBarAndPairsOfPlates(unit: WeightUnit) throws {
        let gym = Gym.preset(.fullGym, unit: unit)
        let kg = unit == .kg
        #expect(gym.barWeight == (kg ? 20 : 45) && gym.plates.min() == (kg ? 1.25 : 2.5))
        let pair = kg ? 2.5 : 5.0
        let bars: [(Equipment, Double)] = [
            (.barbell, kg ? 20 : 45), (.ezBar, kg ? 10 : 25), (.trapBar, kg ? 25 : 55), (.smith, 0), (.plateLoaded, 0),
        ]
        let most = unit.fromKilograms(GymIncrements.maximumLoadKg)
        for (equipment, bar) in bars {
            let increments = gym.increments(for: equipment)
            #expect(increments.usualStep == pair && increments.barKg == unit.toKilograms(bar))
            for limit in [0, bar, 60, 100, 302.5, most, most * 2, .infinity] {
                let loads = Array(stride(from: bar, through: max(bar, min(limit, most * 2)) + 0.02, by: pair))
                #expect(increments.loads(upTo: limit) == loads, "\(equipment) \(limit)")
            }
            for load in stride(from: bar, through: 400, by: pair) {
                #expect(increments.platesPerSide(unit.toKilograms(load))?.reduce(0, +) == (load - bar) / 2, "\(equipment) \(load)")
            }
        }
        #expect(gym.increments(for: .bodyweight).loads(upTo: 20) == Array(stride(from: 0, through: 20, by: pair / 2)))
    }

    /// A lighter or a heavier bar than the usual one is still the gym's.
    @Test(arguments: [0, 2.5, 7.5, 15, 25, 35, 100, 2_995]) func anyBarThereCouldBeIsUsed(bar: Double) {
        var gym = Gym.preset(.fullGym, unit: .kg)
        gym.barWeight = bar
        let increments = gym.increments(for: .barbell)
        #expect(increments.barKg == bar && increments.loads(upTo: bar + 5) == [bar, bar + 2.5, bar + 5])
    }

    @Test(arguments: [1e300, -1e300, 9_007_199_254_740_991, -9_007_199_254_740_991, -1_000_000_000, -1, 3_001, .infinity, .nan])
    func aBarNoGymHasIsTheUsualOne(bar: Double) {
        let usual = Gym.preset(.fullGym, unit: .kg)
        var gym = usual
        gym.barWeight = bar
        for equipment in [Equipment.barbell, .ezBar, .smith] { same(gym.increments(for: equipment), usual.increments(for: equipment)) }
        #expect(Warmup.plateRamp(to: 100, reps: 5, increments: gym.increments(for: .barbell))?.isEmpty == false)
        for lift in ["barbell-back-squat", "trap-bar-deadlift"] { #expect(firstLoad(lift, in: gym) == firstLoad(lift, in: usual), "\(lift)") }
    }

    /// The load the logger starts a lift never done at, for someone it knows nothing of: from the gym's bar.
    private func firstLoad(_ id: String, in gym: Gym) -> Double {
        let exercise = Fixture.catalog.resolve(id)
        let item = LiveItem(plan: DockSupport.item(id, [DockSupport.set(.working, nil, 8)], block: .main))
        return StartingLoad.forSet(
            item.sets[0], at: 0, of: item, exercise: exercise, increments: gym.increments(for: exercise), lastLoadKg: nil, bodyweightKg: nil,
            profile: nil, gymUnit: gym.unit)
    }

    @Test(arguments: [1e300, -1e300, 9_007_199_254_740_991, -9_007_199_254_740_991, 0, -1, 3_001, .infinity, .nan])
    func aPlateNoGymHasIsLeftOut(plate: Double) {
        let usual = Gym.preset(.fullGym, unit: .kg)
        var gym = usual
        gym.plates.insert(plate, at: 0)
        for equipment in [Equipment.barbell, .plateLoaded, .bodyweight] { same(gym.increments(for: equipment), usual.increments(for: equipment)) }
        gym.plates = [plate]
        #expect(gym.increments(for: .barbell).usualStep == nil && gym.increments(for: .barbell).loads(upTo: 100) == [20])
        #expect(Warmup.plateRamp(to: 100, reps: 5, increments: gym.increments(for: .barbell)) == nil)
    }

    /// A hundredth is the least a step can be typed as, and loads are in whole ones.
    @Test(arguments: [0.01, 0.5, 1.25, 2, 5, 20]) func anyStepThereCouldBeIsUsed(step: Double) {
        let expected = (1...10).map { (Double($0) * step * 100).rounded() / 100 }
        for increments in moving(by: step) { #expect(Array(increments.loads(upTo: step * 10).filter { $0 > 0 }.prefix(10)) == expected) }
    }

    /// The smaller it is the more loads there are: at 1e-9 the plan never came. These are small enough to tell and soon done.
    @Test(arguments: [0.0099, 0.004, 1e-5]) func aStepTooSmallToSeeIsNone(step: Double) {
        for (increments, none) in zip(moving(by: step), moving(by: 0)) {
            #expect(increments.loads(upTo: 40) == none.loads(upTo: 40) && increments.round(21.4, down: false) == none.round(21.4, down: false))
        }
    }

    /// The dumbbells', the stack's, and an exercise's own.
    private func moving(by step: Double) -> [GymIncrements] {
        var gym = Gym.preset(.fullGym, unit: .kg)
        gym.dumbbellStep = step
        gym.dumbbellMax = 200
        gym.machineStep = step
        return [gym.increments(for: .dumbbell), gym.increments(for: .cable)]
            + [Equipment.dumbbell, .cable, .bodyweight].map { GymIncrements(gym: gym, equipment: $0, exerciseStep: step) }
    }

    private func same(_ increments: GymIncrements, _ usual: GymIncrements) {
        #expect(increments.loads(upTo: 200) == usual.loads(upTo: 200) && increments.usualStep == usual.usualStep && increments.barKg == usual.barKg)
        #expect(increments.round(101, down: false) == usual.round(101, down: false) && increments.around(100) == usual.around(100))
        #expect(increments.platesPerSide(100) == usual.platesPerSide(100) && increments.step(100, direction: 1) == usual.step(100, direction: 1))
    }

    // MARK: A session's minutes

    private func minutes(from start: Date, to end: Date) -> Int { SessionRecord(start: start, end: end, title: "Upper A").minutes }

    @Test func everySecondOfARealSessionCounts() {
        let start = Fixture.start.at(hour: 17, minute: 0)
        let wrong = (0...2 * 86_400).filter { minutes(from: start, to: start.addingTimeInterval(Double($0))) != max(1, $0 / 60) }
        #expect(wrong.isEmpty)
        #expect(minutes(from: start, to: start.addingTimeInterval(-3_600)) == 1)
        #expect(minutes(from: start, to: start.addingTimeInterval(366 * 86_400)) == 366 * 1_440)
    }

    /// As milliseconds since 1970, the way records keep them. A thousand of them still add up to a whole number of 32 bits, which
    /// is all some phones and watches have.
    @Test(arguments: [1e300, -1e300, 9e18, -9e18]) func aSessionPastAnyDateStillHasItsMinutes(milliseconds: Double) {
        let start = Fixture.start.at(hour: 17, minute: 0)
        let far = Date(timeIntervalSince1970: milliseconds / 1000)
        #expect((1...1_000_000).contains(minutes(from: start, to: far)))
        #expect((1...1_000_000).contains(minutes(from: far, to: start)))
        #expect(minutes(from: far, to: far) == 1)
    }

    // MARK: A whole backup

    /// The made-up backup with the value in it, restored and read as the app does at launch and on Today, Plan, Program and
    /// History. What goes back out is each record as it came, the value too.
    @Test(arguments: [
        (#""daysPerWeek" : 4"#, #""daysPerWeek" : -1"#), (#""loadingWeeks" : 4"#, #""loadingWeeks" : -1"#),
        (#""loadingWeeks" : 4"#, #""loadingWeeks" : 1000000000"#), (#""barWeight" : 20"#, #""barWeight" : 1e+300"#),
        (#""barWeight" : 20"#, #""barWeight" : -9007199254740991"#), (#""end" : 1792432860000"#, #""end" : 1e+300"#),
        (#""start" : 1792429200000"#, #""start" : -1e+300"#),
    ]) func theAppRunsOnItAndKeepsItAsItCame(value: String, damaged: String) throws {
        let text = try #require(String(data: SavedJSON.fixture("Backups/ios.liftbackup"), encoding: .utf8))
        #expect(text.contains(value))
        let backup = Data(text.replacingOccurrences(of: value, with: damaged).utf8)
        let database = try RecordDatabase.inMemory()
        try database.importBackup(backup, app: .liftTrack)

        let today = Day(year: 2026, month: 10, day: 20)
        let settings = LiftReading.settings(try database.all(LiftSettings.self))
        let profile = try #require(LiftReading.profile(database.all(ProfileRecord.self)))
        let gym = LiftReading.gym(try database.all(Gym.self), settings: settings, profile: profile, units: profile.units).gym
        let mesocycles = LiftReading.mesocycles(try database.all(Mesocycle.self))
        let sessions = LiftReading.sessions(try database.all(SessionRecord.self))
        #expect(sessions.count == 2)
        let mesocycle = try #require(mesocycles.first)
        let state = LiftState(
            profile: profile, settings: settings, gym: gym, catalog: Fixture.catalog, sessions: sessions, mesocycles: mesocycles, today: today)
        let analysis = Analyst.analyse(state)
        _ = try SystemJSON.encoder().encode(Analyst.summary(state, analysis))
        #expect(Export.files(state).count == 6)
        #expect(HistoryRow.rows(sessions: sessions, activities: [], catalog: Fixture.catalog, trust: analysis.trust).count == 2)
        let snapshot = LiftSnapshot(
            profile: profile, settings: settings, gym: gym, catalog: Fixture.catalog, mesocycles: mesocycles, nutrition: nil, analysis: analysis,
            bodyweightKg: state.effectiveBodyweight, today: today)
        for day in mesocycle.days { _ = snapshot.setLines(for: day, of: mesocycle) }
        #expect(ProgramLayout.weekLoads(mesocycle).contains(1))
        _ = snapshot.plan(minutes: 30)

        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try database.exportBackup(app: .liftTrack, created: today.date(), to: folder.appending(path: "backup"))
        let written = try payloads(Data(contentsOf: folder.appending(path: "backup")))
        #expect(try written == payloads(backup))
        #expect(try written != payloads(Data(text.utf8)), "the value is still in it")
    }

    /// Each record's payload as one line of JSON.
    private func payloads(_ backup: Data) throws -> [String] {
        let file = try #require(try JSONSerialization.jsonObject(with: backup) as? [String: Any])
        return try #require(file["records"] as? [[String: Any]]).compactMap { $0["payload"] }.map { payload in
            String(decoding: try JSONSerialization.data(withJSONObject: payload, options: .sortedKeys), as: UTF8.self)
        }.sorted()
    }
}
