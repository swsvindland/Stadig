import Foundation
import MealPlanner
import NutritionEngine
import SwiftUI
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Today as a dashboard through the app model: the glance tiles for what's tracked, the Weight
/// tile's two taps, and Up next fed from the store. What's waiting and what fits are
/// NutritionEngine's rules (`UpNextTests`, `WhatFitsTests`).
@MainActor
struct TodayDashboardTests {
    /// A coach's 180 g protein, 210 g carbs and 60 g fat: 2,100 kcal.
    let coach = MacroTargets.grams(protein: 180, carbs: 210, fat: 60)

    func model(weightKg: Double? = 82) -> AppModel {
        let model = TestEnvironment().model()
        model.onboard(weightKg: weightKg)
        return model
    }

    func supplement(doses: [Dose]) -> Supplement {
        let facts = SupplementFacts(
            id: "custom:Fish oil", name: "Fish oil", servingCount: 1, unit: "softgel",
            ingredients: [SupplementIngredient(name: "EPA", amount: 216, unit: "mg")], source: .custom)
        return Supplement(facts: facts, doses: doses)
    }

    /// Chicken and yogurt together at dinner last night, the usual foods for tonight, and 1,688 kcal
    /// at lunch today: 412 kcal and 60 g protein left of the coach's numbers.
    func eatenToday(_ model: AppModel) {
        let dinner = model.today.adding(days: -1).at(hour: 19, minute: 0)
        model.store.save([
            FoodEntry(
                date: dinner, name: "Chicken breast", amountLabel: "150 g", nutrients: Nutrients(kcal: 250, protein: 46, carbs: 0, fat: 5),
                source: .search),
            FoodEntry(
                date: dinner.addingTimeInterval(1), name: "Greek yogurt", amountLabel: "170 g",
                nutrients: Nutrients(kcal: 150, protein: 15, carbs: 6, fat: 7), source: .search),
            FoodEntry(
                date: model.today.at(hour: 12, minute: 0), name: "Lunch", amountLabel: "1,688 kcal",
                nutrients: Nutrients(kcal: 1_688, protein: 120, carbs: 200, fat: 40), source: .quickAdd),
        ])
        model.reload()
    }

    @Test func theTilesFollowWhatsTracked() throws {
        let model = model()
        #expect(model.glances == [.weight])

        model.setTracksDrinks(true)
        #expect(model.glances == [.weight, .water])

        model.setTracksMealTiming(true)
        // Every other day from tomorrow: nothing due today.
        model.save(supplement: supplement(doses: [Dose(time: .evening, count: 1, days: .everyOtherDay(from: model.today.adding(days: 1)))]))
        #expect(model.tracksSupplements)
        #expect(model.glances == [.weight, .water, .lastMeal], "a stack with nothing due today has no tile")

        var edited = try #require(model.supplements.first)
        edited.doses = [Dose(time: .evening, count: 1)]
        model.save(supplement: edited)
        #expect(model.glances == [.weight, .water, .supplements, .lastMeal])
    }

    @Test func awayWithoutAReadingHasNoWeightTile() {
        let model = model(weightKg: nil)
        model.weighIn(kg: 82.4, date: model.today.adding(days: -1).at(hour: 7, minute: 0))
        let trip = LifeModePeriod(kind: .vacation, start: model.today, end: model.today.adding(days: 3), createdBy: .macroTrack)
        #expect(model.save(lifeMode: trip))
        #expect(model.analysis?.targets.mode == .vacation)
        #expect(model.glances == [], "yesterday's reading isn't today's")

        model.weighIn(kg: 82, date: model.today.date())
        #expect(model.glances == [.weight])
    }

    @Test func theWeightTileWeighsInThenShowsTheTrend() throws {
        let model = model(weightKg: nil)
        model.weighIn(kg: 82.4, date: model.today.adding(days: -1).at(hour: 7, minute: 0))
        let yesterday = try #require(model.latestWeighIn)
        #expect(model.weightGlance == .weighIn(last: yesterday))
        model.openWeight()
        #expect(model.showWeighIn)
        #expect(model.tab == .today)

        model.showWeighIn = false
        model.weighIn(kg: 82, date: model.today.date())
        let reading = try #require(model.latestWeighIn)
        #expect(reading.day == model.today)
        #expect(model.weightGlance == .weighed(reading, weeklyChange: model.analysis?.weeklyChange))
        #expect(!model.weightCardRequested)
        model.openWeight()
        #expect(model.tab == .progress)
        #expect(!model.showWeighIn)
        // Progress is told to land on its weight card, once.
        #expect(model.weightCardRequested)
        model.weightCardShown()
        #expect(!model.weightCardRequested)
    }

    @Test func noCalorieTargetHasNothingToFit() {
        let model = model()
        eatenToday(model)
        #expect(model.analysis?.targets.mode == .assessment)
        #expect(model.analysis?.targets.kcal == nil)

        let evening = model.today.at(hour: 20, minute: 0)
        #expect(model.whatFitsTonight(now: evening).isEmpty)
        #expect(!model.upNext(now: evening).contains { $0.whatFits != nil })
    }

