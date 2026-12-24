import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// An exercise's page, before any words: the person's record with it, and where it stands.
@Suite("The exercise page")
struct ExercisePageTests {
    /// A Wednesday.
    let today = Day(year: 2026, month: 12, day: 16)

    private func exercise(_ id: String) throws -> Exercise { try #require(Fixture.catalog[id]) }

    // MARK: The record

    /// One hard single a day: its estimate is the weight on the bar.
    private func singles(_ id: String, _ days: [(Day, Double)], bodyweightKg: Double? = nil) -> [LoggedSet] {
        days.map { day, load in
            LoggedSet(
                exerciseID: id, date: day.date().addingTimeInterval(18 * 3600), kind: .working, loadKg: load, reps: 1, bodyweightKg: bodyweightKg)
        }
    }

    private func page(
        _ id: String, _ sets: [LoggedSet], unit: WeightUnit = .kg, bodyweightKg: Double = 80, timeZone: TimeZone = .current
    ) throws -> ExercisePage {
        let profile = Fixture.profile()
        let gym = Gym.preset(profile.equipment, unit: unit)
        let state = LiftState(
            profile: profile, settings: LiftSettings(), gym: gym, catalog: Fixture.catalog, mesocycles: [], bodyweightKg: 80, today: today,
            now: today.date())
        var analysis = Analyst.analyse(state)
        analysis.history = [id: sets]
        analysis.strength.bodyweightKg = bodyweightKg
        let snapshot = LiftSnapshot(
            profile: profile, settings: LiftSettings(), gym: gym, catalog: Fixture.catalog, mesocycles: [], nutrition: nil, analysis: analysis,
            bodyweightKg: 80, today: today)
        return ExercisePage(try exercise(id), snapshot: snapshot, timeZone: timeZone)
    }

    private func close(_ range: ClosedRange<Double>, _ lower: Double, _ upper: Double) -> Bool {
        abs(range.lowerBound - lower) < 0.0001 && abs(range.upperBound - upper) < 0.0001
    }

    @Test func pointsToTheNextLevel() {
        func step(_ score: Double) -> [String] { LevelStep(after: score).map { ["\($0.points)", $0.level] } ?? [] }
        #expect(step(53) == ["7", "Intermediate"])
        #expect(step(40) == ["20", "Intermediate"], "on a level, all of the next")
        #expect(step(99.5) == ["1", "Elite"])
        #expect(LevelStep(after: 100) == nil)
    }

    @Test func theLinesRangeLeavesRoom() throws {
        let days = [Day(year: 2026, month: 11, day: 26), today]
        let line = try page("barbell-bench-press", singles("barbell-bench-press", [(days[0], 100), (days[1], 110)]))
        #expect(line.points == [.init(day: days[0], value: 100), .init(day: days[1], value: 110)])
        #expect(close(line.domain, 98.5, 111.5))

        let once = singles("barbell-bench-press", [(today, 100)])
        #expect(close(try page("barbell-bench-press", once).domain, 99, 101))
        let pounds = try page("barbell-bench-press", once, unit: .lb)
        #expect(abs(pounds.points[0].value - 220.4623) < 0.0001 && close(pounds.domain, 218.4623, 222.4623))
    }

    @Test func theScaleIsFirstMiddleLast() throws {
        let first = Day(year: 2026, month: 11, day: 26)
        let line = try page(
            "barbell-bench-press", singles("barbell-bench-press", [(first, 100), (Day(year: 2026, month: 12, day: 1), 105), (today, 110)]))
        #expect(line.scale == [first, Day(year: 2026, month: 12, day: 6), today])
        #expect(try page("barbell-bench-press", singles("barbell-bench-press", [(today, 100)])).scale.isEmpty)
        #expect(try page("barbell-bench-press", []).scale.isEmpty)
    }

    @Test func aLineTakesTwoSessions() throws {
        #expect(try !page("barbell-bench-press", []).drawsLine)
        #expect(try !weekly([100]).drawsLine)
        #expect(try weekly([100, 100]).drawsLine)
    }

    @Test func theScaleEndsTodayOnlyWhenTheLineDoes() throws {
        #expect(try weekly([100, 110]).endsToday)
        let days = [today.adding(days: -8), today.adding(days: -1)]
        #expect(try !page("barbell-bench-press", singles("barbell-bench-press", [(days[0], 100), (days[1], 110)])).endsToday)
        #expect(try !weekly([100]).endsToday, "no line, no dates under it")
    }

    /// Half past eleven at night in London is the next day in Oslo. The record's days are the zone's it's read in.
    @Test func theDaysAreTheTimeZones() throws {
        let zones = try ["Europe/London", "Europe/Oslo"].map { try #require(TimeZone(identifier: $0)) }
        let late = Day(year: 2026, month: 12, day: 15).at(hour: 23, minute: 30, timeZone: zones[0])
        let sets = [late.addingTimeInterval(-7 * 86_400), late].map {
            LoggedSet(exerciseID: "barbell-bench-press", date: $0, kind: .working, loadKg: 100, reps: 1)
        }
        let (london, oslo) = (
            try page("barbell-bench-press", sets, timeZone: zones[0]), try page("barbell-bench-press", sets, timeZone: zones[1])
        )
        #expect(london.points.map(\.day) == [today.adding(days: -8), today.adding(days: -1)] && !london.endsToday)
        #expect(london.record.lastDone == today.adding(days: -1))
        #expect(oslo.points.map(\.day) == [today.adding(days: -7), today] && oslo.endsToday)
        #expect(oslo.record.lastDone == today)
    }

    /// The last three days it was done: two sessions on one day in London leave room for the week's best before them, and on two days in
    /// Oslo they don't.
    @Test func theEstimatesDaysAreTheTimeZonesToo() throws {
        let zones = try ["Europe/London", "Europe/Oslo"].map { try #require(TimeZone(identifier: $0)) }
        let evening = Day(year: 2026, month: 12, day: 14).at(hour: 19, minute: 30, timeZone: zones[0])
        let done: [(hours: Double, kg: Double)] = [(-7 * 24, 130), (-3 * 24, 100), (0, 100), (4, 100)]
        let sets = done.map {
            LoggedSet(exerciseID: "barbell-bench-press", date: evening.addingTimeInterval($0.hours * 3600), kind: .working, loadKg: $0.kg, reps: 1)
        }
        let estimates = try zones.map { try #require(try page("barbell-bench-press", sets, timeZone: $0).record.current) }
        #expect(zip(estimates, [130, 100]).allSatisfy { abs($0 - $1) < 0.0001 }, "\(estimates)")
    }

    @Test func aRatioNeedsABarOrTheBody() throws {
        func ratio(_ id: String, _ loadKg: Double, bodyweightKg: Double = 80) throws -> Double? {
            try page(id, singles(id, [(today, loadKg)], bodyweightKg: 80), bodyweightKg: bodyweightKg).bodyweightRatio
        }
        #expect(try ratio("barbell-bench-press", 120) == 1.5)
        #expect(try ratio("pull-up", 20) == 1.25, "the body and what's hung from it")
        #expect(try ratio("db-bench-press", 40) == nil, "one hand's")
        #expect(try ratio("leg-press", 200) == nil, "a machine's")
        #expect(try ratio("barbell-bench-press", 120, bodyweightKg: 0) == nil)
        #expect(try page("barbell-bench-press", []).bodyweightRatio == nil)
    }

    /// The estimate after each week's single, the last of them today.
    private func weekly(_ loads: [Double], unit: WeightUnit = .kg) throws -> ExercisePage {
        let days = loads.indices.map { (today.adding(days: -7 * (loads.count - 1 - $0)), loads[$0]) }
        return try page("barbell-bench-press", singles("barbell-bench-press", days), unit: unit)
    }

    @Test func levelReadsQuiet() throws {
        let level = try weekly([100, 100])
        #expect(level.sentence == "Level over 7 days" && level.tone == .quiet)
        // Up, by less than the gym loads: it says level, so it reads so.
        let barely = try weekly([100, 100.1])
        #expect(barely.sentence == "Level over 7 days" && barely.tone == .quiet)
        let once = try weekly([100])
        #expect(once.sentence != nil && once.tone == .quiet, "nothing to move from")
        #expect(try page("barbell-bench-press", []).tone == .quiet)
    }

    @Test func downReadsAsCaution() throws {
        // The estimate is the best of the last three sessions, so it takes three to come down.
        let down = try weekly([110, 100, 100, 100])
        #expect(down.sentence == "Down 10 kg in 3 weeks" && down.tone == .caution)
        let up = try weekly([100, 110])
        #expect(up.sentence == "Up 10 kg in 7 days" && up.tone == .good)
    }

    @Test func thePageHasItsScoreAndEightSubstitutes() throws {
        let bench = try weekly([100, 110])
        let score = try #require(bench.score)
        #expect(score == StrengthStandards.score(.horizontalPress, oneRepMaxKg: 110, bodyweightKg: 80, sex: .male))
        #expect(bench.record.sessions == 2 && bench.record.current == 110)
        #expect(bench.substitutes.count == 8 && !bench.substitutes.contains { $0.id == "barbell-bench-press" })
    }

    // MARK: Where it stands

    private func block(_ days: [(name: String, slots: [(String, SlotRole)])]) -> Mesocycle {
        Mesocycle(
            block: TrainingBlock(kind: .standard, start: today, loadingWeeks: 4), split: .fullBody,
            days: days.map { day in
                PlannedDay(
                    name: day.name, focus: .full,
                    blocks: [SlotRole.main, .accessory].map { role in
                        SessionBlockPlan(
                            kind: role == .main ? .main : .accessory, minutes: 20,
                            slots: day.slots.filter { $0.1 == role }.map {
                                SlotPlan(exerciseID: $0.0, role: role, sets: [3], repRange: RepRange(5, 8), restSeconds: 120)
                            })
                    })
            },
            priorities: [], rationale: Rationale(headline: ""), minutesPerSession: 60, phase: .assumedMaintenance)
    }

    private func injury(_ joint: Joint, _ severity: InjurySeverity = .severe, removed: [String] = [], end: Day? = nil) -> LifeModePeriod {
        LifeModePeriod(
            kind: .injury(Injury(parts: [InjuredPart(joint)], severity: severity, removed: removed)), start: Day(year: 2026, month: 12, day: 1),
            end: end,
            createdBy: .liftTrack)
    }

    private func standing(
        _ id: String, block: Mesocycle? = nil, avoid: Set<String> = [], lifeModes: [LifeModePeriod] = []
    ) throws -> ExerciseStanding {
        ExerciseStanding(try exercise(id), block: block, settings: LiftSettings(avoid: avoid), lifeModes: lifeModes, today: today)
    }

    @Test func aMainLiftOutranksAnAccessory() throws {
        let block = block([
            ("Full body A", [("db-curl", .accessory), ("barbell-bench-press", .accessory)]), ("Full body B", [("barbell-bench-press", .main)]),
            ("Full body C", []),
        ])
        let bench = try standing("barbell-bench-press", block: block)
        #expect(bench.role == .main && bench.days == ["Full body A", "Full body B"])
        let curl = try standing("db-curl", block: block)
        #expect(curl.role == .accessory && curl.days == ["Full body A"])
        let squat = try standing("barbell-back-squat", block: block)
        #expect(squat.role == nil && squat.days.isEmpty)
    }

    @Test func setAsideComesFirst() throws {
        let aside = try standing("barbell-back-squat", avoid: ["barbell-back-squat"])
        #expect(aside.aside && aside.comesFirst && aside.action == .allowBack)
        let hurt = try standing("barbell-back-squat", lifeModes: [injury(.knee)])
        #expect(!hurt.aside && hurt.comesFirst && hurt.action == .setAside)
    }

    @Test func inTheBlockComesAfter() throws {
        let planned = try standing("barbell-back-squat", block: block([("Lower", [("barbell-back-squat", .main)])]))
        #expect(!planned.comesFirst && planned.days == ["Lower"])
    }

    @Test func oneThatsNowhereSaysNothing() throws {
        #expect(try !standing("barbell-back-squat").saysAnything)
        #expect(try standing("barbell-back-squat", block: block([("Lower", [("barbell-back-squat", .main)])])).saysAnything)
        #expect(try standing("barbell-back-squat", avoid: ["barbell-back-squat"]).saysAnything)
        #expect(try standing("barbell-back-squat", lifeModes: [injury(.knee)]).saysAnything)
    }

    @Test func anInjuryThatIsOverHasNoSay() throws {
        let yesterday = today.adding(days: -1)
        #expect(try standing("barbell-back-squat", lifeModes: [injury(.knee, end: yesterday)]).injuries.isEmpty)
        let knee = injury(.knee)
        // One that ends today is still on; one it doesn't load has nothing to say; a mild one lets it stay.
        let lastDay = injury(.knee, .mild, end: today)
        let says = try standing("barbell-bench-press", lifeModes: [knee]).injuries
        #expect(says.isEmpty)
        let squat = try standing("barbell-back-squat", lifeModes: [knee, lastDay, injury(.wrist)]).injuries
        #expect(squat.map(\.periodID) == [knee.id, lastDay.id] && squat.map(\.summary) == ["Knee, severe", "Knee, mild"])
        let split = try standing("goblet-squat", lifeModes: [injury(.knee, .mild)]).injuries
        #expect(split.map(\.out) == [false])
        #expect(try standing("barbell-bench-press", lifeModes: [injury(.knee, removed: ["barbell-bench-press"])]).injuries.map(\.out) == [true])
        let illness = LifeModePeriod(kind: .illness(.aboveNeck), start: today, createdBy: .liftTrack)
        #expect(LiftReading.activeInjuries([illness, knee, injury(.hip, end: yesterday)], today: today) == [knee])
    }

    @Test func aDrillCantBeSetAsideButCanBeAllowedBack() throws {
        #expect(try standing("wall-slides").action == nil)
        #expect(try standing("wall-slides", avoid: ["wall-slides"]).action == .allowBack)
        #expect(try standing("barbell-back-squat").action == .setAside)
    }

    // MARK: What its buttons change

    @Test func settingAsideTwiceChangesNothing() throws {
        let settings = LiftSettings()
        let aside = try #require(settings.settingAside("db-curl", true))
        var expected = settings
        expected.avoid = ["db-curl"]
        #expect(aside == expected)
        #expect(aside.settingAside("db-curl", true) == nil)
        #expect(aside.settingAside("db-curl", false) == settings)
        #expect(settings.settingAside("db-curl", false) == nil)
    }

    @Test func anOverrideGoesBothWays() throws {
        let squat = try exercise("barbell-back-squat")
        func injury(_ period: LifeModePeriod?) throws -> Injury {
            guard case .injury(let injury) = try #require(period).kind else { throw CancellationError() }
            return injury
        }
        let knee = self.injury(.knee)
        let allowed = try #require(knee.togglingOverride(for: squat))
        #expect(allowed.id == knee.id && allowed.start == knee.start)
        #expect(try injury(allowed).allowed == [squat.id] && injury(allowed).removed.isEmpty)
        let removed = try injury(allowed.togglingOverride(for: squat))
        #expect(removed.allowed.isEmpty && removed.removed == [squat.id])
        #expect(LifeModePeriod(kind: .vacation, start: today, createdBy: .liftTrack).togglingOverride(for: squat) == nil)
    }

    @Test func theInjurysListHasWhatWasTakenOutByHand() throws {
        let knee = Injury(parts: [InjuredPart(.knee)], severity: .moderate, removed: ["barbell-bench-press"])
        let listed = knee.exercises(in: Fixture.catalog, matching: "")
        let bench = try #require(listed.first { $0.exercise.id == "barbell-bench-press" })
        #expect(bench.loads.isEmpty && bench.out)
        let squat = try #require(listed.first { $0.exercise.id == "barbell-back-squat" })
        #expect(squat.loads == [JointLoad(.knee, .high)] && squat.out)
        #expect(listed.allSatisfy { $0.exercise.kind == .strength })
        #expect(!listed.contains { $0.exercise.id == "db-curl" }, "it neither loads the knee nor was taken out")
        let order = Fixture.catalog.all.map(\.id)
        let places = listed.compactMap { order.firstIndex(of: $0.exercise.id) }
        #expect(places == places.sorted(), "as the library has them")
    }

    /// Folded as the library's own search folds, so the phone's language has no say in what's found.
    @Test func theInjurysSearchFoldsAsTheLibrarysDoes() {
        let back = Injury(parts: [InjuredPart(.lowerBack)], severity: .moderate)
        func found(_ query: String) -> [String] { back.exercises(in: Fixture.catalog, matching: query).map(\.exercise.name) }
        for query in ["t-bar row", "t bar", "T\u{2011}BAR", " t-bar ", "t-bár"] {
            #expect(found(query) == ["T-Bar Row", "Chest-Supported T-Bar Row"], "\(query)")
        }
        #expect(found(" ") == found("") && !found("").isEmpty, "nothing typed yet")
        #expect(found("ж").isEmpty && found("bar t").isEmpty, "part of the name, as it's written")
    }

    @Test func theSearchIgnoresCase() {
        let knee = Injury(parts: [InjuredPart(.knee)], severity: .moderate)
        let found = knee.exercises(in: Fixture.catalog, matching: "BACK squat").map(\.exercise.id)
        #expect(found.contains("barbell-back-squat") && !found.contains("leg-press"))
        #expect(knee.exercises(in: Fixture.catalog, matching: "curling stone").isEmpty)
    }
}
