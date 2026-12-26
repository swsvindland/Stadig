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

    /// The bytes an iPhone stores: read as the plan they were, and written the same. A key or a choice renamed would lose the week after an
    /// update. A set has one in it, as they're written in no order.
    @Test func itsStoredFormIsTheSame() throws {
        let stored =
            #"{"checked":["rice-white"],"createdAt":1774526400123,"id":"4F1C2A60-7B3E-4D59-9A0C-1D2E3F405162","#
            + #""logged":{"2026-03-30.lunch":["B0CCCBC4-857F-5E61-B673-D5C5305F47D9"]},"meals":["#
            + #"{"day":"2026-03-30","recipeID":"oats","slot":"breakfast","storage":"onTheDay"},"#
            + #"{"day":"2026-03-30","recipeID":"curry","slot":"lunch","storage":"fridge"},"#
            + #"{"day":"2026-03-30","recipeID":"oats","slot":"snack","storage":"onTheDay"},"#
            + #"{"day":"2026-04-02","recipeID":"curry","slot":"dinner","storage":"freezer"}],"#
            + #""preferences":{"avoid":["shellfish"],"cheaper":false,"diet":"pescatarian","oneDish":true,"quicker":true,"slots":["lunch"],"#
            + #""want":["japanese-curry"]},"recipes":["#
            + #"{"freezes":true,"id":"curry","items":[{"fermented":false,"foodID":"usda:168878","grams":180,"ingredientID":"rice-white","#
            + #""micros":{"iron":2.5},"name":"White rice","nutrients":{"carbs":51,"fat":0.5,"fiber":0.75,"kcal":234,"protein":4.5},"#
            + #""onTheDay":false,"processing":1}],"keeps":3,"kind":"bowl","profileID":"japanese","servings":14,"slots":["lunch","dinner"],"#
            + #""title":"Japanese curry"},"#
            + #"{"freezes":false,"id":"oats","items":[{"foodID":"usda:173904","grams":40,"ingredientID":"oats","micros":{},"name":"Oats","#
            + #""nutrients":{"carbs":27,"fat":2.5,"kcal":152,"protein":5.25},"onTheDay":true}],"keeps":0,"kind":"template","servings":7,"#
            + #""slots":["breakfast","snack"],"templateID":"oats","title":"Oats"}],"#
            + #""start":"2026-03-30","targets":{"carbs":200,"fat":70,"kcal":2100,"protein":160},"updatedAt":1774526460123}"#
        let read = try read(Data(stored.utf8), from: 2)
        #expect(String(decoding: try SystemJSON.encoder().encode(read), as: UTF8.self) == stored)
        #expect(read.start == Day(year: 2026, month: 3, day: 30) && read.meals.map(\.slot) == MealSlot.allCases)
        #expect(read.logged[read.meals[1].id]?.count == 1 && read.checked == ["rice-white"])
        #expect(PlanPreferences.Diet.allCases.map(\.rawValue) == ["everything", "pescatarian", "vegetarian"])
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
