#if DEBUG
import Foundation
import FoodDatabase
import FoodIntelligence
import MealPlanner
import NutritionEngine
import OSLog
import SystemCore
import SystemStore

/// Three and a half weeks of a believable person: logging most days, weighing in most mornings,
/// eating a little under a true maintenance of 2,600 kcal. Debug builds only (-seedSampleData), and
/// the same person each time: the randomness is seeded.
enum SampleData {
    @MainActor
    static func seedIfEmpty(_ model: AppModel) {
        guard model.entries.isEmpty, model.profile == nil else { return }
        // -imperial: the same person in pounds and inches, as the Watch's sample has it.
        let imperial = LaunchOptions.current.has("-imperial")
        var profile =
            model.sharedProfile
            ?? SharedProfile(
                goals: [.biggerAndStronger, .leaner], schedule: TrainingSchedule(daysPerWeek: 4),
                experience: .intermediate, sex: .male, birthYear: 1991, heightCm: 180,
                units: UnitPreference(weight: imperial ? .lb : .kg, length: imperial ? .inch : .cm), createdBy: .macroTrack)
        profile.updatedAt = Date()
        let days = 24
        let start = Day.today.adding(days: -days)
        model.store.save(ProfileRecord(profile))
        model.store.save(MacroSettings(id: MacroSettings.singletonID, onboardedAt: start.date(), assessmentStart: start, dietHistory: .none))

        // What, how much, and when (hours): three meals and a couple of snacks on most days.
        // -sampleProcessed eats the convenient way instead, for the food-quality views.
        let menu: [(String, Double, Double)] =
            LaunchOptions.current.has("-sampleProcessed")
            ? [
                ("toaster pastries", 100, 8), ("cola", 370, 8.05),
                ("chicken nuggets", 170, 12.5), ("french fries", 130, 12.55),
                ("pepperoni pizza", 220, 19), ("broccoli", 90, 19.05),
                ("whey protein", 35, 15.5), ("apple", 180, 16.5),
            ]
            : [
                ("oats", 80, 8), ("greek yogurt", 170, 8.05), ("banana", 120, 8.1),
                ("chicken breast", 150, 12.5), ("white rice cooked", 200, 12.55), ("broccoli", 90, 12.6),
                ("salmon", 160, 19), ("potato", 250, 19.05), ("olive oil", 12, 19.1),
                ("almonds", 30, 15.5), ("apple", 180, 16.5),
            ]
        var foods: [String: Food] = [:]
        for (query, _, _) in menu where foods[query] == nil {
            if let food = model.catalog.search(query, limit: 1).first?.food { foods[query] = food }
        }

        var rng = SampleRandom(seed: 2_600)
        // -sampleEmptyYesterday leaves yesterday's food out, for Today's "Catch up".
        let skipped = LaunchOptions.current.has("-sampleEmptyYesterday") ? start.adding(days: days - 1) : nil
        var kg = 84.0
        var entries: [FoodEntry] = []
        var weighIns: [WeighIn] = []
        var statuses: [DayStatus] = []
        for i in 0..<days {
            let day = start.adding(days: i)
            if Double.random(in: 0...1, using: &rng) < 0.9 {
                let water = i < 7 ? 0.8 * (1 - Double(i) / 7) : 0
                weighIns.append(WeighIn(date: day.at(hour: 7, minute: 0), kg: kg + water + Double.random(in: -0.5...0.5, using: &rng)))
            }
            var eaten = 0.0
            // The draw is made either way, so the other days stay the same person's.
            if Double.random(in: 0...1, using: &rng) < 0.85, day != skipped {
                for (query, grams, hour) in menu where Double.random(in: 0...1, using: &rng) < 0.85 {
                    let date = day.at(minutes: Int((hour * 60).rounded()))
                    let scale = Double.random(in: 0.8...1.25, using: &rng)
                    if let food = foods[query] {
                        let unit = PortionUnit(id: "g", label: "g", kind: .mass, amount: 1)
                        let n = food.nutrients(for: grams * scale)
                        eaten += n.kcal
                        entries.append(
                            FoodEntry(
                                date: date, name: food.name, brand: food.brand, foodID: food.id,
                                amountLabel: FoodUnits.label(count: (grams * scale).rounded(), unit: unit), grams: grams * scale,
                                nutrients: n, micros: food.extras(for: grams * scale), processing: food.processing,
                                fermented: food.fermented, source: .search, updatedAt: date))
                    } else {
                        let n = Nutrients(kcal: 220 * scale, protein: 15 * scale, carbs: 22 * scale, fat: 7 * scale)
                        eaten += n.kcal
                        entries.append(
                            FoodEntry(
                                date: date, name: query.capitalized, amountLabel: "\(Int(grams)) g",
                                grams: grams, nutrients: n, source: .search, updatedAt: date))
                    }
                }
                statuses.append(DayStatus(day: day, state: .complete))
            }
            kg += ((eaten > 0 ? eaten : 2300) - 2600) / Energy.kcalPerKg
        }
        model.store.save(entries)
        model.store.save(weighIns)
        model.store.save(statuses)
        // Breakfast and lunch saved as meals, as the person would from the last time each was eaten whole.
        let moments = Timeline.moments(entries)
        for (name, queries) in [
            ("Oats and yogurt", ["oats", "greek yogurt", "banana"]), ("Chicken and rice", ["chicken breast", "white rice cooked", "broccoli"]),
        ] {
            let ids = Set(queries.compactMap { foods[$0]?.id })
            // -sampleNoMeals: for Foods' Meals with nothing saved yet.
            guard !LaunchOptions.current.has("-sampleNoMeals"), ids.count == queries.count,
                let moment = moments.last(where: { ids.isSubset(of: $0.entries.compactMap(\.foodID)) })
            else { continue }
            model.store.save(SavedMeal(name: name, from: moment.entries.filter { $0.foodID.map(ids.contains) ?? false }, updatedAt: moment.end))
        }
        model.reload()
        // The scores day by day since they began, arriving at today's.
        model.store.save(scores(arrivingAt: StatsBoard.lines(shared: model.shared, today: model.today), since: start, today: model.today))
        model.recompute()
        if LaunchOptions.current.has("-seedPlan"), let plan = model.recommendation {
            model.start(plan)
        }
        // A week of meals being eaten from, started yesterday: Today shows its meals.
        if LaunchOptions.current.has("-seedMealPlan") {
            model.makeMealPlan(preferences: PlanPreferences(slots: Set(MealSlot.allCases)), start: .today.adding(days: -1))
        }
    }