    @Test func yesterdaysDinnerIsntOfferedAfterMidnight() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        // Being eaten from since yesterday: last night's dinner is in it, and today's meals.
        let plan = model.makeMealPlan(preferences: PlanPreferences(slots: Set(MealSlot.allCases)), start: model.today.adding(days: -1))
        #expect(plan.meals(on: model.today.adding(days: -1)).contains { $0.slot == .dinner })
        let dinner = try #require(plan.meals(on: model.today).first { $0.slot == .dinner })

        #expect(!model.upNext(now: model.today.at(hour: 0, minute: 10)).contains { $0.planMeal != nil })
        let evening = model.upNext(now: model.today.at(hour: 17, minute: 30))
        let offered = try #require(evening.lazy.compactMap(\.planMeal).first)
        #expect(offered.id == dinner.id)
        #expect(offered.name == plan.recipe(dinner.recipeID)?.title)
        #expect(offered.time == model.today.at(hour: 18, minute: 30))
        #expect(!offered.logged)
    }

    @Test func tonightsUpNextLogsWhatFits() throws {
        let model = model()
        model.setOwnTargets(coach)
        eatenToday(model)
        #expect(model.analysis?.targets.kcal == 2_100)

        let evening = model.today.at(hour: 20, minute: 0)
        let option = try #require(model.upNext(now: evening).lazy.compactMap(\.whatFits).first)
        #expect(option == model.whatFitsTonight(now: evening).first)
        #expect(abs(option.leaves - (412 - option.nutrients.kcal)) < 0.01, "what's left is the target less what's eaten")

        let before = model.allEntries(on: model.today).count
        model.log(option)
        let toast = try #require(model.toast)
        #expect(toast.undo.count == option.items.count, "one Undo for all its foods")
        let logged = model.allEntries(on: model.today).filter { toast.undo.contains($0.id) }
        #expect(logged.map(\.name).sorted() == option.items.map(\.name).sorted())
        #expect(model.allEntries(on: model.today).count == before + option.items.count)

        model.undo(toast)
        #expect(model.allEntries(on: model.today).count == before)
    }

    /// The Last meal tile names a meal with a mealtime by it, and the rest as yours: "Since your
    /// snack", not "Since a snack".
    @Test func theLastMealTileSaysWhichMeal() {
        let day = Day(year: 2026, month: 3, day: 10)
        func meal(hour: Int, kcal: Double, fluid: Bool = false) -> Moment {
            var entry = FoodEntry(
                date: day.at(hour: hour, minute: 30), name: "Food", amountLabel: "1 serving",
                nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 30, fat: 10), source: .quickAdd)
            entry.fluid = fluid ? 250 : nil
            return Moment(entries: [entry])
        }
        #expect(GlanceTiles.since(meal(hour: 12, kcal: 650)) == "Since lunch")
        #expect(GlanceTiles.since(meal(hour: 19, kcal: 800)) == "Since dinner")
        #expect(GlanceTiles.since(meal(hour: 12, kcal: 150)) == "Since your snack", "under 200 kcal, at any hour")
        #expect(GlanceTiles.since(meal(hour: 23, kcal: 600)) == "Since your snack", "past dinner's hours")
        #expect(GlanceTiles.since(meal(hour: 8, kcal: 220, fluid: true)) == "Since your drink")
    }

    /// The Weight tile's pace in full where it fits, and cut to the verdict's first word where it
    /// doesn't, so the tile keeps to a line beside the other on a phone.
    @Test func theWeightTilesPaceHasAShortForm() {
        #expect(GlanceTiles.pace("−0.45", .slower) == "−0.45 a week, slower than planned")
        #expect(GlanceTiles.pace("−0.45", .slower, short: true) == "−0.45 a week, slower")
        #expect(GlanceTiles.pace("−0.90", .faster, short: true) == "−0.90 a week, faster")
        #expect(GlanceTiles.pace("+0.20", .offCourse, short: true) == "+0.20 a week, off course")
        #expect(GlanceTiles.pace("−0.40", .onPace, short: true) == "−0.40 a week, on pace")
        #expect(GlanceTiles.pace("−0.40", nil, short: true) == "−0.40 a week", "no verdict without a phase")
    }

    /// Two columns from 750 points: every Mac window (its smallest gives Today 756), not an iPad mini
    /// in portrait (744), and never a compact width.
    @Test func twoColumnsFitTheMacsSmallestWindow() {
        #expect(TodayView.columns(width: 756, sizeClass: nil), "the Mac reports no size class")
        #expect(TodayView.columns(width: 1_133, sizeClass: .regular), "an iPad mini in landscape")
        #expect(!TodayView.columns(width: 744, sizeClass: .regular), "an iPad mini in portrait")
        #expect(!TodayView.columns(width: 1_000, sizeClass: .compact))
    }
}

extension UpNext.Item {
    fileprivate var whatFits: WhatFits.Option? {
        if case .whatFits(let option) = self { return option }
        return nil
    }

    fileprivate var planMeal: UpNext.PlanMeal? {
        if case .planMeal(let meal) = self { return meal }
        return nil
    }
}
