import Foundation
import NutritionEngine

// When the last week's meals were, for Progress: NutritionEngine's `MealTimingReport`, as iOS's card shows it.

extension MacroMealTimingCard {
    /// How many of the past fasts are shown.
    private static let pastShown = 3

    /// `runs` is every fast as it ran, earliest first. Before three days count there's nothing to say of the meals, and the fasts are there.
    init(_ report: MealTimingReport, runs: [FastRun], _ moment: MacroApp.Moment) {
        self.init(ready: report.hasEnough, bands: [], isAfterBed: false, fasts: MacroPastFast.last(Self.pastShown, of: runs, moment))
        guard ready else { return }
        bands = GapBand.allCases.compactMap { band in
            guard let count = report.gapCounts[band], count > 0 else { return nil }
            return MacroGapCount(band: band.rawValue, label: band.label, count: count, share: report.share(band))
        }
        mealsADay = report.mealsPerDay.map { rounded($0, decimals: 0...1) }
        gap = report.typicalGap.map(MacroDuration.init)
        overnight = report.typicalOvernight.map(MacroDuration.init)
        window = report.typicalWindow.map(MacroDuration.init)
        if let last = report.typicalLastMealToBed {
            toBed = MacroDuration(abs(last))
            isAfterBed = last < 0
        }
        if let grams = report.proteinPerMeal, let meals = report.proteinMealsPerDay {
            proteinGrams = Int(whole: grams)
            proteinMeals = rounded(meals, decimals: 0...1)
        }
        // Not the report's own, which has its number as the phone's language writes it.
        advice = MealTiming.advice(report, locale: MacroApp.plain).map {
            MacroTimingAdvice(kind: $0.kind.rawValue, title: $0.title, detail: $0.detail)
        }
    }
}