    /// A coach's numbers as the person's own targets, 180 g protein, 210 g carbs and 60 g fat (2,100
    /// kcal), for Plan's card and the sheet with them on (-seedOwnTargets, after -seedSampleData): from
    /// today over a plan (-seedPlan), else set at onboarding, so the assessment ran under them.
    @MainActor
    static func seedOwnTargets(_ model: AppModel) {
        guard model.onboarded, let analysis = model.analysis else { return }
        let coach = MacroTargets.grams(protein: 180, carbs: 210, fat: 60)
        if model.plan != nil {
            model.setOwnTargets(coach)
        } else if let start = model.settings.assessmentStart {
            model.store.save(OwnTargets.record(coach, on: start, expenditure: analysis.maintenance.formula, plan: nil))
            model.reload()
        }
    }

    /// The plan as if it began ten days ago, its first check-in then, so this launch's weekly
    /// check-in applies itself and Today shows it, whatever day it is (-seedCheckIn, after
    /// -seedSampleData -seedPlan).
    @MainActor
    static func seedCheckIn(_ model: AppModel) {
        guard var plan = model.plan, let analysis = model.analysis else { return }
        let begun = model.today.adding(days: -10)
        for index in plan.phases.indices { plan.phases[index].start = plan.phases[index].start.adding(days: -10) }
        model.store.save(plan)
        for old in model.store.all(CheckIn.self) { model.store.delete(CheckIn.self, id: old.id) }
        model.store.save(
            CheckIns.start(
                plan, today: begun, maintenance: analysis.maintenance.kcal, weightKg: analysis.trend.latest?.trend ?? 84,
                referenceKg: analysis.referenceKg, restingKcal: analysis.restingKcal))
        // Starting the plan saw to today's check-in; this one hasn't been seen.
        model.updateSettings { $0.checkInPutAway = nil }
    }

