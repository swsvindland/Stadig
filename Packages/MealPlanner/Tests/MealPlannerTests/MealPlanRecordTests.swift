import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import MealPlanner

/// A meal plan as its row in the store or a backup holds it, on every platform.
@Suite("A meal plan's record")
struct MealPlanRecordTests {
    /// Every kind of dish, a meal logged and a grocery ticked off.
    private let plan: MealPlan = {
        let preferences = PlanPreferences(slots: Set(MealSlot.allCases), avoid: ["shellfish"], want: ["japanese-curry"], oneDish: true)
        var plan = planner.plan(start: monday, targets: cut, preferences: preferences, now: prepMorning)
        plan.logged = [plan.meals[0].id: [UUID()]]
        plan.checked = ["rice-white"]
        return plan
    }()

    @Test func aPlanIsReadBackWhole() throws {
        #expect(MealPlan.kind == "meal-plan" && MealPlan.schemaVersion == 2)
        let read = try read(SystemJSON.encoder().encode(plan), from: 2)
        #expect(read == plan && read.preferences.oneDish)
    }

    /// Schema 1 was before "One dish all week". The rest of what was asked for stays as it was.
    @Test func aPlanFromSchemaOneHasTwoDishes() throws {
        var json = try #require(JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(plan)) as? [String: Any])
        var preferences = try #require(json["preferences"] as? [String: Any])
        #expect(preferences.removeValue(forKey: "oneDish") as? Bool == true)
        json["preferences"] = preferences
        let payload = try JSONSerialization.data(withJSONObject: json)

        var asked = plan
        asked.preferences.oneDish = false
        #expect(try read(payload, from: 1) == asked)
        // It's the step that adds it: a plan of today's schema without it is damaged.
        #expect(throws: DecodingError.self) { try read(payload, from: 2) }
    }

    @Test func aNewerPlanIsntRead() throws {
        let payload = try SystemJSON.encoder().encode(plan)
        #expect {
            try read(payload, from: 3)
        } throws: { error in
            guard case SystemStoreError.newerRecordSchema(kind: "meal-plan", stored: 3, known: 2) = error else { return false }
            return true
        }
    }

    private func read(_ payload: Data, from version: Int) throws -> MealPlan {
        try RecordCoding.decode(MealPlan.self, payload: payload, schemaVersion: version, decoder: SystemJSON.decoder())
    }
}
