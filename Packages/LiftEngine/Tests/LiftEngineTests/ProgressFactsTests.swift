import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What Progress decides before any words.
@Suite("Progress's facts")
struct ProgressFactsTests {
    /// A Wednesday.
    let today = Day(year: 2026, month: 12, day: 16)
    let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    var now: Date { today.at(hour: 12, minute: 0, timeZone: oslo) }

    /// Someone set up today, with nothing trained yet, for a test to fill in.
    private func analysis() -> LiftAnalysis {
        let profile = Fixture.profile()
        return Analyst.analyse(
            LiftState(
                profile: profile, settings: LiftSettings(), gym: Gym.preset(profile.equipment, unit: .kg), catalog: Fixture.catalog,
                mesocycles: [], bodyweightKg: 80, today: today, now: now))
    }

    private func strength(_ scores: [StrengthCategory: Double]) -> StrengthProfile {
        let categories = scores.map {
            CategoryScore(category: $0.key, oneRepMaxKg: 100, score: $0.value, exerciseID: "barbell-back-squat", day: today)
        }
        return StrengthProfile(categories: categories, bodyweightKg: 80, sex: .male)
    }

    private func reading(_ stat: StatKind, _ score: Double?, _ label: String) -> StatReading {
        StatReading(stat: stat, score: score, label: label, trend: .onPace, updated: now)
    }

    /// The stats board's lines from what each app says of its own scores; nil for an app that isn't set up.
    private func lines(_ lift: [StatReading]?, macro: [StatReading]? = nil) -> [StatLine] {
        StatsBoard.lines(
            lift: lift.map { AppSummary(app: .liftTrack, updated: now, stats: $0) },
            macro: macro.map { AppSummary(app: .macroTrack, updated: now, stats: $0) }, today: today, timeZone: oslo)
    }

    // MARK: The header

