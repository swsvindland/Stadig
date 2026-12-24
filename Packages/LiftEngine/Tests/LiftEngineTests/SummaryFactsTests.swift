import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("The summary's facts")
struct SummaryFactsTests {
    @Test func liftedReadsInTonnesPastATonne() {
        #expect(SummaryFacts.lifted(6900, unit: .kg) == SummaryFacts.Lifted(amount: 6.9, unit: .tonnes, digits: 1))
        #expect(SummaryFacts.lifted(1000, unit: .kg) == SummaryFacts.Lifted(amount: 1, unit: .tonnes, digits: 1))
        #expect(SummaryFacts.lifted(999.5, unit: .kg) == SummaryFacts.Lifted(amount: 999.5, unit: .kilograms, digits: 0))
        #expect(SummaryFacts.lifted(950, unit: .kg) == SummaryFacts.Lifted(amount: 950, unit: .kilograms, digits: 0))
        #expect(SummaryFacts.lifted(0, unit: .kg) == nil)
        #expect(SummaryFacts.lifted(-5, unit: .kg) == nil)
    }

    @Test func poundsGoToThousandsPastTenThousand() throws {
        let nearly = 9_999 * WeightUnit.kilogramsPerPound
        let just = 10_000 * WeightUnit.kilogramsPerPound
        let low = try #require(SummaryFacts.lifted(nearly, unit: .lb))
        #expect(low.unit == .pounds && low.digits == 0)
        #expect(abs(low.amount - 9_999) < 1e-6)
        let high = try #require(SummaryFacts.lifted(just, unit: .lb))
        #expect(high.unit == .thousandPounds && high.digits == 1)
        #expect(abs(high.amount - 10) < 1e-9)
        #expect(SummaryFacts.lifted(0, unit: .lb) == nil)
    }

    @Test func theChangeIsAWholePercent() {
        #expect(SummaryFacts.liftedChangePercent(nil) == nil)
        #expect(SummaryFacts.liftedChangePercent(0.124) == 12)
        #expect(SummaryFacts.liftedChangePercent(0.125) == 13)
        #expect(SummaryFacts.liftedChangePercent(0.004) == 0)
        #expect(SummaryFacts.liftedChangePercent(1e300) == 2_147_483_647, "against a load too small to be one")
        #expect(SummaryFacts.liftedChangePercent(-0.126) == -13)
    }

    @Test func estimatesRoundToTheHalfKilogram() {
        let kg = SummaryFacts.estimates(from: 80.3, to: 84.8, unit: .kg)
        #expect(kg.before == 80.5 && kg.after == 85)
        // In pounds, to the whole pound.
        let before = 100 * WeightUnit.kilogramsPerPound + 0.2
        let after = 110 * WeightUnit.kilogramsPerPound - 0.2
        let lb = SummaryFacts.estimates(from: before, to: after, unit: .lb)
        #expect(lb.before == 100 && lb.after == 110)
    }

    @Test func aMoveTheRoundingWouldHideShowsTenths() {
        // 80.1 and 80.2 both round to 80.0: shown as they are.
        let kg = SummaryFacts.estimates(from: 80.1, to: 80.2, unit: .kg)
        #expect(kg.before == 80.1 && kg.after == 80.2)
        // The boundary: 80.2 rounds to 80, 80.3 to 80.5, so that is a move.
        let across = SummaryFacts.estimates(from: 80.2, to: 80.3, unit: .kg)
        #expect(across.before == 80 && across.after == 80.5)
    }

    @Test func strengthMovesOnlyUp() throws {
        #expect(SummaryFacts.strengthMove(before: nil, now: 61) == nil)
        #expect(SummaryFacts.strengthMove(before: 58, now: nil) == nil)
        #expect(SummaryFacts.strengthMove(before: 60.6, now: 61.4) == nil, "the same whole point")
        #expect(SummaryFacts.strengthMove(before: 62, now: 61) == nil)
        let move = try #require(SummaryFacts.strengthMove(before: 60.4, now: 61.4))
        #expect(move.before == 60 && move.after == 61)
    }

    @Test func strengthsLevelsBracketTheScore() throws {
        let move = try #require(SummaryFacts.strengthMove(before: 58, now: 61))
        #expect(move.before == 58 && move.after == 61)
        #expect(move.lowerScore == 60 && move.upperScore == 80)
        #expect(move.lowerName == "Intermediate" && move.upperName == "Advanced")
        #expect(move.level == "Intermediate" && move.nextLevel == "Advanced")
        #expect(move.points == 19)
        #expect(move.fromFraction == 0, "before is under the lower score: clamped to 0")
        #expect(abs(move.toFraction - 0.05) < 1e-9)
        // From 85 up: the lower score caps at 80, the upper is 100.
        let top = try #require(SummaryFacts.strengthMove(before: 84, now: 85.4))
        #expect(top.lowerScore == 80 && top.upperScore == 100 && top.points == 15)
        #expect(abs(top.fromFraction - 0.2) < 1e-9 && abs(top.toFraction - 0.25) < 1e-9)
        // Past 100: still bracketed by 80 to 100, the fraction capped at 1.
        let over = try #require(SummaryFacts.strengthMove(before: 99, now: 104))
        #expect(over.lowerScore == 80 && over.upperScore == 100 && over.toFraction == 1 && over.points == -4)
        // A first point: the lower level is named for at least 1.
        let low = try #require(SummaryFacts.strengthMove(before: 0, now: 1))
        #expect(low.lowerScore == 0 && low.lowerName == "Untrained")
    }

    // MARK: What moved

    static let tz = TimeZone(identifier: "UTC")!
    static func noon(_ day: Day) -> Date { day.date().addingTimeInterval(12 * 3600) }

