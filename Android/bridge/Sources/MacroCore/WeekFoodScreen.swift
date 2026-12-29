import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

// This week's food for Kotlin: NutritionEngine's facts (`WeekFoodFacts`), which the iPhone's card is drawn from too, as the contract's values.

extension MacroWeekNumbers {
    init(_ numbers: WeekFoodFacts.Numbers) {
        self.init(
            days: numbers.days, ultra: numbers.ultra.map { MacroWeekUltra($0, status: numbers.ultraStatus) }, fermentedDays: numbers.fermentedDays,
            fermentedShare: numbers.fermentedShare, fermentedStatus: numbers.fermentedStatus.rawValue,
            fiber: numbers.fiber.map { MacroWeekFiber($0) })
    }
}

extension MacroWeekUltra {
    init(_ share: Double, status: QualityReport.Status) {
        let aim = QualityAnalyst.ultraAim
        self.init(percent: Int(percent: share), aim: Int(percent: aim), share: share, mark: aim, status: status.rawValue)
    }
}

extension MacroWeekFiber {
    init(_ fiber: WeekFoodFacts.Fiber) {
        let info = fiber.reading.nutrient
        self.init(
            label: info.label, shown: Int(whole: fiber.amount), amount: MacroQuantity(fiber.amount, info.unit),
            target: MacroQuantity(fiber.target, info.unit), share: fiber.amount / fiber.target)
    }
}

/// What the week's food can call for. Kotlin's names for them are `MacroWeekFixes`, and `macro-progress-names.json` holds the two to one
/// list.
enum MacroWeekFixKind: String, CaseIterable { case low, high, ultra, fermented }

extension MacroWeekFix {
    /// `swap` is the food that most of the ultra-processed calories came from.
    init(_ action: FoodAction, food: MacroFixFood?, swap: QualityReport.Source?) {
        func made(_ kind: MacroWeekFixKind, nutrient: String? = nil, sources: [String] = [], says: String? = nil) -> MacroWeekFix {
            MacroWeekFix(kind: kind.rawValue, key: action.hideKey, nutrient: nutrient, food: food, sources: sources, says: says)
        }
        self =
            switch action {
            case .nutrient(let reading) where reading.status == .low:
                made(.low, nutrient: reading.nutrient.inSentence, says: reading.nutrient.why)
            case .nutrient(let reading):
                made(.high, nutrient: reading.nutrient.label, sources: Array(reading.sources.prefix(2)), says: reading.nutrient.why)
            case .quality(.ultra):
                made(.ultra, sources: swap.map { [FoodLabel.firstTwoParts($0.name)] } ?? [], says: swap.map(QualitySwap.advice(for:)))
            case .quality(.fermented):
                made(.fermented)
            }
    }
}

extension MacroFixFood {
    init(_ fix: FixesOnOffer.Fix, id: String) {
        self.init(
            id: id, name: FoodLabel.firstTwoParts(fix.food.name), yours: fix.yours, portion: MacroPortion(count: fix.count, unit: fix.unit),
            adds: fix.adds)
    }
}

extension MacroPortion {
    init(count: Double, unit: PortionUnit) {
        self.init(text: FoodUnits.format(count, unit), unit: FoodUnits.unitLabel(count: count, unit: unit))
    }
}