    /// A plan of one phase from today, as choosing it on Plan starts one, in place of the
    /// recommendation (-seedPhase leanBulk, or any `PhaseKind`; after -seedSampleData): for a phase
    /// the sample person isn't recommended.
    @MainActor
    static func seedPhase(_ model: AppModel, _ kind: PhaseKind) {
        guard model.onboarded else { return }
        model.choose(kind, over: model.recommendation)
    }

    /// Stadig Lift's deload week on the shared calendar, as Stadig Lift publishes it, starting `days`
    /// from today: Plan shows it coming, and once it runs Today and Plan have its targets (-seedDeload,
    /// today, or -seedDeload 3; after -seedSampleData and -seedPlan or -seedPhase). Only with
    /// -inMemoryStore, whose shared container is a temporary folder: a made-up calendar in the App
    /// Group would be Stadig Lift's until it next publishes.
    @MainActor
    static func seedDeload(_ model: AppModel, in days: Int) {
        guard !model.shared.isAppGroup else {
            appLog.error("-seedDeload needs -inMemoryStore, so the real calendar is left alone")
            return
        }
        let start = model.today.adding(days: days)
        let end = start.adding(days: 6)
        let calendar = SystemCalendar(
            currentBlock: DayRange(start.adding(weeks: -5), end), deloads: [DayRange(start, end)], checkIns: [end], publishedBy: .liftTrack)
        do {
            try model.shared.write(calendar, to: .calendar, by: .liftTrack)
        } catch {
            appLog.error("Couldn't seed the deload: \(error.localizedDescription)")
        }
        model.readShared()
    }

    // MARK: The plan Stadig Macro runs

    /// Three weeks into a cut Stadig Macro runs (Leaner is among the sample person's goals), with
    /// Stadig Lift's tape of 89 cm two days ago, 6 cm over the default finish line at 180 cm: this
    /// launch's weekly check-in is due, applies itself with the tape on it, and asks how the week felt
    /// (-seedManagedCut, after -seedSampleData; only with -inMemoryStore, as -seedDeload).
    @MainActor
    static func seedManagedCut(_ model: AppModel) {
        let tape = BodyMeasurements(day: model.today.adding(days: -2), waistCm: 89)
        guard publish(AppSummary(app: .liftTrack, measurements: tape), to: model) else { return }
        startManagedCut(model)
    }

    /// The same cut with Stadig Lift's deload week running since two days ago and its strength
    /// falling: the deload decides a slow gain after it, the data's call, so Today and Plan offer Keep
    /// cutting beside the week's questions (-seedCutDecision, after -seedSampleData; only with
    /// -inMemoryStore).
    @MainActor
    static func seedCutDecision(_ model: AppModel) {
        guard !model.shared.isAppGroup else {
            appLog.error("-seedCutDecision needs -inMemoryStore, so Stadig Lift's real files are left alone")
            return
        }
        startManagedCut(model)
        let falling = StatReading(stat: .strength, score: 55, label: "Strength", trend: .regressing)
        guard publish(AppSummary(app: .liftTrack, stats: [falling]), to: model) else { return }
        seedDeload(model, in: -2)
    }

