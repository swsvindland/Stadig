import FoodDatabase
import FoodLogging
import Foundation
import MealPlanner
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// The app model over an in-memory store and a temporary shared container: onboarding, the
/// sample data, logging and Undo, plans and check-ins, and what survives a relaunch.
@MainActor
struct AppModelTests {
    @Test func aFreshModelIsNotOnboarded() {
        let model = TestEnvironment().model()
        #expect(!model.onboarded)
        #expect(model.profile == nil)
        #expect(model.analysis == nil)
        #expect(model.entries.isEmpty)
        #expect(model.store.syncStatus == "Memory only")
        #expect(model.arrival == nil, "a store that keeps nothing has nothing coming from iCloud to wait for")
    }

    @Test func onboardingSavesTheProfileSettingsAndFirstWeighIn() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard(weightKg: 82.4)

        #expect(model.onboarded)
        #expect(model.profile?.heightCm == 180)
        // Setup doesn't ask how the person's been eating: the assessment starts at maintenance
        // whatever it was. Settings' Lately can say so later.
        #expect(model.settings.dietHistory == .none)
        #expect(model.settings.assessmentStart == model.today)
        #expect(model.settings.id == MacroSettings.singletonID)
        #expect(model.weighIns.map(\.kg) == [82.4])
        // Shared, so Stadig Lift doesn't ask again.
        #expect(environment.shared.read(.profile)?.goals == [.leaner])
        // The assessment starts: it asks for protein, not a calorie target.
        let analysis = try #require(model.analysis)
        #expect(analysis.targets.mode == .assessment)
        #expect(analysis.assessment?.complete == false)
        #expect(analysis.targets.protein != nil)
    }

    @Test func onboardingKeepsASetupThatAlreadySyncedIn() {
        // Set up on another device three weeks ago; its records arrive before this one finishes.
        let environment = TestEnvironment()
        let model = environment.model()
        let start = model.today.adding(days: -21)
        let earlier = SharedProfile.sample(updatedAt: start.date())
        environment.store.save(ProfileRecord(earlier))
        environment.store.save(
            MacroSettings(
                id: MacroSettings.singletonID, onboardedAt: start.date(), assessmentStart: start,
                dietHistory: .bulking, updatedAt: start.date()))

        var other = SharedProfile.sample()
        other.heightCm = 150
        model.completeOnboarding(profile: other, weightKg: nil)

        #expect(model.onboarded)
        #expect(model.settings.assessmentStart == start, "the assessment isn't started again")
        #expect(model.settings.dietHistory == .bulking)
        #expect(model.profile?.heightCm == 180, "the synced profile isn't written over")
    }

    @Test func dataArrivingMidOnboardingFinishesIt() {
        // CloudKit brings the person's setup while onboarding is on screen: the store observer
        // calls reloadIfChanged, and the app leaves onboarding.
        let environment = TestEnvironment()
        let model = environment.model()
        #expect(!model.onboarded)
        environment.store.save(ProfileRecord(.sample()))
        environment.store.save(MacroSettings(id: MacroSettings.singletonID, onboardedAt: Date(), assessmentStart: model.today))
        #expect(!model.onboarded, "nothing read yet")
        model.reloadIfChanged()
        #expect(model.onboarded)
    }

    @Test func sampleDataGivesAnAnalysisAndAPlanToStart() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)

        #expect(model.onboarded)
        #expect(!model.entries.isEmpty)
        #expect(model.weighIns.count > 15)
        let analysis = try #require(model.analysis)
        #expect(analysis.assessment?.complete != false, "24 days covers the 21-day assessment")
        let recommendation = try #require(model.recommendation)
        #expect(!recommendation.phases.isEmpty)

        model.start(recommendation)
        #expect(model.plan != nil)
        #expect(model.recommendation == nil)
        #expect(model.analysis?.targets.kcal != nil, "a plan gives a calorie target")
        #expect(model.checkIns.map(\.id) == [CheckIn.id(for: model.today)])
    }

    /// The sample person over USDA's foods alone, whichever catalogs this checkout has. The draws are seeded, so the numbers are
    /// the same on every day and device; a rebuilt USDA catalog may move the calories.
    @Test func theSamplePersonIsTheSameEveryTime() throws {
        let model = try sampleModel()
        let entries = model.store.all(FoodEntry.self)
        #expect(entries.count == 205)
        #expect(abs(entries.map(\.nutrients.kcal).reduce(0, +) - 40_397.6) < 1)
        #expect(entries.allSatisfy { $0.foodID != nil }, "every one of the menu's foods is in the catalog")
        let weighIns = model.store.all(WeighIn.self).sorted { $0.date < $1.date }
        #expect(weighIns.count == 22)
        #expect(abs((weighIns.first?.kg ?? 0) - 84.375) < 0.01)
        #expect(abs((weighIns.last?.kg ?? 0) - 81.415) < 0.01)
        #expect(model.store.all(DayStatus.self).count == 22)
        #expect(Set(model.store.all(SavedMeal.self).map(\.name)) == ["Oats and yogurt", "Chicken and rice"])
    }

    @Test func theSamplesTodayIsYesterdaysFoodFromBeforeFive() throws {
        for (hour, count, kcal) in [(23, 8, 1_412.2), (10, 3, 586.3)] {
            let model = try sampleModel()
            SampleData.seedToday(model, now: model.today.at(hour: hour, minute: 0))
            let today = model.store.all(FoodEntry.self).filter { $0.day == model.today }
            #expect(today.count == count, "by \(hour):00")
            #expect(abs(today.map(\.nutrients.kcal).reduce(0, +) - kcal) < 1, "by \(hour):00")
        }
    }

    /// A model with the sample person in it, over the catalog in FoodDatabase's bundle and no other.
    private func sampleModel() throws -> AppModel {
        let bundle = try #require(Bundle.main.url(forResource: "FoodDatabase_FoodDatabase", withExtension: "bundle").flatMap(Bundle.init(url:)))
        let usda = try #require(bundle.url(forResource: "usda", withExtension: "db"))
        let environment = TestEnvironment()
        let model = AppModel(
            store: environment.store, shared: environment.shared, widgetURL: environment.widgetURL, defaults: nil,
            catalog: FoodCatalog(usda: usda, off: nil, region: "us"), supplementCatalog: nil)
        SampleData.seedIfEmpty(model)
        return model
    }

    @Test func theSupplementSampleTakesTwoWeeksOfDosesWithDrinksOn() {
        // -seedSupplements, as docs/macro.md describes it.
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        SampleData.seedSupplements(model)
        #expect(model.supplements.count == 4)
        #expect(model.tracksDrinks)
        #expect(model.allEntries(on: model.today).contains { $0.name == "Coffee" }, "this morning's coffee")
        let taken = Set(model.supplementLogs.map(\.day))
        #expect(taken.count > 10 && taken.allSatisfy { $0 < model.today }, "doses on most of the two weeks before today")
    }

    @Test func startingAnotherPlanTheSameDayReplacesTodaysCheckIn() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let recommendation = try #require(model.recommendation)
        model.start(recommendation)
        let first = try #require(model.checkIns.last)

        let today = model.today
        let other = recommendation.phases.first?.kind == .leanBulk ? PhaseKind.cut : .leanBulk
        model.start(PhasePlan(phases: [PlannedPhase(kind: other, weeks: 8, start: today)], headline: "Mine", reasons: [], confidence: nil, arc: ""))

        let todays = model.checkIns.filter { $0.day == today }
        #expect(todays.count == 1, "one check-in a day, on every device")
        let second = try #require(model.checkIns.last)
        #expect(second.kcal != first.kcal)
        #expect(model.analysis?.targets.kcal == second.kcal, "the new plan's targets are the ones in force")
        #expect(model.plan?.phases.first?.kind == other)
    }

    @Test func checkInsOrderByDayThenByWhenTheyWereMade() {
        let day = Day(year: 2027, month: 3, day: 14)
        func checkIn(_ day: Day, _ kcal: Double, made hour: Int) -> CheckIn {
            CheckIn(
                day: day, expenditure: 2600, kcal: kcal, protein: 160, carbs: 220, fat: 70, status: .updated, reason: "",
                updatedAt: date(2027, 3, 14, hour))
        }
        let older = checkIn(day, 2200, made: 8)
        let newer = checkIn(day, 2400, made: 9)
        let weekBefore = checkIn(day.adding(days: -7), 2300, made: 10)
        // The last of a day is the one in force.
        #expect(AppModel.ordered([newer, weekBefore, older]).map(\.kcal) == [2300, 2200, 2400])
    }

    /// The rule is `MacroSettings.inForce` (NutritionEngine's tests), shared with the Watch and the
    /// Health backfill; this is the model reading by it.
    @Test func theSettingsSetUpFirstWin() {
        let environment = TestEnvironment()
        let first = MacroSettings(id: UUID(), onboardedAt: date(2027, 1, 1), dietHistory: .longCut, updatedAt: date(2027, 1, 1))
        let second = MacroSettings(id: MacroSettings.singletonID, onboardedAt: date(2027, 2, 1), dietHistory: .none, updatedAt: date(2027, 2, 2))
        let unfinished = MacroSettings(id: UUID(), updatedAt: date(2027, 3, 1))
        environment.store.save([second, unfinished, first])
        #expect(environment.model().settings.dietHistory == .longCut)
    }

    @Test func aNudgeStepsTheWeightTyped() {
        #expect(WeighInSheet.nudged("82", by: 1, in: .kg) == Format.editable(82.1, digits: 1))
        #expect(WeighInSheet.nudged("180", by: -1, in: .lb) == Format.editable(179.8, digits: 1))
        #expect(WeighInSheet.nudged("0", by: -1, in: .kg) == Format.editable(0, digits: 1), "never below nothing")
    }

    @Test func loggingAFoodChangesTodayAndSurvivesARelaunch() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let before = try #require(model.analysis).todayIntake.kcal

        let banana = try model.entry(foodID: Foods.bananaID, grams: 120)
        model.log([banana])

        let after = try #require(model.analysis).todayIntake
        #expect(abs(after.kcal - before - 106.8) < 0.5)
        #expect(abs(after.protein - 1.308) < 0.01)
        #expect(model.toast?.message == "Logged Bananas · 107 kcal")
        #expect(model.toast?.undo == [banana.id])
        #expect(banana.day == model.today)
        #expect(banana.unitID == "g")

        // Another launch over the same store reads it back.
        let relaunched = environment.model()
        #expect(relaunched.entries.map(\.id) == [banana.id])
        #expect(relaunched.entries.first?.grams == 120)
        #expect(abs((relaunched.analysis?.todayIntake.kcal ?? 0) - after.kcal) < 0.01)
    }

    @Test func undoTakesBackWhatWasJustLogged() throws {
        let model = TestEnvironment().model()
        model.onboard()
        model.log([try model.entry(foodID: Foods.bananaID, grams: 120), try model.entry(foodID: Foods.bananaID, grams: 60)])
        let toast = try #require(model.toast)
        #expect(toast.message.hasPrefix("Logged 2 foods"))

        model.undo(toast)
        #expect(model.entries.isEmpty)
        #expect(model.analysis?.todayIntake.kcal == 0)
        #expect(model.store.all(FoodEntry.self).isEmpty)
    }

    @Test func undoingADeleteBringsTheEntriesBack() throws {
        let model = TestEnvironment().model()
        model.onboard()
        let entries = [try model.entry(foodID: Foods.bananaID, grams: 120), try model.entry(foodID: Foods.coffeeID, grams: 237)]
        model.log(entries)

        model.delete(entries: entries.map(\.id))
        #expect(model.entries.isEmpty)
        let toast = try #require(model.toast)
        #expect(toast.message == "Deleted 2 foods")

        model.undo(toast)
        #expect(Set(model.entries.map(\.id)) == Set(entries.map(\.id)))
        #expect(model.toast == nil)
    }

    @Test func quickAddLogsCaloriesAndProtein() throws {
        let model = TestEnvironment().model()
        model.onboard()
        model.quickAdd(name: "", nutrients: Nutrients(kcal: 650, protein: 40, carbs: 0, fat: 0))
        let entry = try #require(model.entries.last)
        #expect(entry.name == "Quick add")
        #expect(entry.source == .quickAdd)
        #expect(model.analysis?.todayIntake.kcal == 650)
        #expect(model.toast?.message == "Logged Quick add · 650 kcal")
    }

    @Test func aTimePickedInTheLoggerLastsOnlyWhileItsOpen() {
        let model = TestEnvironment().model()
        model.onboard()
        let earlier = Date().addingTimeInterval(-2 * 3600)
        model.openLogger(.search, at: earlier)
        #expect(model.logger == .search)
        #expect(model.logDate() == earlier)

        // The day changes (catching up yesterday): the picked time goes.
        model.selectedDay = model.today.adding(days: -1)
        #expect(model.loggerTime == nil)
        let caughtUp = model.logDate()
        #expect(Day(caughtUp) == model.today.adding(days: -1), "a past day logs to that day")
        let now = Date()
        let clock = Calendar.gregorian(.current)
        #expect(clock.component(.hour, from: caughtUp) == clock.component(.hour, from: now) || abs(now.timeIntervalSince(caughtUp) - 86_400) < 3_700)

        model.selectedDay = model.today
        #expect(abs(model.logDate().timeIntervalSinceNow) < 2, "today logs now")
    }

    @Test func aPastDaysTimeComesFromThatDay() {
        let model = TestEnvironment().model()
        model.onboard()
        model.selectedDay = model.today.adding(days: -3)
        let picked = model.onSelectedDay(date(2027, 3, 14, 13, 45, in: .current))
        #expect(Day(picked) == model.today.adding(days: -3))
        let clock = Calendar.gregorian(.current).dateComponents([.hour, .minute], from: picked)
        #expect(clock.hour == 13 && clock.minute == 45)
    }

    @Test func aWeighInIsSavedAndCanBeIgnored() throws {
        let model = TestEnvironment().model()
        model.onboard(weightKg: nil)
        model.weighIn(kg: 81.3)
        #expect(model.toast?.message == "Weighed in · 81.3 kg")
        let weighIn = try #require(model.latestWeighIn)
        #expect(weighIn.kg == 81.3)

        model.setExcluded(true, weighIn: weighIn)
        #expect(model.latestWeighIn == nil)
        #expect(model.weighIns.first?.excluded == true)

        model.delete(weighIn: try #require(model.weighIns.first))
        #expect(model.weighIns.isEmpty)
    }

    @Test func aDaysStateCanBeSetAndCleared() {
        let model = TestEnvironment().model()
        model.onboard()
        model.setState(.complete, for: model.today)
        #expect(model.state(of: model.today) == .complete)
        model.setState(.partial, for: model.today)
        #expect(model.state(of: model.today) == .partial)
        #expect(model.dayStatus.count == 1)
        model.setState(nil, for: model.today)
        #expect(model.state(of: model.today) == nil)
    }

    @Test func aCorrectedLabelUpdatesTheSameFood() throws {
        let model = TestEnvironment().model()
        model.onboard()
        let label = Food(
            id: "label", name: "Granola", barcode: "00012345678905", basis: .g,
            nutrients: Nutrients(kcal: 450, protein: 10, carbs: 60, fat: 18), source: .label)
        let saved = model.save(customFood: label)
        var corrected = label
        corrected.name = "Granola, maple"
        let id = try #require(CustomFoodRecord.recordID(fromFoodID: saved.id))
        let resaved = model.save(customFood: corrected, replacing: id)

        #expect(resaved.id == saved.id)
        #expect(model.customFoods.count == 1)
        #expect(model.food(barcode: "00012345678905")?.name == "Granola, maple")
        #expect(model.food(id: saved.id)?.name == "Granola, maple")
        #expect(CustomFoodRecord.recordID(fromFoodID: "usda:173944") == nil)
    }

    @Test func aFavoriteTogglesOnAndOff() {
        let model = TestEnvironment().model()
        model.onboard()
        model.toggleFavorite(Foods.bananaID)
        #expect(model.isFavorite(Foods.bananaID))
        model.toggleFavorite(Foods.bananaID)
        #expect(!model.isFavorite(Foods.bananaID))
    }

    @Test func aSettingsChangeKeepsOneThatSyncedInMeanwhile() {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        // Another device turned drinks on; the import hasn't been read yet. Its clock runs a
        // little ahead of this one's.
        var synced = environment.store.all(MacroSettings.self)[0]
        synced.tracksDrinks = true
        synced.updatedAt = Date().addingTimeInterval(2)
        environment.store.save(synced)

        model.updateSettings { $0.showAllMacros = false }
        #expect(model.settings.showAllMacros == false, "an edit is newer than what it edits, whatever the clocks say")
        #expect(model.settings.tracksDrinks == true, "the edit is made to the settings as stored")
    }

    @Test func aCutBackStepsDownWithoutTouchingTheLimit() throws {
        let model = TestEnvironment().model()
        model.onboard()
        model.updateSettings { $0.caffeineLimit = 350 }
        model.startCutBack(from: 400, goal: 200)
        let cut = try #require(model.settings.caffeineCutBack)
        #expect(cut.start == model.today)
        #expect(model.settings.caffeineLimit == 350, "the report takes the lower of the limit and the week's step")

        // Stopped before the goal: the limit is what it was.
        model.endCutBack()
        #expect(model.settings.caffeineCutBack == nil)
        #expect(model.settings.caffeineLimit == 350)

        // Stopped after reaching it: the goal stays as the limit.
        let start = model.today.adding(weeks: -10)
        model.updateSettings { $0.caffeineCutBack = CaffeineCutBack(start: start, from: 400, goal: 200) }
        model.endCutBack()
        #expect(model.settings.caffeineLimit == 200)
    }

    @Test func aStandardDrinkLogsItsUsualSize() throws {
        let model = TestEnvironment().model()
        model.onboard()
        let coffee = try #require(QuickDrink.standard.first { $0.id == "coffee" })
        model.log(coffee)
        let entry = try #require(model.entries.last)
        #expect(entry.name == "Coffee")
        #expect(entry.source == .drink)
        #expect(abs((entry.grams ?? 0) - 237) < 1)
        #expect(abs((entry.fluid ?? 0) - 237) < 1)
        #expect((entry.micros?["caffeine"] ?? 0) > 50, "USDA lists brewed coffee's caffeine")
    }

    @Test func theOtherStandardDrinksToo() throws {
        let model = TestEnvironment().model()
        model.onboard()
        for (id, name, ml) in [("espresso", "Espresso", 59.0), ("tea", "Tea", 237), ("green-tea", "Green tea", 245)] {
            model.log(try #require(QuickDrink.standard.first { $0.id == id }))
            let entry = try #require(model.entries.first { $0.name == name })
            #expect(entry.source == .drink && abs((entry.grams ?? 0) - ml) < 1 && entry.fluid == entry.grams)
            #expect((entry.micros?["caffeine"] ?? 0) > 20)
        }
    }

    @Test func theirOwnDrinksMostLoggedFirst() {
        let model = TestEnvironment().model()
        model.onboard()
        func drink(_ name: String, _ daysAgo: Double) -> FoodEntry {
            FoodEntry(
                date: Date().addingTimeInterval(-daysAgo * 86_400), name: name, foodID: "off:\(name)", amountLabel: "330 ml",
                nutrients: Nutrients(kcal: 139, protein: 0, carbs: 35, fat: 0), fluid: 330, source: .search)
        }
        model.store.save([drink("Cola", 1), drink("Cola", 2), drink("Kombucha", 1), drink("Kefir", 61), drink("Coffee", 1)])
        model.reload()
        #expect(model.usualDrinks.map(\.name) == ["Cola", "Kombucha"])
    }

    @Test func volumesAsTheyRead() {
        #expect(
            [0, 236.6, 999.4, 1_000, 1_249, 3_000].map { Format.volume($0, ounces: false) }
                == ["0 ml", "237 ml", "999 ml", "1 L", "\(Format.number(1.2)) L", "3 L"])
        #expect([0, 236.6, 500, 3_000].map { Format.volume($0, ounces: true) } == ["0 fl oz", "8 fl oz", "17 fl oz", "101 fl oz"])
    }

    @Test func oneSentenceAboutCaffeine() {
        let today = Day.today
        let bedtime = today.at(hour: 22, minute: 30)
        // `mg` so many hours before bed, and what was had on each of the three mornings before.
        func advice(_ mg: Double, hoursBefore: Double = 15, cutBack: CaffeineCutBack? = nil, before: Double? = nil) -> String? {
            func coffee(_ mg: Double, at date: Date) -> FoodEntry {
                FoodEntry(
                    date: date, name: "Coffee", amountLabel: "1 cup", nutrients: Nutrients(kcal: 2, protein: 0, carbs: 0, fat: 0),
                    micros: ["caffeine": mg], source: .search)
            }
            var entries = [coffee(mg, at: bedtime.addingTimeInterval(-hoursBefore * 3600))]
            if let before { entries += (1...3).map { coffee(before, at: today.adding(days: -$0).at(hour: 8, minute: 0)) } }
            return DrinksSection(day: today).advice(
                Caffeine.report(day: today, entries: entries, supplements: [], bedtime: bedtime, limit: 400, cutBack: cutBack, complete: []))
        }
        let cut = CaffeineCutBack(start: today, from: 400, goal: 200)
        #expect(advice(95) == nil)
        #expect(advice(500, hoursBefore: 9) == "Over today's 400 mg. Decaf, or half-caf, for anything else today.")
        #expect(advice(330, cutBack: cut) == "Over today's 320 mg step. Decaf, or half-caf, for anything else today.")
        // Two half-lives before bed: a quarter of 248 is left.
        let cutoff = Format.time(bedtime.addingTimeInterval(-8 * 3600))
        #expect(
            advice(248, hoursBefore: 10)
                == "About 62 mg will still be active at \(Format.time(bedtime)). Caffeine before \(cutoff) leaves less in the way of deep sleep.")
        #expect(advice(95, cutBack: cut) == "Cutting back: up to 320 mg this week, 200 mg from \(Format.day(today.adding(days: 14))).")
        #expect(
            advice(95, before: 450) == "You've averaged 450 mg a day this week. Cut back a step a week to keep the headaches away.")
    }

    @Test func waterIsLoggedWithUndo() throws {
        let model = TestEnvironment().model()
        model.onboard()
        model.addWater(ml: 500)
        #expect(model.water.map(\.ml) == [500])
        let toast = try #require(model.toast)
        #expect(toast.undoWater.count == 1)
        model.undo(toast)
        #expect(model.water.isEmpty)
    }

    @Test func aMealPlanForTheSameStartReplacesTheOneNotStarted() {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let monday = model.planStart(tomorrow: false)
        #expect(monday.weekday == .monday)
        #expect((1...7).contains(model.today.days(until: monday)))
        #expect(model.planStart(tomorrow: true) == model.today.adding(days: 1))

        let preferences = PlanPreferences(slots: [.lunch, .dinner])
        let first = model.makeMealPlan(preferences: preferences, start: monday)
        let second = model.makeMealPlan(preferences: preferences, start: monday)
        #expect(second.id == first.id, "a screen showing the week shows the new one")
        #expect(model.mealPlans.count == 1)
        #expect(model.mealPlan?.id == first.id)
    }

    @Test func aMealPlanBeingEatenFromIsKeptWhenTheNextIsMade() {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let current = model.makeMealPlan(preferences: PlanPreferences(slots: [.dinner]), start: model.today.adding(days: -1))
        let next = model.makeMealPlan(preferences: PlanPreferences(slots: [.dinner]), start: current.end.adding(days: 1))
        #expect(Set(model.mealPlans.map(\.id)) == [current.id, next.id])
        #expect(model.mealPlan(covering: model.today)?.id == current.id)
    }

    @Test func otherDishesKeepTheDaysEatenAndTheMealsLogged() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let plan = model.makeMealPlan(preferences: PlanPreferences(slots: Set(MealSlot.allCases)), start: model.today.adding(days: -1))
        let lunch = try #require(plan.meals.first { $0.day == model.today && $0.slot == .lunch })
        model.logPlanned(lunch, in: plan)
        let logged = try #require(model.mealPlans.first { $0.id == plan.id })
        let eaten = logged.meals.filter { $0.day < model.today } + [lunch]
        let before = Set(model.swappableRecipes(in: logged))
        #expect(!before.isEmpty)

        model.shuffleMealPlan(logged)
        let shuffled = try #require(model.mealPlans.first { $0.id == plan.id }, "the same plan, so a screen showing it shows the new dishes")
        #expect(model.mealPlans.count == 1)
        #expect(eaten.allSatisfy(shuffled.meals.contains), "yesterday and the lunch logged today, as they were")
        #expect(model.isLogged(lunch, in: shuffled))
        let upcoming = shuffled.meals.filter { $0.day >= model.today && shuffled.logged[$0.id] == nil }
        #expect(!upcoming.isEmpty)
        #expect(upcoming.allSatisfy { !before.contains($0.recipeID) }, "every dish still to come is another")

        // Again: another set again, not the first one back.
        model.shuffleMealPlan(shuffled)
        let again = try #require(model.mealPlans.first { $0.id == plan.id })
        #expect(again.meals.filter { $0.day >= model.today && again.logged[$0.id] == nil }.map(\.recipeID) != upcoming.map(\.recipeID))
        #expect(eaten.allSatisfy(again.meals.contains))
    }

    @Test func aWeekThatsOverHasNoOtherDishes() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let made = model.makeMealPlan(preferences: PlanPreferences(slots: [.dinner]), start: model.today.adding(days: -9))
        let past = try #require(model.mealPlans.first { $0.id == made.id })
        #expect(model.swappableRecipes(in: past).isEmpty)
        model.shuffleMealPlan(past)
        #expect(model.mealPlans.first { $0.id == past.id } == past, "left as it was, not even saved again")
    }

    @Test func aPlannedMealLogsTodayAtNowEvenAfterAPickedTime() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let plan = model.makeMealPlan(preferences: PlanPreferences(slots: Set(MealSlot.allCases)), start: model.today.adding(days: -1))
        let meal = try #require(plan.meals.first { $0.day == model.today })

        // "+" on a moment two hours ago, then the logger closed: closing it drops the time.
        model.openLogger(.search, at: Date().addingTimeInterval(-7200))
        model.logger = nil
        #expect(model.loggerTime == nil)

        let logging = Date()
        model.logPlanned(meal, in: plan)
        let logged = Date()
        let entry = try #require(model.entries.last)
        #expect(entry.source == .plan)
        #expect(entry.date > logging.addingTimeInterval(-1) && entry.date < logged.addingTimeInterval(1), "now, not two hours ago")
        #expect(entry.day == model.today)
        let saved = try #require(model.mealPlans.first { $0.id == plan.id })
        #expect(model.isLogged(meal, in: saved))
    }
}