    static func log(_ id: String, _ kg: Double, _ reps: Int, on date: Date, rating: SetRating? = .orange) -> ExerciseLog {
        ExerciseLog(
            exerciseID: id, sets: [LoggedSet(exerciseID: id, date: date, kind: .working, loadKg: kg, reps: reps, targetReps: reps, rating: rating)])
    }

    static func session(_ day: Day, _ logs: [ExerciseLog]) -> SessionRecord {
        let start = noon(day)
        return SessionRecord(start: start, end: start.addingTimeInterval(3000), title: "Push", exercises: logs)
    }

    /// Two earlier sessions of bench at 60 × 8, then today's.
    func moved(today logs: [ExerciseLog], earlier: [ExerciseLog] = []) -> (record: SessionRecord, analysis: LiftAnalysis) {
        let day = Day(year: 2026, month: 10, day: 20)
        let before = [
            Self.session(day.adding(days: -14), [Self.log("barbell-bench-press", 60, 8, on: Self.noon(day.adding(days: -14)))] + earlier),
            Self.session(day.adding(days: -7), [Self.log("barbell-bench-press", 60, 8, on: Self.noon(day.adding(days: -7)))] + earlier),
        ]
        let record = Self.session(day, logs)
        let state = LiftState(
            profile: Fixture.profile(), settings: LiftSettings(), gym: Gym.preset(.fullGym, unit: .kg), catalog: Fixture.catalog,
            sessions: before + [record], bodyweightKg: 80, today: day)
        return (record, Analyst.analyse(state))
    }

    @Test func aNewBestByMoreThanOnePercentMoved() throws {
        let day = Day(year: 2026, month: 10, day: 20)
        let bench = Self.log("barbell-bench-press", 70, 9, on: Self.noon(day))
        let (record, analysis) = moved(today: [bench])
        let best = try #require(SummaryFacts.moved(record, analysis: analysis, catalog: Fixture.catalog, unit: .kg).first)
        #expect(best.exerciseID == "barbell-bench-press")
        #expect(best.bestShortAmount == 70 && best.bestReps == 9)
        let trust = analysis.trust
        let basis = Fixture.catalog.resolve("barbell-bench-press").loadBasis
        let earlier = try #require(StrengthEstimator.estimate(analysis.history["barbell-bench-press"]![0], basis: basis, trust: trust))
        let now = try #require(StrengthEstimator.estimate(bench.sets[0], basis: basis, trust: trust))
        let expected = SummaryFacts.estimates(from: earlier, to: now, unit: .kg)
        #expect(best.before == expected.before && best.after == expected.after)
        #expect(best.after > best.before)
        // The same weight and reps as the best before is no move; neither is 1% or less over it.
        let same = moved(today: [Self.log("barbell-bench-press", 60, 8, on: Self.noon(day))])
        #expect(SummaryFacts.moved(same.record, analysis: same.analysis, catalog: Fixture.catalog, unit: .kg).isEmpty)
    }

    @Test func aBestSetWithNoLoadReadsRepsAlone() throws {
        let day = Day(year: 2026, month: 10, day: 20)
        // A lb view of the same set: the amount is in the unit.
        let (record, analysis) = moved(today: [Self.log("barbell-bench-press", 70, 9, on: Self.noon(day))])
        let best = try #require(SummaryFacts.moved(record, analysis: analysis, catalog: Fixture.catalog, unit: .lb).first)
        let amount = try #require(best.bestShortAmount)
        #expect(abs(amount - 70 / WeightUnit.kilogramsPerPound) < 1e-9)
        #expect(best.before > 100, "the estimates are in pounds too")
    }

    @Test func aLiftsScoreNameIsUsedWhenUnique() throws {
        let day = Day(year: 2026, month: 10, day: 20)
        let mapping = try #require(Fixture.catalog.resolve("barbell-bench-press").strength)
        #expect(mapping.factor == 1)
        let (record, analysis) = moved(today: [Self.log("barbell-bench-press", 70, 9, on: Self.noon(day))])
        let best = try #require(SummaryFacts.moved(record, analysis: analysis, catalog: Fixture.catalog, unit: .kg).first)
        #expect(best.name == mapping.category.label)
        #expect(best.name != Fixture.catalog.resolve("barbell-bench-press").name)
    }

    @Test func twoLiftsWithOneScoreNameKeepTheirOwn() throws {
        let day = Day(year: 2026, month: 10, day: 20)
        let high = Fixture.catalog.resolve("high-bar-squat")
        let low = Fixture.catalog.resolve("low-bar-squat")
        let pause = Fixture.catalog.resolve("pause-squat")
        #expect(high.strength?.factor == 1 && low.strength?.factor == 1 && pause.strength?.factor == 1.1)
        #expect(high.strength?.category == low.strength?.category)
        let earlier = ["high-bar-squat", "low-bar-squat", "pause-squat"].map { Self.log($0, 100, 5, on: Self.noon(day.adding(days: -7))) }
        let today = ["high-bar-squat", "low-bar-squat", "pause-squat"].map { Self.log($0, 120, 5, on: Self.noon(day)) }
        let (record, analysis) = moved(today: today, earlier: earlier)
        let bests = SummaryFacts.moved(record, analysis: analysis, catalog: Fixture.catalog, unit: .kg)
        // Two share the score's name, so both keep their own; the pause squat isn't the score's own lift.
        #expect(bests.map(\.name) == [high.name, low.name, pause.name])
        // Alone, the high-bar squat takes the score's name.
        let alone = moved(today: [today[0]], earlier: [earlier[0]])
        let named = try #require(SummaryFacts.moved(alone.record, analysis: alone.analysis, catalog: Fixture.catalog, unit: .kg).first)
        #expect(named.name == high.strength?.category.label)
    }
}