    /// The same cut at Stadig Lift's deload with two tapes under the default finish line of 83 cm, 80.5
    /// on the check-in three days ago and 80 in Stadig Lift yesterday: the deload decides the finish,
    /// and Today offers Change goal and Not now (-seedFinishLine, after -seedSampleData; only with
    /// -inMemoryStore).
    @MainActor
    static func seedFinishLine(_ model: AppModel) {
        guard !model.shared.isAppGroup else {
            appLog.error("-seedFinishLine needs -inMemoryStore, so Stadig Lift's real files are left alone")
            return
        }
        startManagedCut(model, tapeThreeDaysAgo: 80.5)
        let tape = BodyMeasurements(day: model.today.adding(days: -1), waistCm: 80)
        guard publish(AppSummary(app: .liftTrack, measurements: tape), to: model) else { return }
        seedDeload(model, in: -2)
    }

    /// The same cut, made for Leaner alone, with the goals both apps share now Bigger and stronger, as
    /// if changed in Stadig Lift: Today and Plan say the goals have changed and offer Replan
    /// (-seedGoalsChanged, after -seedSampleData; only with -inMemoryStore, since the shared profile
    /// is Stadig Lift's too).
    @MainActor
    static func seedGoalsChanged(_ model: AppModel) {
        guard !model.shared.isAppGroup else {
            appLog.error("-seedGoalsChanged needs -inMemoryStore, so the shared profile is left alone")
            return
        }
        startManagedCut(model, goals: [.leaner])
        guard var profile = model.profile else { return }
        profile.goals = [.biggerAndStronger]
        model.save(profile: profile)
    }

    /// A week's vacation three weeks from today, so the mini-cut's length offers "Until your trip"
    /// (-seedTrip, after -seedSampleData, with -tab plan -sheet phase -miniCutLength; only with
    /// -inMemoryStore, since life modes are shared with Stadig Lift).
    @MainActor
    static func seedTrip(_ model: AppModel) {
        guard !model.shared.isAppGroup else {
            appLog.error("-seedTrip needs -inMemoryStore, so the shared life modes are left alone")
            return
        }
        let start = model.today.adding(days: 21)
        _ = model.save(lifeMode: LifeModePeriod(kind: .vacation, start: start, end: start.adding(days: 6), createdBy: .macroTrack))
    }

