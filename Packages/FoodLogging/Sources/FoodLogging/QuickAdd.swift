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
        return nutrients(kcal: v(kcal), protein: v(protein), carbs: v(carbs), fat: v(fat))
    }

    /// The same for numbers already read, 0 for a field with none.
    public static func nutrients(kcal: Double, protein: Double, carbs: Double, fat: Double) -> Nutrients {
        Nutrients(kcal: kcal > 0 ? kcal : protein * 4 + carbs * 4 + fat * 9, protein: protein, carbs: carbs, fat: fat)
    }

    /// Whether there's anything to add: calories, or protein.
    public static func canAdd(_ nutrients: Nutrients) -> Bool { nutrients.kcal > 0 || nutrients.protein > 0 }

    /// An entry for them. Its day is `date`'s in the device's time zone, and its `updatedAt` the
    /// device's clock: a caller answering for another zone or another moment sets both itself.
    public static func entry(name: String, nutrients: Nutrients, date: Date) -> FoodEntry {
        FoodEntry(date: date, name: name.isEmpty ? "Quick add" : name, amountLabel: "1 serving", nutrients: nutrients, source: .quickAdd)
    }
}
