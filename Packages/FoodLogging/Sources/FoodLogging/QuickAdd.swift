import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// Calories and macros typed in, for food that isn't worth finding.
public enum QuickAdd {
    /// What the fields hold, read as every typed amount is; one that can't be read is 0. Without
    /// calories, they're worked out from the grams: 4, 4 and 9 each.
    public static func nutrients(kcal: String, protein: String, carbs: String, fat: String) -> Nutrients {
        func v(_ s: String) -> Double { FoodUnits.parseCount(s) ?? 0 }
        let p = v(protein)
        let c = v(carbs)
        let f = v(fat)
        let k = v(kcal) > 0 ? v(kcal) : p * 4 + c * 4 + f * 9
        return Nutrients(kcal: k, protein: p, carbs: c, fat: f)
    }

    /// An entry for them. Its day is `date`'s in the device's time zone, and its `updatedAt` the
    /// device's clock: a caller answering for another zone or another moment sets both itself.
    public static func entry(name: String, nutrients: Nutrients, date: Date) -> FoodEntry {
        FoodEntry(date: date, name: name.isEmpty ? "Quick add" : name, amountLabel: "1 serving", nutrients: nutrients, source: .quickAdd)
    }
}
