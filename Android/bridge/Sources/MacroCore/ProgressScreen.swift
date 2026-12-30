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
    /// Nil with fewer than two days. The chart's foot and top are the ends of `WeightFacts.domain`, as on the iPhone, so a loss is as steep
    /// here as there wherever the round numbers fall, and every point is inside. The marks are the round numbers between the two.
    init?(_ facts: WeightFacts, in unit: WeightUnit, today: Day) {
        guard facts.hasChart, let first = facts.points.first, let last = facts.points.last, let middle = facts.middle else { return nil }
        let domain = WeightFacts.domain(facts.points.flatMap { [$0.trend, $0.scale].compactMap(\.self) }.map(unit.fromKilograms))
        let marks = Self.marks(inside: domain)
        let days = Double(first.day.days(until: today))
        guard !marks.isEmpty, days > 0 else { return nil }
        // A mark on an end can be a hair past it.
        func y(_ value: Double) -> Double { min(max((value - domain.lowerBound) / (domain.upperBound - domain.lowerBound), 0), 1) }
        self.init(
            points: facts.points.map { point in
                MacroWeightPoint(
                    x: Double(first.day.days(until: point.day)) / days, trend: y(unit.fromKilograms(point.trend)),
                    scale: point.scale.map { y(unit.fromKilograms($0)) })
            }, marks: marks.map { MacroChartMark(y: y($0), text: rounded($0, decimals: 0...1)) }, first: first.day.iso, middle: middle.iso,
            from: MacroWeight(first.trend, in: unit), to: MacroWeight(last.trend, in: unit))
    }

    /// The round numbers inside a scale, one on its end too: the finest steps of 0.1, 0.2, 0.5, 1, 2, 5 and so on that have five of them or
    /// fewer. That leaves two at least, since `WeightFacts.domain` is never under 0.4 from end to end and no step is over two and a half
    /// times the one before. `ChartMarks` has them around a line instead, for a chart that ends on them.
    static func marks(inside scale: ClosedRange<Double>) -> [Double] {
        // An end that isn't a number would have no step wide enough.
        guard scale.lowerBound.isFinite, scale.upperBound.isFinite else { return [] }
        // 82.1 kg all month is a scale up to 82.3, but for what a sum of decimals is off by, and would lose its line there.
        let hair = 1e-9
        var decade = 0.1
        while true {
            for step in [decade, 2 * decade, 5 * decade] {
                let first = (scale.lowerBound / step - hair).rounded(.up)
                let last = (scale.upperBound / step + hair).rounded(.down)
                if last - first < 5 { return stride(from: first, through: last, by: 1).map { $0 * step } }
            }
            decade *= 10
        }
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