    @Test func theWeekStaysInsideTheBlock() {
        var analysis = analysis()
        analysis.mesocycle = nil
        analysis.block = nil
        #expect(ProgressFacts.blockWeek(analysis, today: today) == nil)

        // Four loading weeks and a deload, as stored and as a vacation has pushed it: the week is the pushed block's.
        let stored = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 30), loadingWeeks: 4)
        analysis.mesocycle = Mesocycle(
            block: stored, split: .upperLower, days: [], priorities: [], rationale: Rationale(headline: "Four days a week"), minutesPerSession: 60,
            phase: .assumedMaintenance)
        #expect(ProgressFacts.blockWeek(analysis, today: today) == nil, "stored, with no block under way")
        let block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 12, day: 7), loadingWeeks: 4)
        analysis.block = block
        let second = ProgressFacts.BlockWeek(split: "Upper / lower", week: 2, weeks: 5)
        #expect(ProgressFacts.blockWeek(analysis, today: today) == second)
        #expect(ProgressFacts.blockWeek(analysis, today: block.start.adding(days: -3))?.week == 1, "still to start")
        #expect(ProgressFacts.blockWeek(analysis, today: block.end.adding(days: 10))?.week == 5, "over")

        // Begun on a Friday, its fifth week runs on to the Sunday and the deload is the sixth.
        analysis.block = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 6), loadingWeeks: 5))
        for (day, week) in [(13, 5), (14, 6), (20, 6)] {
            let shown = ProgressFacts.BlockWeek(split: "Upper / lower", week: week, weeks: 6)
            #expect(ProgressFacts.blockWeek(analysis, today: Day(year: 2026, month: 12, day: day)) == shown, "December \(day)")
        }
    }

    /// The scene keeps the range by these words.
    @Test func theRangesKeepTheirStoredNames() {
        #expect(ProgressRange.allCases.map(\.rawValue) == ["month", "year"])
    }

    // MARK: Strength

    @Test func theNextLevelIsTheNextFifth() {
        var analysis = analysis()
        analysis.strength.overall = nil
        #expect(ProgressFacts.nextLevel(analysis) == nil, "nothing scored")
        func step(_ overall: Double) -> [String]? {
            analysis.strength.overall = overall
            return ProgressFacts.nextLevel(analysis).map { ["\($0.step.points)", $0.step.level] }
        }
        #expect(step(57) == ["3", "Intermediate"])
        #expect(step(59.7) == ["1", "Intermediate"], "never none")
        #expect(step(60) == ["20", "Advanced"])
        #expect(step(100) == nil)
    }

    @Test func aPriorityGetsThereFastestElseTheWeakestLift() throws {
        var analysis = analysis()
        analysis.strength = strength([.squat: 65, .floorPull: 64, .horizontalPress: 62, .verticalPress: 49, .horizontalPull: 60])
        let first = try #require(analysis.strength.priorities.first)
        #expect(ProgressFacts.nextLevel(analysis)?.fastest == .reason(first.reason))
        analysis.strength = strength([.squat: 60, .floorPull: 60, .horizontalPress: 60])
        #expect(ProgressFacts.nextLevel(analysis)?.fastest == nil, "level all round")

        // The engine's priorities always have the weakest lift in them, so it speaks for itself only when handed none.
        let weakest = CategoryScore(category: .verticalPress, oneRepMaxKg: 50, score: 49, exerciseID: "overhead-press", day: today)
        #expect(ProgressFacts.fastest([first], weakest: weakest) == .reason(first.reason))
        #expect(ProgressFacts.fastest([], weakest: weakest) == .weakest("Overhead press"))
        #expect(ProgressFacts.fastest([], weakest: nil) == nil)
    }

    @Test func scoredLiftsComeFirstStrongestFirst() {
        var analysis = analysis()
        analysis.strength = strength([.verticalPress: 49, .squat: 65, .horizontalPull: 58, .floorPull: 58])
        #expect(
            ProgressFacts.liftOrder(analysis) == [
                .squat, .floorPull, .horizontalPull, .verticalPress, .horizontalPress, .inclinePress, .verticalPull,
            ])
        analysis.strength = strength([:])
        #expect(ProgressFacts.liftOrder(analysis) == StrengthCategory.allCases)
    }

    // MARK: Your shape

    @Test func sixScoresWaitOnlyWithoutMacro() {
        let lift = [reading(.strength, 58, "Novice"), reading(.discipline, 84, "Training 84%")]
        #expect(ProgressFacts.waitsForMacro(lines(lift), macroSetUp: false))
        #expect(ProgressFacts.waitsForMacro([], macroSetUp: false), "nothing published yet")
        let measured = lines(lift, macro: [reading(.vitality, 72, "Logged 26 of the last 28 days")])
        #expect(!ProgressFacts.waitsForMacro(measured, macroSetUp: true))
        #expect(!ProgressFacts.waitsForMacro(measured, macroSetUp: false), "a score that's there isn't waited for")
        #expect(!ProgressFacts.waitsForMacro(lines(lift), macroSetUp: true), "its first day, with nothing to score yet")
    }

    @Test func theFigureCountsTheScoresItHas() {
        let two = [reading(.strength, 58, "Novice"), reading(.discipline, 84, "Training 84%")]
        let five = two + [reading(.physique, 77, "Proportions"), reading(.endurance, 48, "Engine"), reading(.agility, 0, "Six tests")]
        let vitality = [reading(.vitality, 72, "Logged 26 of the last 28 days")]
        #expect(ProgressFacts.intro(lines(two), macroSetUp: false) == .waiting(known: 2))
        #expect(ProgressFacts.intro(lines(five), macroSetUp: false) == .waiting(known: 5), "a score of 0 is one")
        #expect(ProgressFacts.intro(lines(five), macroSetUp: true) == .some(known: 5), "Stadig Macro's first day")
        #expect(ProgressFacts.intro(lines(two, macro: vitality), macroSetUp: true) == .some(known: 3))
        #expect(ProgressFacts.intro(lines(two, macro: vitality), macroSetUp: false) == .some(known: 3))
        #expect(ProgressFacts.intro(lines(five, macro: vitality), macroSetUp: true) == .whole)
        #expect(ProgressFacts.intro([], macroSetUp: false) == .whole, "before anything is read")
    }

    @Test func eachScoreSaysWhatMovesIt() {
        var level = analysis()
        level.strength = strength([:])
        level.agility.limiter = nil
        level.endurance.engineLagging = false
        level.endurance.weeklyConditioningMinutes = 163.7
        var lagging = level
        lagging.strength = strength([.squat: 65, .floorPull: 64, .verticalPress: 49])
        lagging.agility.limiter = .hips
        lagging.endurance.engineLagging = true
        lagging.endurance.weeklyConditioningMinutes = 40

        let known = lines([
            reading(.strength, 58, "Novice"), reading(.agility, 65, "Six tests"), reading(.endurance, 48, "Engine"),
            reading(.discipline, 84, "Training 84%"), reading(.physique, 77, "Proportions"),
        ])
        let both = lines(
            [reading(.discipline, 84, "Training 84%")], macro: [reading(.vitality, 72, "Logged 26 of 28"), reading(.discipline, 92, "Nutrition 92%")])
        func caption(_ stat: StatKind, _ lines: [StatLine], _ analysis: LiftAnalysis) -> ProgressFacts.ShapeCaption {
            ProgressFacts.caption(
                stat, line: lines.first { $0.stat == stat }, analysis: analysis, macroSetUp: lines.contains { $0.apps.contains(.macroTrack) })
        }
        #expect(caption(.strength, known, lagging) == .limiter("Overhead press"))
        #expect(caption(.strength, known, level) == .label("Novice"))
        #expect(caption(.strength, lines(nil), level) == .notMeasured)
        #expect(caption(.strength, [], level) == .notMeasured)
        #expect(caption(.agility, known, lagging) == .limiter("Hips"))
        #expect(caption(.agility, known, level) == .label("Six tests"))
        #expect(caption(.endurance, known, lagging) == .lagging("Under an hour of cardio a week"))
        #expect(caption(.endurance, known, level) == .cardioMinutes(163))
        #expect(caption(.vitality, known, level) == .measuredByMacro)
        #expect(caption(.vitality, both, level) == .label("Logged 26 of 28"))
        #expect(caption(.discipline, known, level) == .nutritionJoins("Training 84%"))
        #expect(caption(.discipline, both, level) == .label("Training 84%, nutrition 92%"))
        #expect(caption(.physique, lines(nil), level) == .tapeWaist)
        #expect(caption(.physique, known, level) == .label("Proportions"))
    }

    // MARK: Endurance

    @Test func shortSessionsGetTheOtherAdvice() throws {
        var analysis = analysis()
        analysis.endurance.engineLagging = true
        analysis.endurance.weeklyConditioningMinutes = 40
        let reason = try #require(analysis.endurance.laggingReason)
        #expect(ProgressFacts.enduranceAdvice(analysis, minutesPerSession: 30) == .sessionsTooShort(reason))
        #expect(ProgressFacts.enduranceAdvice(analysis, minutesPerSession: 45) == .longerCardio(reason))
        #expect(ProgressFacts.enduranceAdvice(analysis, minutesPerSession: nil) == .longerCardio(reason), "an hour, when it isn't known")
        analysis.endurance.engineLagging = false
        #expect(ProgressFacts.enduranceAdvice(analysis, minutesPerSession: 30) == nil)
    }
}
