import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Which lines Progress's food quality has, and what's in them.
@Suite("What food quality says")
struct QualityFactsTests {
    let days = (1...7).map { Day(year: 2026, month: 12, day: $0) }

    /// A week with this share of its calories ultra-processed, from three foods.
    func report(ultra: Double, coverage: Double = 1, days: Int = 7, fermented: [String] = []) -> QualityReport {
        let sources = [("Protein bar", 0.09), ("Frozen pizza", 0.06), ("Cola", 0.01)].map { name, share in
            QualityReport.Source(
                name: name, foodID: nil, kcal: share * 2_000, share: share,
                entry: FoodEntry(
                    date: self.days[0].date(), name: name, amountLabel: "1", nutrients: Nutrients(kcal: 200, protein: 5, carbs: 20, fat: 10),
                    source: .search, updatedAt: self.days[0].date()))
        }
        return QualityReport(
            days: Array(self.days.prefix(days)), shares: [.whole: 1 - ultra - 0.004, .culinary: 0.004, .ultraProcessed: ultra], coverage: coverage,
            ultraSources: sources, fermentedDays: fermented.count, fermentedFoods: fermented)
    }

    func facts(_ report: QualityReport) -> QualityFacts { QualityFacts(report, fiber: nil) }

    @Test func whichLinesTheQualityCardShows() {
        let fair = facts(report(ultra: 0.22, coverage: 0.88))
        #expect(fair.isReady && fair.days == 7 && fair.ultra == 0.22 && fair.ultraStatus == .fair)
        #expect(fair.isOverAim && fair.mostFrom.map(\.name) == ["Protein bar", "Frozen pizza"])
        #expect(fair.saysCoverage && fair.coverage == 0.88)
        #expect(!facts(report(ultra: 0.22, coverage: 0.95)).saysCoverage)
        #expect(facts(report(ultra: 0.4)).isOverAim)

        let good = facts(report(ultra: 0.1))
        #expect(good.ultra == 0.1 && !good.isOverAim && good.mostFrom.isEmpty, "nothing to say of a week under the aim")

        // Too little of it known, and too few days, say neither how much nor where from.
        for none in [facts(report(ultra: 0.4, coverage: 0.4)), facts(report(ultra: 0.4, days: 2))] {
            #expect(none.ultra == nil && !none.isOverAim && none.mostFrom.isEmpty)
        }
        #expect(!facts(report(ultra: 0.4, days: 2)).isReady && !facts(.empty).isReady)
    }

    @Test func aGroupHasANameFromHalfAPercent() {
        var report = report(ultra: 0.2)
        #expect(facts(report).bar.map(\.group) == [.whole, .culinary, .ultraProcessed], "whole foods first, and none that weren't eaten")
        #expect(facts(report).legend.map(\.group) == [.whole, .ultraProcessed])
        report.shares[.culinary] = 0.005
        #expect(facts(report).legend.map(\.group) == [.whole, .culinary, .ultraProcessed])
        #expect(facts(report).legend.map(\.share) == [1 - 0.2 - 0.004, 0.005, 0.2])
        report.shares[.processed] = 0
        #expect(facts(report).bar.map(\.group) == Processing.allCases && facts(report).legend.count == 3, "one without a calorie is said, not drawn")
    }

    @Test func twoFermentedFoodsAreNamed() {
        let some = facts(report(ultra: 0.1, fermented: ["Greek yogurt", "Kefir", "Kimchi"]))
        #expect(some.fermentedFrom == ["Greek yogurt", "Kefir"] && some.fermentedDays == 3 && some.fermentedStatus == .fair)
        #expect(facts(report(ultra: 0.1)).fermentedFrom.isEmpty)
    }

    @Test func fiberWaitsUntilItsKnown() throws {
        let known = try NutrientFactsTests.reading("fiber", .low, daily: 20)
        #expect(QualityFacts(report(ultra: 0.1), fiber: known).fiber == known)
        #expect(QualityFacts(report(ultra: 0.1), fiber: try NutrientFactsTests.reading("fiber", .unknown)).fiber == nil)
    }
}
