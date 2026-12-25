import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What Progress's header, weight card and calories say, as facts each app words for itself.
@Suite("What Progress says")
struct ProgressFactsTests {
    /// A Wednesday, ten days into a cut of four weeks that ends on Sunday, January 3.
    let today = Day(year: 2026, month: 12, day: 16)
    let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.0075, weeks: 4, start: Day(year: 2026, month: 12, day: 7))

    func ago(_ days: Int) -> Day { today.adding(days: -days) }

    /// A trend with a point on each of the days ago given. The scale says a kilogram more every day, so that one taken for the
    /// other is seen.
    func trend(_ points: [(ago: Int, kg: Double)]) -> WeightTrend {
        WeightTrend(points: points.map { .init(day: ago($0.ago), trend: $0.kg, scale: $0.kg + 1, counted: true) }, noise: 0.6, outliers: [])
    }

    /// An analysis with what Progress reads set by hand.
    func found(
        phase: PlannedPhase? = nil, assessment: AssessmentProgress? = nil, trend: WeightTrend? = nil, weekly: Double? = -0.4, aim: Double? = nil,
        pace: PhasePace.Verdict? = nil
    ) -> MacroAnalysis {
        var analysis = PlanStartTests().analysis()
        analysis.phase = phase
        analysis.assessment = assessment
        analysis.trend = trend ?? self.trend([(1, 84.2), (0, 84)])
        analysis.weeklyChange = weekly
        analysis.ownAim = aim
        analysis.pace = pace
        return analysis
    }

    func weight(_ analysis: MacroAnalysis, range: Int = 60) -> WeightFacts { WeightFacts(analysis, range: range, today: today) }

    // MARK: The header

    @Test func theHeaderSaysWhereThePlanIs() {
        func place(_ phase: PlannedPhase? = nil, _ assessment: (day: Int, complete: Bool)? = nil) -> ProgressPlace {
            found(phase: phase, assessment: assessment.map { AssessmentProgress(day: $0.day, totalDays: 21, learned: [], complete: $0.complete) })
                .progressPlace(today: today)
        }
        #expect(place(cut) == .phase(.cut, week: 2, weeks: 4))
        #expect(place(cut, (9, false)) == .phase(.cut, week: 2, weeks: 4), "a phase started in the assessment")
        #expect(place(nil, (9, false)) == .assessment(day: 9, of: 21))
        #expect(place(nil, (21, false)) == .assessment(day: 21, of: 21), "its last day is one of it")
        #expect(place(nil, (21, true)) == .trend && place() == .trend)
    }

    // MARK: The sentence under the weight

    @Test func everySentenceUnderTheWeight() throws {
        let hold = PlannedPhase(kind: .maintenance, weeks: 4, start: cut.start)
        let rows: [(PlannedPhase?, aim: Double?, PhasePace.Verdict?, PaceSentence.Kind?)] = [
            (cut, 0, nil, .ownHoldingSoFar), (cut, 0, .onPace, .ownHolding), (cut, 0, .faster, .ownDrifting), (cut, 0, .slower, .ownDrifting),
            (cut, 0, .offCourse, .ownDrifting), (cut, -0.4, nil, .ownSoFar), (cut, -0.4, .onPace, .ownOnPace),
            (cut, -0.4, .faster, .ownFaster), (cut, -0.4, .slower, .ownSlower), (nil, -0.4, .offCourse, .ownOffCourse),
            // An aim to gain, and one too small to show, which is still an aim.
            (cut, 0.3, .onPace, .ownOnPace), (nil, 0.3, nil, .ownSoFar), (nil, -0.001, .onPace, .ownOnPace), (nil, 0.001, nil, .ownSoFar),
            (nil, nil, nil, .swings), (hold, nil, .onPace, .holding), (hold, nil, .offCourse, .drifting), (hold, nil, nil, .drifting),
            (cut, nil, .onPace, .onPace), (cut, nil, .faster, .faster), (cut, nil, .slower, .slower), (cut, nil, .offCourse, .offCourse),
            (cut, nil, nil, nil),
        ]
        for (phase, aim, pace, kind) in rows {
            let sentence = weight(found(phase: phase, aim: aim, pace: pace)).sentence
            #expect(sentence?.kind == kind)
            #expect(sentence?.rateKg == (aim == 0 ? nil : aim), "\(String(describing: kind))")
            #expect((sentence?.target != nil) == [.onPace, .faster, .slower, .offCourse].contains(kind), "\(String(describing: kind))")
            #expect(sentence?.phase == (kind == .offCourse ? .cut : nil), "\(String(describing: kind)): the only words that name it")
        }
        #expect(Set(rows.compactMap(\.3)) == Set(PaceSentence.Kind.allCases))

        // Nothing without a trend, or before there's a week's change.
        #expect(weight(found(phase: cut, trend: trend([]), pace: .onPace)).sentence == nil)
        #expect(weight(found(phase: cut, weekly: nil, pace: .onPace)).sentence == nil)
        #expect(weight(found(weekly: nil)).sentence == nil && weight(found(weekly: nil, aim: 0)).sentence == nil)

        // Where the cut's own rate takes 84 kg in the 18 days it has left.
        let target = try #require(weight(found(phase: cut, pace: .faster)).sentence?.target)
        #expect(target.day == Day(year: 2027, month: 1, day: 3))
        #expect(abs(target.kg - 84 * (1 - 0.0075 * 18 / 7)) < 1e-9)
    }

    /// With no plan after it, a phase stays in force past its last day, and there's nothing left to aim at: a cut that's still
    /// losing is told it drifts, as maintenance would be. The owner has this one to look at.
    @Test func aPhasePastItsEndIsSaidAsMaintenance() {
        var over = cut
        over.start = ago(28)
        #expect(over.end == ago(1))
        #expect(weight(found(phase: over, pace: .onPace)).sentence?.kind == .holding)
        #expect(weight(found(phase: over, pace: .slower)).sentence?.kind == .drifting)
        over.start = ago(27)
        #expect(weight(found(phase: over, pace: .onPace)).sentence?.target == .init(kg: 84, day: today), "its last day still has its aim")
    }

    /// While maintenance is only the formula's, what the person's own targets come to is a guess both ways: a fortnight on it says
    /// what they aim for, and the first day it rests on data has the verdict.
    @Test func aFormulaAloneGivesNoVerdict() throws {
        let coached = OwnTargetsTests.Coached()
        let own = OwnTargets.record(coached.mine, on: coached.start, expenditure: 2_600, plan: nil)
        func facts(_ days: Int, on basis: MaintenanceEstimate.Basis) throws -> WeightFacts {
            let day = coached.start.adding(days: days)
            let analysis = MacroAnalyst.analyse(coached.state(day, checkIns: [own]))
            #expect(analysis.maintenance.basis == basis, "day \(days)")
            return WeightFacts(analysis, range: 60, today: day)
        }
        let guess = try facts(13, on: .formula)
        #expect(guess.verdict == nil && guess.weeklyKg != nil && guess.sentence?.kind == .ownSoFar)
        #expect(try #require(guess.sentence?.rateKg) < 0)
        #expect(try facts(3, on: .formula).sentence == nil, "nor a sentence before there's a week's change")
        let known = try facts(14, on: .blended)
        #expect(known.verdict == .onPace && known.sentence?.kind == .ownOnPace)
    }

    // MARK: The weight's chart

    @Test func theChartIsCloseAroundTheReadings() {
        #expect(WeightFacts.domain([84, 84]) == (84 - 0.2)...(84 + 0.2))
        #expect(WeightFacts.domain([90, 80, 85]) == (80 - 0.8)...(90 + 0.8))
        #expect(WeightFacts.domain([]) == 0...1)
    }

    @Test func theChartGoesBackAsFarAsItsRange() {
        let analysis = found(trend: trend([(61, 90), (60, 89), (31, 86), (30, 85), (0, 84)]))
        #expect(weight(analysis, range: ProgressRange.twoMonths.days).points.map(\.trend) == [89, 86, 85, 84])
        #expect(weight(analysis, range: ProgressRange.month.days).points.map(\.trend) == [85, 84])
        #expect(ProgressRange.allCases.map(\.days) == [30, 60, 182, 365])
    }

    /// The big number: water moves the scale's by more than a week's change.
    @Test func theWeightIsTheTrendsAndNotTheScales() {
        let analysis = found(trend: trend([(1, 84.2), (0, 84)]))
        #expect(analysis.trend.latest?.scale == 85)
        #expect(weight(analysis).latestKg == 84)
    }

    /// Two days of the trend, which has one for every day from the first reading on.
    @Test func oneDayIsNoChart() {
        func read(_ days: Int) -> WeightFacts {
            weight(found(trend: Weight.trend([WeighIn(date: ago(days).at(hour: 7, minute: 0), kg: 80)], through: today)))
        }
        #expect(!read(0).hasChart, "weighed for the first time today")
        #expect(read(1).hasChart && read(1).points.count == 2, "and yesterday, not since")
        #expect(!weight(found(trend: trend([]))).hasChart && weight(found(trend: trend([]))).latestKg == nil)
        #expect(!weight(found(trend: trend([(0, 84)]))).hasChart)
        #expect(!weight(found(trend: trend([(70, 86), (0, 84)]))).hasChart, "one in the range")
        #expect(weight(found(trend: trend([(1, 84.2), (0, 84)]))).hasChart)
    }

    @Test func theMiddleDayIsHalfway() {
        func middle(_ first: Int) -> Day? { weight(found(trend: trend([(first, 85), (0, 84)]))).middle }
        #expect(middle(60) == ago(30))
        #expect(middle(27) == ago(14), "of an odd number, the earlier")
        #expect(weight(found(trend: trend([]))).middle == nil)
    }

    @Test func aMisreadIsLeftOutAndSaid() {
        let kgs = [(13, 80.0), (12, 80.2), (11, 86), (1, 80.1), (0, 80)]
        let read = Weight.trend(kgs.map { WeighIn(date: ago($0.0).at(hour: 7, minute: 0), kg: $0.1) }, through: today)
        let facts = weight(found(trend: read))
        #expect(facts.misreads == 1)
        #expect(facts.points.allSatisfy { abs($0.trend - 80) < 1 && $0.scale != 86 })
        #expect(weight(found(trend: read), range: 7).misreads == 1, "one from before the chart is still said")
        #expect(weight(found()).misreads == 0)
    }

    // MARK: Calories

    @Test func whenThePhaseBegan() {
        func began(_ days: Int, over chart: Int = 28) -> CalorieFacts.Began? {
            CalorieFacts(found(phase: PlannedPhase(kind: .cut, weeks: 8, start: ago(days))), days: chart, today: today).began
        }
        let said: [(Int, CalorieFacts.Began.When?)] = [
            (-1, nil), (0, .today), (1, .yesterday), (2, .weekday), (6, .weekday), (7, .date), (27, .date), (28, nil),
        ]
        for (days, when) in said { #expect(began(days) == when.map { .init(kind: .cut, when: $0, day: ago(days)) }, "\(days) days ago") }
        #expect(began(28, over: 60)?.when == .date, "a longer chart has it")
        #expect(CalorieFacts(found(), days: 28, today: today).began == nil)
    }

    @Test func aPartDayIsntFull() {
        var analysis = found()
        analysis.intakeByDay = [
            ago(2): Nutrients(kcal: 2_100, protein: 0, carbs: 0, fat: 0), ago(1): Nutrients(kcal: 900, protein: 0, carbs: 0, fat: 0),
        ]
        analysis.usable = [ago(2): 2_100]
        let bars = CalorieFacts(analysis, days: 28, today: today).bars
        #expect(bars.count == 28 && bars.first?.day == ago(27) && bars.last?.day == today)
        #expect(bars.filter(\.full) == [.init(day: ago(2), kcal: 2_100, full: true)])
        #expect(bars.first { $0.day == ago(1) } == .init(day: ago(1), kcal: 900, full: false))
    }

    @Test func aDayNotLoggedHasNoBar() {
        var analysis = found()
        // Fasts that were marked, one with only a coffee logged: whole days, both.
        (analysis.intakeByDay, analysis.usable) = ([ago(27): Nutrients(kcal: 0, protein: 0, carbs: 0, fat: 0)], [ago(27): 0, ago(3): 0])
        analysis.targets.kcal = nil
        let facts = CalorieFacts(analysis, days: 28, today: today)
        #expect(facts.bars.filter { $0.kcal != nil }.map(\.day) == [ago(27)])
        #expect(facts.bars.filter(\.full).map(\.day) == [ago(27), ago(3)], "a fast is a full day, with a bar or without")
        #expect(facts.maintenance == analysis.maintenance.kcal && facts.target == nil)
        analysis.targets.kcal = 2_040
        #expect(CalorieFacts(analysis, days: 28, today: today).target == 2_040)
    }
}