    /// A cut Stadig Macro runs, begun three weeks ago, made for `goals` (the profile's unless given):
    /// its first check-in that day and none since, so this launch's weekly check-in is due and asks
    /// how the week felt; with `tapeThreeDaysAgo`, a check-in three days ago carrying that waist, and
    /// none due. The cut's id is from its start, as a phase Stadig Macro plans has it.
    @MainActor
    private static func startManagedCut(_ model: AppModel, goals: [OutcomeGoal]? = nil, tapeThreeDaysAgo waist: Double? = nil) {
        guard model.onboarded, let analysis = model.analysis else { return }
        let begun = model.today.adding(days: -21)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: begun), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: begun)
        model.start(
            PhasePlan(
                phases: [cut], headline: "A cut paced by your waist.", reasons: [], confidence: nil, arc: "", managed: true,
                goals: goals ?? model.profile?.goals))
        guard let plan = model.plan else { return }
        for old in model.store.all(CheckIn.self) { model.store.delete(CheckIn.self, id: old.id) }
        let weight = analysis.trend.latest?.trend ?? 84
        func checkIn(_ day: Day) -> CheckIn {
            CheckIns.start(
                plan, today: day, maintenance: analysis.maintenance.kcal, weightKg: weight, referenceKg: analysis.referenceKg,
                restingKcal: analysis.restingKcal)
        }
        model.store.save(checkIn(begun))
        if let waist {
            let day = model.today.adding(days: -3)
            var taped = checkIn(day)
            taped.waist = TapeReading(cm: waist, day: day)
            model.store.save(taped)
        }
        // Starting the plan saw to today's check-in; the week's hasn't been seen.
        model.updateSettings { $0.checkInPutAway = nil }
        // The months after the cut as Stadig Macro lays them out when Replan carries a cut on: the
        // forecast to the finish line, its blocks counted from the cut's check-ins. Saved under the
        // plan's id, as the plan's own changes are, so the check-ins stay as they are.
        guard let stored = model.plan, let input = model.analysis?.managedInput else { return }
        var laid = ManagedPlan.replan(stored, input: input)
        laid.id = stored.id
        laid.created = stored.created
        laid.goals = stored.goals
        laid.updatedAt = max(Date(), stored.updatedAt.addingTimeInterval(0.001))
        model.store.save(laid)
        model.reload()
    }

    /// Stadig Lift's summary, written as Stadig Lift writes it. Only with -inMemoryStore, whose shared
    /// container is a temporary folder: a made-up summary in the App Group would be Stadig Lift's
    /// until it next publishes.
    @MainActor
    private static func publish(_ summary: AppSummary, to model: AppModel) -> Bool {
        guard !model.shared.isAppGroup else {
            appLog.error("Seeding Stadig Lift's summary needs -inMemoryStore, so the real one is left alone")
            return false
        }
        do {
            try model.shared.write(summary, to: .summary(.liftTrack), by: .liftTrack)
        } catch {
            appLog.error("Couldn't seed Stadig Lift's summary: \(error.localizedDescription)")
            return false
        }
        model.readShared()
        return true
    }

    /// The scores each day from `start` to yesterday, as the person's store would have recorded them,
    /// arriving at today's: Discipline up as the targets settled, Vitality down a point with the odd
    /// day missed. The same path every launch.
    static func scores(arrivingAt lines: [StatLine], since start: Day, today: Day) -> [ScoreDayRecord] {
        let rise: [StatKind: Double] = [.discipline: 2.6, .vitality: -1.3]
        let now = lines.compactMap { line in line.sources.first { $0.app == .macroTrack }?.exact.map { (stat: line.stat, score: $0) } }
        let span = Double(max(1, start.days(until: today)))
        return stride(from: start.days(until: today), to: 0, by: -1).map { back in
            let day = today.adding(days: -back)
            var scores: [StatKind: Double] = [:]
            for (stat, score) in now {
                let wobble = 0.2 * sin(Double(day.ordinal + 7 * stat.rawValue.count))
                scores[stat] = ((score - (rise[stat] ?? 0) * Double(back) / span + wobble) * 10).rounded() / 10
            }
            return ScoreDayRecord(day: day, scores: scores, updatedAt: day.at(hour: 21, minute: 0))
        }
    }

    /// Food logged ahead: dinner later today if there's a later today, then lunch and dinner on the
    /// next two days. Debug builds only (-seedUpcoming; it needs -seedSampleData).
    @MainActor
    static func seedUpcoming(_ model: AppModel) {
        func food(_ name: String, kcal: Double, at date: Date) -> FoodEntry {
            FoodEntry(
                date: date, name: name, amountLabel: "1 serving",
                nutrients: Nutrients(kcal: kcal, protein: kcal / 15, carbs: kcal / 9, fat: kcal / 30),
                source: .search)
        }
        let today = model.today
        var foods: [FoodEntry] = []
        let dinner = today.at(hour: 19, minute: 0)
        if dinner > Date() { foods.append(food("Salmon and rice", kcal: 650, at: dinner)) }
        for offset in 1...2 {
            let day = today.adding(days: offset)
            foods.append(food("Chicken salad", kcal: 480, at: day.at(hour: 12, minute: 30)))
            foods.append(food("Pasta bake", kcal: 720, at: day.at(hour: 19, minute: 0)))
        }
        model.store.save(foods)
        model.reload()
    }

    /// Today eaten as yesterday was up to 5 PM, where that time has passed: breakfast, lunch and the
    /// afternoon snacks, so an evening has dinner left to fit (-seedToday).
    @MainActor
    static func seedToday(_ model: AppModel, now: Date = Date()) {
        let yesterday = model.today.adding(days: -1)
        let copies = model.allEntries(on: yesterday).compactMap { entry -> FoodEntry? in
            let clock = Calendar.current.dateComponents([.hour, .minute], from: entry.date)
            guard (clock.hour ?? 0) < 17 else { return nil }
            let date = model.today.at(hour: clock.hour ?? 0, minute: clock.minute ?? 0)
            return date < now ? LogAgain.copy(entry, to: date) : nil
        }
        model.store.save(copies)
        model.reload()
    }

    /// Years of the same log (`LongHistory`), through the real store, to see the app with a long
    /// history and measure it. Debug builds only (-seedLongHistory, 5 years unless a number follows).
    @MainActor
    static func seedLongHistory(_ model: AppModel, years: Int) {
        guard model.entries.isEmpty, model.profile == nil else { return }
        let history = LongHistory(years: years)
        var settings = history.settings
        settings.id = MacroSettings.singletonID
        model.store.save(ProfileRecord(history.profile))
        model.store.save(settings)
        model.store.save(history.plan)
        model.store.save(history.entries)
        model.store.save(history.weighIns)
        model.store.save(history.statuses)
        model.store.save(history.checkIns)
        model.store.save(history.supplements)
        model.store.save(history.supplementLogs)
        model.store.save(history.water)
        model.store.save(history.fasts)
        model.store.save(history.savedMeals)
        model.reload()
    }

    /// A meal as if the model had read it, ready to check, since a simulator may have no model.
    /// Debug builds only (-seedReview, with -log describe): one of the person's own foods at 300
    /// kcal, and something it couldn't match.
    @MainActor
    static func seedReview(_ session: LoggerSession, _ model: AppModel) {
        guard LaunchOptions.current.has("-seedReview"), session.review == nil else { return }
        let name = "Beef stew"
        let stew =
            model.customFoods.first { $0.food.name == name }?.food
            ?? model.save(
                customFood: Food(
                    id: "seed-stew", name: name, basis: .serving, nutrients: Nutrients(kcal: 300, protein: 25, carbs: 20, fat: 13), source: .custom))
        guard let serving = FoodUnits.units(for: stew).first else { return }
        let seen = [
            GuessedItem(
                seenName: name, seenBrand: nil, match: FoodMatch(food: stew, score: 1, personal: true), alternatives: [], unit: serving, count: 1,
                nutrients: stew.nutrients, sure: true, approximate: false),
            GuessedItem(
                seenName: "Mystery sauce", seenBrand: nil, match: nil, alternatives: [], unit: nil, count: 1, nutrients: .zero, sure: false,
                approximate: true),
        ]
        let guess = MealGuess(scene: nil, isFood: true, items: seen, engine: .onDevice, seconds: 1)
        session.review = MealReview(guess: guess, source: .description, mode: session.mode, corrected: model.corrected)
    }

    /// A stand-in for Apple's model reading a description, for a simulator or a Mac without it
    /// (-stubDescribe): after a moment, any words are a bowl of rice, black beans and chicken, and a
    /// salsa the catalog hasn't got. Debug builds only.
    @MainActor
    static func stubDescribe(_ model: AppModel) {
        let catalog = model.catalog
        model.ai.describeStub = { _ in
            try await Task.sleep(for: .seconds(2))
            let parts = [("Rice, white, cooked", "rice white cooked"), ("Black beans", "black beans canned"), ("Chicken", "chicken breast roasted")]
            var items: [GuessedItem] = []
            for (name, query) in parts {
                guard let food = await Task.detached(operation: { catalog.search(query, personal: [], limit: 1).first?.food }).value else { continue }
                let usual = FoodUnits.suggested(for: food)
                items.append(
                    GuessedItem(
                        seenName: name, seenBrand: nil, match: FoodMatch(food: food, score: 3, personal: false), alternatives: [], unit: usual.unit,
                        count: usual.count, nutrients: FoodUnits.nutrients(food, count: usual.count, unit: usual.unit), sure: true, approximate: true)
                )
            }
            items.append(
                GuessedItem(
                    seenName: "Salsa verde", seenBrand: nil, match: nil, alternatives: [], unit: nil, count: 1, nutrients: .zero, sure: false,
                    approximate: true))
            return MealGuess(scene: nil, isFood: true, items: items, engine: .onDevice, seconds: 2)
        }
    }

    /// The stack from the design brief, two weeks of it taken, and drinks: fish oil and a
    /// multivitamin in the morning, pre-workout in the afternoon on training days, the multi again
    /// in the evening and a sleep gummy at bedtime; coffee most mornings, an energy drink some
    /// afternoons, and some water. Debug builds only (-seedSupplements).
    @MainActor
    static func seedSupplements(_ model: AppModel) {
        guard model.supplements.isEmpty, model.profile != nil else { return }
        func label(_ query: String, fallback: SupplementFacts) -> SupplementFacts {
            model.supplementCatalog?.search(query, limit: 1).first ?? fallback
        }
        func custom(_ name: String, _ count: Double, _ unit: String, _ lines: [(String, Double, String)]) -> SupplementFacts {
            SupplementFacts(
                id: "custom:\(name)", name: name, servingCount: count, unit: unit,
                ingredients: lines.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: $0.2) }, source: .custom)
        }
        // With its barcode, catalog or not: a UI test scans it.
        var fishOil = custom("Fish Oil 1200 mg", 1, "softgel", [("Calories", 10, "kcal"), ("EPA", 216, "mg"), ("DHA", 144, "mg")])
        fishOil.barcode = "00031604010539"
        let fish = model.supplementCatalog?.supplement(barcode: "031604010539") ?? fishOil
        let multi = label(
            "centrum adults multivitamin",
            fallback: custom(
                "Multivitamin", 1, "tablet",
                [
                    ("Vitamin D3", 25, "mcg"), ("Vitamin C", 90, "mg"), ("Zinc", 11, "mg"), ("Magnesium", 50, "mg"), ("Vitamin B12", 25, "mcg"),
                ]))
        let pre = label(
            "c4 original pre workout",
            fallback: custom(
                "Pre-Workout", 1, "scoop",
                [
                    ("Calories", 5, "kcal"), ("Caffeine Anhydrous", 150, "mg"), ("Beta-Alanine", 1.6, "g"),
                ]))
        let sleep = custom("Sleep Gummies", 2, "gummy", [("Calories", 15, "kcal"), ("Magnesium", 50, "mg"), ("Melatonin", 3, "mg")])
        let stack = [
            Supplement(facts: fish, doses: [Dose(time: .morning, count: 2)]),
            Supplement(facts: multi, doses: [Dose(time: .morning, count: 1), Dose(time: .evening, count: 1)]),
            Supplement(facts: pre, doses: [Dose(time: .afternoon, count: 1, days: .trainingDays)]),
            Supplement(facts: sleep, doses: [Dose(time: .bedtime, count: 2)]),
        ]
        model.store.save(stack)
        model.reload()

        var rng = SampleRandom(seed: 14)
        var logs: [SupplementLog] = []
        var drinks: [FoodEntry] = []
        var water: [WaterLog] = []
        let coffee = model.food(id: "usda:171890")
        let energy = model.catalog.food(barcode: "070847811169") ?? model.catalog.search("monster energy", limit: 1).first?.food
        for offset in 1...14 {
            let day = model.today.adding(days: -offset)
            for dose in model.doses(on: day) where Double.random(in: 0...1, using: &rng) < 0.85 {
                let date = day.at(minutes: model.settings.minutes(dose.dose.time)).addingTimeInterval(
                    Double(Int.random(in: -20...40, using: &rng)) * 60)
                logs.append(SupplementLog(supplement: dose.supplement, doseID: dose.dose.id, date: date, day: day, count: dose.dose.count))
            }
            if let coffee {
                for cup in 0..<(Double.random(in: 0...1, using: &rng) < 0.5 ? 2 : 1) {
                    let date = day.at(minutes: 450 + cup * 180)
                    drinks.append(sampleDrink(coffee, ml: 237, date: date, name: "Coffee"))
                }
            }
            if let energy, Double.random(in: 0...1, using: &rng) < 0.4 {
                drinks.append(sampleDrink(energy, ml: 473, date: day.at(hour: 15, minute: 30), name: nil))
            }
            for hour in [9.0, 12.0, 15.0, 18.0] where Double.random(in: 0...1, using: &rng) < 0.7 {
                water.append(WaterLog(date: day.at(minutes: Int(hour * 60)), ml: 500))
            }
        }
        if let coffee { drinks.append(sampleDrink(coffee, ml: 237, date: model.today.at(hour: 7, minute: 30), name: "Coffee")) }
        model.store.save(logs)
        model.store.save(drinks)
        model.store.save(water)
        // Stamped later than the settings it edits, as every settings change is, then reloaded.
        model.updateSettings { $0.tracksDrinks = true }
    }

    /// Meal timing on, with an overnight fast pushed to 16 hours earlier in the week (-seedMealTiming); with
    /// `fast`, a 24-hour fast running from last night's dinner too (-seedFast). Needs Stadig Macro set
    /// up, which -seedSampleData does.
    @MainActor
    static func seedMealTiming(_ model: AppModel, fast: Bool) {
        guard model.profile != nil else { return }
        model.updateSettings { $0.tracksMealTiming = true }
        // The latest evening at least two days back with its dinner logged.
        let nights = (2...7).map { model.today.adding(days: -$0) }
        let dinners = nights.lazy.compactMap { night in
            MealTiming.lastMeal(before: night.at(hour: 23, minute: 0), entries: model.entries(on: night)).map { (night, $0) }
        }
        if model.fasts.isEmpty, let (night, dinner) = dinners.first(where: { $0.1.end >= $0.0.at(hour: 18, minute: 0) }) {
            // Breakfast skipped, so the fast ran its 16 hours.
            let end = dinner.end.addingTimeInterval(16 * 3600)
            for entry in model.entries(on: night.adding(days: 1)) where entry.date > dinner.end && entry.date < end {
                model.store.delete(FoodEntry.self, id: entry.id)
            }
            model.store.save(Fast(start: dinner.end, goalHours: 16, end: end))
            model.reload()
        }
        if fast, model.analysis?.fast == nil { model.startFast(goalHours: 24) }
    }

    /// The same person every launch (SplitMix64), so screens and UI tests see the same weeks.
    struct SampleRandom: RandomNumberGenerator {
        private var state: UInt64

        init(seed: UInt64) { state = seed }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    @MainActor
    private static func sampleDrink(_ food: Food, ml: Double, date: Date, name: String?) -> FoodEntry {
        let unit = PortionUnit(
            id: food.basis == .ml ? "ml" : "g", label: food.basis == .ml ? "ml" : "g", kind: food.basis == .ml ? .volume : .mass, amount: 1)
        var micros = FoodUnits.micros(food, count: ml, unit: unit)
        if micros["caffeine"] == nil { micros["caffeine"] = Caffeine.estimate(name: food.name, brand: food.brand, grams: ml) }
        return FoodEntry(
            date: date, name: name ?? food.name, brand: food.brand, foodID: food.id, amountLabel: FoodUnits.label(count: ml, unit: unit),
            grams: ml, unitID: unit.id, count: ml, nutrients: FoodUnits.nutrients(food, count: ml, unit: unit), micros: micros,
            processing: food.processing, fermented: food.fermented, fluid: ml, source: .drink, updatedAt: date)
    }
}
#endif
