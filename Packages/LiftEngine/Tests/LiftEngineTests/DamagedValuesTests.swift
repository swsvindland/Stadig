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

    @Test(arguments: [-1, -1_000_000_000, .min]) func daysUnderNonePlanNone(days: Int) {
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
    @Test(arguments: [(-1, 1), (-2_000_000_000, 1), (1_000_000_000, 1), (2_000_000_000, 1), (4, 1_000_000_000), (4, -1)])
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

    /// Under a hundredth it's the usual one, too: a warm-up starts from the empty bar, and what's lifted is divided by.
    @Test(arguments: [1e-300, 0.0099]) func aBarOfNextToNothingIsTheUsualOne(bar: Double) {
        var gym = Gym.preset(.fullGym, unit: .kg)
        gym.barWeight = bar
        #expect(gym.increments(for: .barbell).barKg == 20)
    }

    /// The warm-up puts on a pair more each set until it's at the work, which no number of these is.
    @Test(arguments: [1e-300, 0.0099]) func aPlateOfNextToNothingIsLeftOut(plate: Double) throws {
        let squat = Fixture.catalog.resolve("hack-squat")
        var gym = Gym.preset(.fullGym, unit: .kg)
        let usual = Warmup.plateRamp(to: 120, reps: 8, increments: gym.increments(for: squat))
        #expect(usual?.isEmpty == false)
        gym.plates.append(plate)
        #expect(Warmup.plateRamp(to: 120, reps: 8, increments: gym.increments(for: squat)) == usual)
        gym.plates = [plate]
        try #require(gym.increments(for: squat).plates.isEmpty)
        #expect(Warmup.plateRamp(to: 120, reps: 8, increments: gym.increments(for: squat)) == nil)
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

    /// As milliseconds since 1970, the way records keep them. Their seconds are a whole number of 32 bits, which is all some
    /// phones and watches have.
    @Test(arguments: [1e300, -1e300, 9e18, -9e18]) func aSessionPastAnyDateStillHasItsMinutes(milliseconds: Double) {
        let start = Fixture.start.at(hour: 17, minute: 0)
        let far = Date(timeIntervalSince1970: milliseconds / 1000)
        #expect((1...1_000_000).contains(minutes(from: start, to: far)))
        #expect((1...1_000_000).contains(minutes(from: far, to: start)))
        #expect(minutes(from: far, to: far) == 1)
    }

    // MARK: Heart rate

    @Test(arguments: [0, 38.5, 139.9, 220, 1_000]) func aPiecesHeartRateIsKept(beats: Double) throws {
        #expect(try read(done, "averageHeartRate", beats).averageHeartRate == beats)
    }

    /// The iPhone says it as a whole number, which 1e300 isn't one of.
    @Test(arguments: [1e300, -1e300, -1, 1_001]) func aPiecesHeartRateNobodyHasIsNone(beats: Double) throws {
        #expect(try read(done, "averageHeartRate", beats) == done)
    }

    // MARK: Heat

    /// The timer can be left running over a night or a trip, and a thermometer can read anything there is.
    @Test func aRealSessionOfHeatIsKept() throws {
        for minutes in [0, 0.5, 5, 12.5, 25, 720, 20_160, 1_000_000] { #expect(try read(heat, "minutes", minutes).minutes == minutes) }
        for celsius in [-40, 0, 45, 79.44, 80, 82, 110, 1_000] { #expect(try read(heat, "temperatureC", celsius).temperatureC == celsius) }
    }

    /// Two to the power of the temperature was no number, which stopped the app at every launch where the gym has a sauna.
    @Test(arguments: [1e300, -1e300, 1_001, -1_001]) func aReadingNoThermometerGivesIsNone(celsius: Double) throws {
        let log = try read(heat, "temperatureC", celsius)
        var unread = heat
        unread.temperatureC = nil
        #expect(log == unread)
        for fahrenheit in [false, true] {
            #expect(HeatDose.plan([log], room: "sauna", fahrenheit: fahrenheit) == HeatDose.plan([unread], room: "sauna", fahrenheit: fahrenheit))
        }
    }

    @Test(arguments: [(1e300, 1_000_000), (-1e300, 0), (-1, 0)]) func heatsMinutesAreHeld(damaged: Double, held: Double) throws {
        let log = try read(heat, "minutes", damaged)
        #expect(log.minutes == held)
        let plan = HeatDose.plan([log], room: "sauna")
        #expect((5...25).contains(plan.minutes(at: plan.temperatureC, room: "sauna")))
        #expect(HeatEntry.explanation(plan, today: 82, room: "sauna") == .last(minutes: Int(held), celsius: 82, change: .same, today: nil))
    }

    private let heat = HeatLog(
        exerciseID: "sauna", date: Fixture.start.at(hour: 18, minute: 0), minutes: 12.5, temperatureC: 82, rating: .orange,
        averageHeartRate: 104, peakHeartRate: 128)

    // MARK: What's planned

    @Test func realMinutesAreKept() throws {
        let day = try StyledDay()
        for minutes in 0...1_440 {
            #expect(try read(piece, "minutes", minutes).minutes == minutes)
            #expect(try read(done, "minutes", minutes).minutes == minutes)
        }
        for minutes in [0, 20, 60, 150, 1_440] { #expect(try read(day.mesocycle, "minutesPerSession", minutes).minutesPerSession == minutes) }
    }

    @Test(arguments: [(-1, 0), (-2_000_000_000, 0), (2_000_000_000, 1)]) func minutesPastADayAreHeld(damaged: Int, end: Int) throws {
        #expect(try read(piece, "minutes", damaged).minutes == [0, 1_440][end])
        #expect(try read(StyledDay().mesocycle, "minutesPerSession", damaged).minutesPerSession == [0, 1_440][end])
        #expect(try read(done, "minutes", damaged).minutes == [0, 1_000_000][end])
    }

    /// A day's blocks are added up.
    @Test func aDaysBlocksAreHeldToADay() throws {
        for minutes in 0...1_440 { #expect(try read(part, "minutes", minutes).minutes == minutes) }
        for (damaged, held) in [(-1, 0), (-2_000_000_000, 0), (1_441, 1_440), (2_000_000_000, 1_440)] {
            let block = try read(part, "minutes", damaged)
            #expect(block.minutes == held)
            #expect(PlannedDay(name: "Upper", focus: .upper, blocks: [block, block]).minutes == held * 2)
        }
        try readsBack(part, optionals: [:])
    }

    /// What didn't fit the day is offered at its minutes, which an Android phone reads as a 32-bit number.
    @Test func whatDidntFitIsHeldToADay() throws {
        for minutes in [0, 8, 20, 90, 1_440] { #expect(try read(overflow, "minutes", minutes).minutes == minutes) }
        for (damaged, held) in [(-1, 0), (1_441, 1_440), (2_000_000_000, 1_440)] {
            #expect(try read(overflow, "minutes", damaged).minutes == held)
        }
    }

    /// A round's seconds, which are added together.
    @Test func aRoundsSecondsAreHeld() throws {
        for key in ["workSeconds", "restSeconds"] {
            func seconds(_ value: Int) throws -> Int? {
                let read = try read(rounds, key, value)
                return key == "workSeconds" ? read.workSeconds : read.restSeconds
            }
            for real in [0, 15, 60, 240, 3_600] { #expect(try seconds(real) == real) }
            for (damaged, held) in [(-1, 0), (2_000_000_000, 100_000_000)] { #expect(try seconds(damaged) == held, "\(key)") }
        }
    }

    /// A reach past any there could be isn't a result, nor is a time past any or of nothing: the weakest test sets the mobility work, and
    /// a benchmark that slips puts intervals in the next block. Its record stays as it came.
    @Test(arguments: [1e300, -1e300]) func aTestNobodyDidIsntReadAsOne(damaged: Double) throws {
        let day = Fixture.start
        let reach = MobilityResult(test: .sitAndReach, day: day, value: -4)
        let row = BenchmarkResult(benchmark: .row2k, day: day, value: 480)
        #expect(LiftReading.mobility([MobilityRecord(reach)]) == [reach] && LiftReading.benchmarks([BenchmarkRecord(row)]) == [row])
        let tests = [MobilityRecord(reach), MobilityRecord(try read(reach, "value", damaged))]
        #expect(LiftReading.mobility(tests) == [reach])
        let benchmarks = [BenchmarkRecord(row), BenchmarkRecord(try read(row, "value", damaged))]
        #expect(LiftReading.benchmarks(benchmarks) == [row])
        // 0 metres and 0 floors can be typed.
        for benchmark in [EnduranceBenchmark.bike12min, .stairs10min] {
            let none = BenchmarkResult(benchmark: benchmark, day: day, value: 0)
            #expect(LiftReading.benchmarks([BenchmarkRecord(none)]) == [none])
        }
    }

    /// Nor one taken in a session, which keeps it as it came.
    @Test(arguments: [1e300, -1e300]) func aTestNobodyDidInASessionIsntAResult(damaged: Double) throws {
        let day = Fixture.start
        let reach = MobilityResult(test: .sitAndReach, day: day, value: -4)
        let held = try read(reach, "value", damaged)
        func state(_ tests: [MobilityResult]) -> LiftState {
            let sessions = tests.map { test in
                var session = SessionRecord(start: day.at(hour: 9, minute: 0), end: day.at(hour: 10, minute: 0), title: "Upper A")
                session.mobilityTests = MobilityTestResults([test])
                return session
            }
            return LiftState(
                profile: Fixture.profile(), settings: LiftSettings(), gym: Gym.preset(.fullGym, unit: .kg), catalog: Fixture.catalog,
                sessions: sessions, mesocycles: [], today: day, now: day.at(hour: 12, minute: 0))
        }
        let damagedToo = state([reach, held])
        #expect(damagedToo.mobilityResults == [reach])
        #expect(Analyst.analyse(damagedToo).agility == Analyst.analyse(state([reach])).agility, "neither the score nor the work it sets")
        #expect(damagedToo.sessions.flatMap(\.tests) == [reach, held])
    }

    private let overflow = OverflowItem(kind: .conditioning, title: "20 min easy cardio", minutes: 20, stat: .endurance)
    private let rounds = ConditioningPlan(minutes: 12, zones: 4...5, style: .intervals, workSeconds: 60, restSeconds: 90)

    /// The generator plans up to six sets a week, rests of five minutes and holds of two.
    @Test func aRealSlotIsKept() throws {
        for sets in 0...100 {
            #expect(try read(fullSlot, "sets", [sets, 3]).sets == [sets, 3])
            #expect(try read(fullSlot, "fastSets", sets).fastSets == sets)
        }
        for seconds in [0, 30, 180, 600, 3_600, 86_400] {
            #expect(try read(fullSlot, "restSeconds", seconds).restSeconds == seconds && read(fullSlot, "seconds", seconds).seconds == seconds)
        }
    }

    /// A session has every set in it, so a billion of them took all the memory there is.
    @Test(arguments: [(-1, 0), (-2_000_000_000, 0), (2_000_000_000, 1)]) func aSlotOfNoSuchSizeIsHeld(damaged: Int, end: Int) throws {
        #expect(try read(fullSlot, "sets", [3, damaged]).sets == [3, [0, 100][end]])
        #expect(try read(fullSlot, "fastSets", damaged).fastSets == [0, 100][end])
        #expect(try read(fullSlot, "restSeconds", damaged).restSeconds == [0, 86_400][end])
        #expect(try read(fullSlot, "seconds", damaged).seconds == [0, 86_400][end])
    }

    private var fullSlot: SlotPlan {
        SlotPlan(
            exerciseID: "dead-bug", role: .accessory, sets: [3, 4], repRange: RepRange(8, 12), restSeconds: 60, seconds: 40, supersetGroup: 1,
            restFiller: "wall-slides", conditioning: piece, reason: "Your trunk is behind", fastSets: 3)
    }
    private var part: SessionBlockPlan { SessionBlockPlan(kind: .main, minutes: 32, slots: [fullSlot]) }
    private let piece = ConditioningPlan(minutes: 14, zones: 2...3, style: .steady, workSeconds: 60, restSeconds: 30)
    private let done = ConditioningLog(exerciseID: "bike-zone-2", minutes: 14, zone: 2)

    /// A block, a slot and a session of heat are read by hand for this: every field comes back, and only those that can be missing
    /// may be. A field added and left out would only be seen with a value: give it one.
    @Test func everyFieldOfABlockASlotAndHeatIsRead() throws {
        var mesocycle = try StyledDay().mesocycle
        mesocycle.focus = .strength
        mesocycle.strengthEffort = true
        mesocycle.createdAt = Fixture.start.at(hour: 9, minute: 0)
        mesocycle.updatedAt = Fixture.start.at(hour: 10, minute: 0)
        try readsBack(mesocycle, optionals: ["focus": { $0.focus = nil }, "strengthEffort": { $0.strengthEffort = nil }])
        try readsBack(
            fullSlot,
            optionals: [
                "seconds": { $0.seconds = nil }, "supersetGroup": { $0.supersetGroup = nil }, "restFiller": { $0.restFiller = nil },
                "conditioning": { $0.conditioning = nil }, "reason": { $0.reason = nil }, "fastSets": { $0.fastSets = nil },
            ])
        try readsBack(overflow, optionals: [:])
        try readsBack(
            heat,
            optionals: [
                "temperatureC": { $0.temperatureC = nil }, "rating": { $0.rating = nil }, "averageHeartRate": { $0.averageHeartRate = nil },
                "peakHeartRate": { $0.peakHeartRate = nil },
            ])
    }

    private func readsBack<T: Codable & Equatable>(_ value: T, optionals: [String: (inout T) -> Void]) throws {
        let written = try #require(try SavedJSON.object(SavedJSON.encoder().encode(value)) as? [String: Any])
        #expect(Mirror(reflecting: value).children.count == written.count, "A field has no value here")
        #expect(try read(value, "addedLater", 1) == value)
        for key in written.keys {
            if let clear = optionals[key] {
                var without = value
                clear(&without)
                #expect(try read(value, key, nil) == without && read(value, key, NSNull()) == without, "\(key)")
            } else {
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, nil) }
                #expect(throws: DecodingError.self, "\(key)") { try read(value, key, NSNull()) }
            }
        }
    }

    /// `value` as it's written, with `damaged` at `key`, or without it for nil, and read again.
    private func read<T: Codable>(_ value: T, _ key: String, _ damaged: Any?) throws -> T {
        var written = try #require(try SavedJSON.object(SavedJSON.encoder().encode(value)) as? [String: Any])
        written[key] = damaged
        return try SavedJSON.decoder().decode(T.self, from: JSONSerialization.data(withJSONObject: written))
    }

    // MARK: A whole backup

    /// The made-up backup with the value in it and a sauna in its gym, restored and read as the app does at launch and on Today,
    /// Plan, Program, History and the heat page. What goes back out is each record as it came, the value too.
    @Test(arguments: [
        (#""daysPerWeek" : 4"#, #""daysPerWeek" : -1"#), (#""loadingWeeks" : 4"#, #""loadingWeeks" : -1"#),
        (#""loadingWeeks" : 4"#, #""loadingWeeks" : 1000000000"#), (#""barWeight" : 20"#, #""barWeight" : 1e+300"#),
        (#""barWeight" : 20"#, #""barWeight" : -9007199254740991"#), (#""end" : 1792432860000"#, #""end" : 1e+300"#),
        (#""start" : 1792429200000"#, #""start" : -1e+300"#), (#""temperatureC" : 82"#, #""temperatureC" : 1e+300"#),
        (#""temperatureC" : 82"#, #""temperatureC" : -1e+300"#), (#""minutes" : 12.5"#, #""minutes" : 1e+300"#),
        (#""minutes" : 12.5"#, #""minutes" : -1e+300"#), (#""heightCm" : 171.5"#, #""heightCm" : 1e+300"#),
        (#""minutesPerSession" : 60"#, #""minutesPerSession" : 5000000000000000000"#), (#""minutes" : 14"#, #""minutes" : 5000000000000000000"#),
        (#""minutes" : 75"#, #""minutes" : 5000000000000000000"#), (#""restSeconds" : 180"#, #""restSeconds" : 5000000000000000000"#),
        (#""lower" : 6"#, #""lower" : -5000000000000000000"#), (#""upper" : 10"#, #""upper" : 5000000000000000000"#),
        (#""reps" : 8"#, #""reps" : 5000000000000000000"#), (#""reps" : 8"#, #""reps" : -5000000000000000000"#),
        (#""loadKg" : 70"#, #""loadKg" : 1e+300"#), (#""weightKg" : 68.4"#, #""weightKg" : 1e-300"#),
        (#""armLeftCm" : 30.5"#, #""armLeftCm" : -1e+300"#),
    ]) func theAppRunsOnItAndKeepsItAsItCame(value: String, damaged: String) throws {
        let text = try #require(String(data: SavedJSON.fixture("Backups/ios.liftbackup"), encoding: .utf8))
            .replacingOccurrences(of: #""rack"\#n"#, with: #""rack", "sauna"\#n"#)
        #expect(text.contains(value) && text.contains(#""rack", "sauna""#))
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
        // Taped twice, since a side is only said to be smaller after two check-ins.
        var tapes = LiftReading.measurements(try database.all(MeasurementRecord.self))
        tapes += tapes.map { tape in
            var older = tape
            (older.id, older.day) = (UUID(), tape.day.adding(days: -14))
            return older
        }
        let state = LiftState(
            profile: profile, settings: settings, gym: gym, catalog: Fixture.catalog, sessions: sessions,
            activities: LiftReading.activities(try database.all(ActivityRecord.self)),
            measurements: tapes, mesocycles: mesocycles, today: today,
            now: today.at(hour: 18, minute: 0))
        let analysis = Analyst.analyse(state)
        // The first weeks say each score as a whole number.
        var beginning = state
        beginning.mesocycles[0].block.kind = .assessment
        #expect(Analyst.analyse(beginning).assessment != nil)
        // What iOS does with it next at launch: both apps' scores together, as whole numbers.
        let summary = Analyst.summary(state, analysis)
        _ = try SystemJSON.encoder().encode(summary)
        for line in StatsBoard.lines(lift: summary, macro: nil, histories: [], today: today) { #expect((0...1_000).contains(line.score ?? 0)) }
        #expect(Export.files(state).count == 6)
        #expect(HistoryRow.rows(sessions: sessions, activities: [], catalog: Fixture.catalog, trust: analysis.trust).count == 2)
        let snapshot = LiftSnapshot(
            profile: profile, settings: settings, gym: gym, catalog: Fixture.catalog, mesocycles: mesocycles, nutrition: nil, analysis: analysis,
            bodyweightKg: state.effectiveBodyweight, today: today)
        for day in mesocycle.days { _ = snapshot.setLines(for: day, of: mesocycle) }
        #expect(ProgramLayout.weekLoads(mesocycle).contains(1))
        for minutes in [nil, 30, 90] { #expect(snapshot.plan(minutes: minutes) != nil) }
        #expect(snapshot.generate(kind: .standard, start: today).days.isEmpty == false)
        #expect(analysis.heat.count == 1)
        for fahrenheit in [false, true] {
            let heat = HeatDose.plan(analysis.heat, room: "sauna", fahrenheit: fahrenheit)
            #expect((5...25).contains(heat.minutes(at: heat.temperatureC, room: "sauna")))
            #expect((-2_000...2_000).contains(HeatEntry.shown(heat.temperatureC, fahrenheit: fahrenheit)))
            _ = HeatEntry.explanation(heat, today: heat.temperatureC, room: "sauna")
        }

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
