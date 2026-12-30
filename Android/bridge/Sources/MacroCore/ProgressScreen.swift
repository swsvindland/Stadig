import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// Progress for Kotlin: NutritionEngine's facts (`ProgressFacts.swift`), which iOS's tab is drawn from too, as the contract's values. The
// places on its charts are worked out here, where iOS has a chart of the system's own that does it.

extension MacroProgressScreen {
    /// Progress at the moment, from an `analysis` for the moment's own day and zone and the `board` of its scores.
    init(records: MacroRecords, analysis: MacroAnalysis?, board: [StatLine], range: ProgressRange, status: MacroAppStatus, moment: MacroApp.Moment) {
        self.init(
            revision: status.revision, analysis: status.analysis, today: moment.today.iso, range: range.days,
            place: MacroProgressPlace(analysis?.progressPlace(today: moment.today) ?? .trend), shape: MacroShapeRow(board))
        guard let analysis else { return }
        weight = MacroWeightCard(WeightFacts(analysis, range: range.days, today: moment.today), in: records.weightUnit, today: moment.today)
        calories = MacroCaloriesCard(CalorieFacts(analysis, days: Self.daysOfCalories, today: moment.today))
        discipline = MacroDisciplineCard(analysis.discipline, logged: analysis.loggingRate)
        quality = MacroQualityCard(QualityFacts(analysis.quality, fiber: analysis.micros.reading("fiber")))
        if records.settings.mealTiming, let person = records.person(moment) {
            mealTiming = MacroMealTimingCard(
                records.mealTiming(person, analysis, moment.calendar), runs: records.fastRuns(at: moment.now), moment)
        }
        nutrients = MacroNutrientsCard(analysis.micros)
    }

    /// Whatever the range, as on an iPhone: only its wide pages have the two go together.
    private static let daysOfCalories = 28
}

extension MacroProgressPlace {
    init(_ place: ProgressPlace) {
        switch place {
        case .phase(let kind, let week, let weeks): self.init(kind: "phase", label: kind.label, n: week, of: weeks)
        case .assessment(let day, let total): self.init(kind: "assessment", n: day, of: total)
        case .trend: self.init(kind: "trend")
        }
    }
}

extension MacroWeightCard {
    fileprivate init(_ facts: WeightFacts, in unit: WeightUnit, today: Day) {
        self.init(
            latest: facts.latestKg.map { MacroWeight($0, in: unit) }, weekly: facts.weeklyKg.map { MacroWeight(weekly: $0, in: unit) },
            verdict: facts.verdict?.rawValue, sentence: facts.sentence.map { MacroPaceSentence($0, in: unit) },
            chart: MacroWeightChart(facts, in: unit, today: today), misreads: facts.misreads)
    }
}

extension MacroPaceSentence {
    init(_ sentence: PaceSentence, in unit: WeightUnit) {
        self.init(
            kind: sentence.kind.rawValue, target: sentence.target.map { MacroWeight($0.kg, in: unit) }, day: sentence.target?.day.iso,
            phase: sentence.phase?.label.lowercased(), rate: sentence.rateKg.map { MacroWeight(weekly: $0, in: unit) })
    }
}

extension MacroWeightChart {
    /// Nil with fewer than two days, and with no marks to draw them between. The marks are round numbers around `WeightFacts.domain`, and
    /// the first and the last of them are the chart's foot and top, so that none is cut off and every point is inside.
    init?(_ facts: WeightFacts, in unit: WeightUnit, today: Day) {
        guard facts.hasChart, let first = facts.points.first, let last = facts.points.last, let middle = facts.middle else { return nil }
        let domain = WeightFacts.domain(facts.points.flatMap { [$0.trend, $0.scale].compactMap(\.self) }.map(unit.fromKilograms))
        let marks = ChartMarks.marks(from: domain.lowerBound, to: domain.upperBound)
        let days = Double(first.day.days(until: today))
        guard let foot = marks.first, let top = marks.last, foot < top, days > 0 else { return nil }
        func y(_ value: Double) -> Double { (value - foot) / (top - foot) }
        self.init(
            points: facts.points.map { point in
                MacroWeightPoint(
                    x: Double(first.day.days(until: point.day)) / days, trend: y(unit.fromKilograms(point.trend)),
                    scale: point.scale.map { y(unit.fromKilograms($0)) })
            }, marks: marks.map { MacroChartMark(y: y($0), text: rounded($0, decimals: 0...1)) }, first: first.day.iso, middle: middle.iso,
            from: MacroWeight(first.trend, in: unit), to: MacroWeight(last.trend, in: unit))
    }
}

extension MacroCaloriesCard {
    /// The tallest of the bars and the two lines reaches the top.
    init(_ facts: CalorieFacts) {
        let top = max(facts.bars.compactMap(\.kcal).max() ?? 0, facts.maintenance, facts.target ?? 0, 1)
        let eaten = facts.bars.filter { $0.kcal != nil }
        let full = eaten.count(where: \.full)
        self.init(
            days: facts.bars.map { bar in MacroCalorieDay(share: bar.kcal.map { $0 / top }, full: bar.full) }, full: full,
            partial: eaten.count - full, maintenance: Int(whole: facts.maintenance), maintenanceY: facts.maintenance / top,
            target: facts.target.map { Int(whole: $0) }, targetY: facts.target.map { $0 / top },
            began: facts.began.map { MacroPhaseBegan(phase: $0.kind.label, kind: $0.when.rawValue, day: $0.day.iso) })
    }
}

extension MacroDisciplineCard {
    /// The rate is rounded as the iPhone's big number is, a half going up, and the days logged as its percents are.
    init(_ score: DisciplineScore, logged: Double?) {
        self.init(
            percent: score.rate.map { Int(whole: $0 * 100) }, share: score.rate ?? 0, mark: Discipline.band.lowerBound, below: score.band == .below,
            band: score.band?.label, note: score.note, logged: logged.map { Int(percent: $0) })
    }
}
