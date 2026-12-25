import FoodDatabase
import NutritionEngine
import SystemCore

/// A portion's vitamins and minerals, as a share of the day's targets.
public struct PortionNutrients: Hashable, Sendable {
    public struct Row: Hashable, Sendable {
        public var info: NutrientInfo
        public var value: Double
        /// Of the day's target. Nil for a nutrient without one.
        public var share: Double?
    }

    /// Every nutrient the food lists, in the order Stadig Macro follows them.
    public var rows: [Row]
    /// Its sugar in grams, which has no target.
    public var sugar: Double?

    /// `kcal` is the day's calories (``kcal(_:)``), which fiber's and saturated fat's targets come from. Without a `sex`, which is
    /// without a profile, nothing has a share.
    public init(_ food: Food, count: Double, unit: PortionUnit, sex: BiologicalSex?, age: Int?, kcal: Double) {
        let nutrients = FoodUnits.nutrients(food, count: count, unit: unit)
        let micros = FoodUnits.micros(food, count: count, unit: unit)
        sugar = nutrients.sugar
        rows = Micronutrients.all.compactMap { info in
            let value: Double? =
                switch info.key {
                case "fiber": nutrients.fiber
                case "sodium": nutrients.sodium
                case "saturatedFat": nutrients.saturatedFat
                default: micros[info.key]
                }
            guard let value else { return nil }
            let target = sex.flatMap { Micronutrients.target(info.key, sex: $0, age: age, kcal: kcal) }
            return Row(info: info, value: value, share: Self.share(value, of: target))
        }
    }

    /// The day's calories to read a portion against: the target, else maintenance, else what a food label takes.
    public static func kcal(_ analysis: MacroAnalysis?) -> Double { analysis?.targets.kcal ?? analysis?.maintenance.kcal ?? 2000 }

    static func share(_ value: Double, of target: Double?) -> Double? { target.map { $0 > 0 ? value / $0 : 0 } }
}
