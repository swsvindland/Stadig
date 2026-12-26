import MealPlanner
import SystemStore

// Stadig Macro's record of meal plans, which only this app has. Its records of foods are in FoodLogging (FoodRecords.swift), and the
// rest, which the Watch app reads and writes too, in NutritionEngine (StoredRecords.swift). Kinds never change once shipped; bump a
// schemaVersion (and teach `migrate`) when a record's shape changes.

nonisolated extension MealPlan: @retroactive StoredRecord {
    public static var kind: String { "meal-plan" }
    public static var schemaVersion: Int { 2 }

    /// 2 added one dish for every lunch and dinner (`PlanPreferences.oneDish`); a plan from before
    /// has two.
    public static func migrate(_ json: inout [String: Any], from version: Int) throws {
        if version == 1, var preferences = json["preferences"] as? [String: Any] {
            preferences["oneDish"] = false
            json["preferences"] = preferences
        }
    }
}
