import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemStore

@testable import MealPlanner

/// The person in the backups kept to test against, `ios.macrobackup` and `android.macrobackup` in MealPlanner's fixtures. Nobody: every
/// name and number here is made up, with fixed ids and dates, so the files come out the same whenever they're written. The packaged
/// foods are in no shop: their barcodes begin with 29, which is kept for what a shop labels itself, and only USDA's foods are real.
///
/// It has every kind of record the app keeps, what older versions stored (settings with nothing but what they've always had, a life mode
/// and a meal plan at schema 1), what a newer one might (a food at a schema nobody has reached, a kind nobody knows), two deletions, and
/// text that has to be escaped or isn't ASCII. Every number is one somebody could have: a damaged one is held as it's read
/// (`DamagedRecordsTests`), and this is about what comes back as it was.
enum GoldenBackup {
    /// Monday 19 October 2026, 05:00 UTC: seven in the morning in Oslo, where this person's days are.
    static let start = Date(timeIntervalSince1970: 1_792_386_000)
    static let monday = Day(year: 2026, month: 10, day: 19)
    /// When it's made: Thursday morning, with lunch already logged and a fast running.
    static let created = at(days: 3)

    /// Set to write the files again rather than compare with them.
    static var isWriting: Bool { ProcessInfo.processInfo.environment["UPDATE_BACKUPS"] != nil }

    /// A golden backup's place in the source tree: an app's test bundle has no copy of a package's fixtures.
    static func url(_ name: String) -> URL {
        URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../Packages/MealPlanner/Tests/MealPlannerTests/Fixtures/Backups/\(name)").standardizedFileURL
    }

    static func file() throws -> BackupFile {
        BackupFile(app: .macroTrack, created: created, records: try records(), shared: try shared())
    }

    static func id(_ n: Int) -> UUID {
        let tail = String(n)
        return UUID(uuidString: "00000000-0000-0000-0000-" + String(repeating: "0", count: 12 - tail.count) + tail) ?? UUID()
    }

    private static func at(days: Int = 0, _ hours: Double = 0) -> Date { start.addingTimeInterval(Double(days) * 86_400 + hours * 3600) }
    private static func day(_ days: Int) -> Day { monday.adding(days: days) }

    // MARK: Records

    private static func records() throws -> [BackupRecord] {
        var records = [
            try record(settings), try record(otherPhonesSettings), try record(ProfileRecord(profile)), try record(phases),
            try record(LifeModeRecord(trip), version: 1), try record(LifeModeRecord(cold)),
            try record(
                ScoreDayRecord(
                    day: day(2), scores: [.vitality: 71.5, .physique: 64, .discipline: 88.25], updatedAt: at(days: 2, 14))),
            // The week before had two dishes, from before one could be asked for.
            try record(lastWeek, version: 1) { json in
                guard var preferences = json["preferences"] as? [String: Any] else { return }
                preferences.removeValue(forKey: "oneDish")
                json["preferences"] = preferences
            },
            try record(thisWeek),
        ]
        records += try entries.map { try record($0) }
        records += try weighIns.map { try record($0) }
        records += try dayMarks.map { try record($0) }
        records += try checkIns.map { try record($0) }
        records += try [vitaminD, fishOil, powder].map { try record($0) }
        records += try doses.map { try record($0) }
        records += try [WaterLog(id: id(301), date: at(1), day: day(0), ml: 350, updatedAt: at(1)), glass].map { try record($0) }
        records += try [stoppedFast, runningFast].map { try record($0) }
        records += try [breakfast].map { try record($0) }
        records += try [labelled, sparklingWater].map { try record($0) }
        records += try [skyrID, bananaID].map { try record(FavoriteRecord(foodID: $0, updatedAt: at(days: -20))) }
        records += try [FoodCorrection(food: skyr, updatedAt: at(days: -19)), FoodCorrection(food: oats, updatedAt: at(days: -18))]
            .map { try record($0) }
        records += [
            BackupRecord(
                kind: FoodEntry.kind, uuid: id(190), updatedAt: at(days: 2, 13), schemaVersion: 99,
                payload: Data(
                    #"{"day":"2026-10-21","id":"00000000-0000-0000-0000-000000000190","plate":[{"glass":true,"ml":200}],"title":"Eplesaft"}"#.utf8),
                deleted: false),
            BackupRecord(
                kind: "step-goal", uuid: id(951), updatedAt: at(days: 2), schemaVersion: 1,
                payload: Data(#"{"id":"00000000-0000-0000-0000-000000000951","note":"på jobb 🚶","share":-0.5,"steps":9000}"#.utf8),
                deleted: false),
            BackupRecord(kind: FoodEntry.kind, uuid: id(125), updatedAt: at(days: 2, 6), schemaVersion: 1, payload: Data(), deleted: true),
            BackupRecord(kind: WaterLog.kind, uuid: id(303), updatedAt: at(days: 2, 7), schemaVersion: 1, payload: Data(), deleted: true),
        ]
        return records
    }

    /// The record as the app stores it; at an older `version`, once `older` has put it in that one's shape.
    private static func record<T: StoredRecord>(_ value: T, version: Int = T.schemaVersion, older: ((inout [String: Any]) -> Void)? = nil)
        throws -> BackupRecord
    {
        var payload = try SystemJSON.encoder().encode(value)
        if older != nil || value is MealPlan {
            guard var object = try JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
                throw SystemStoreError.payloadNotAnObject(kind: T.kind)
            }
            older?(&object)
            payload = try JSONSerialization.data(
                withJSONObject: inOneOrder(object, sets: ["checked", "slots", "avoid", "want"]), options: [.sortedKeys, .withoutEscapingSlashes])
        }
        return BackupRecord(
            kind: T.kind, uuid: value.id, updatedAt: value.updatedAt, schemaVersion: version, payload: payload, deleted: false)
    }

    /// A set is written in whatever order it's in that day, which is no order to compare by. A dish's meals are a list, and keep theirs.
    private static func inOneOrder(_ object: [String: Any], sets: Set<String>) -> [String: Any] {
        var object = object
        for (key, value) in object {
            if sets.contains(key), let set = value as? [String] { object[key] = set.sorted() }
            if key == "preferences", let inner = value as? [String: Any] { object[key] = inOneOrder(inner, sets: sets) }
        }
        return object
    }

    // MARK: The person

    private static let profile = SharedProfile(
        goals: [.leaner, .stronger],
        schedule: TrainingSchedule(daysPerWeek: 3, minutesPerSession: 60, preferredDays: [.monday, .wednesday, .friday]),
        equipment: .homeGym, experience: .intermediate,
        recurring: [RecurringActivity(id: id(901), activity: .bjj, weekdays: [.tuesday], minutes: 90, intensity: 7)],
        sex: .male, birthYear: 1988, heightCm: 182.5, units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack,
        createdAt: at(days: -100), updatedAt: at(days: -100))

    /// Under an id of their own, as settings were before every device shared one, and with nothing that came later.
    private static let settings = MacroSettings(
        id: id(1), onboardedAt: at(days: -100), assessmentStart: day(-100), dietHistory: .bulking, updatedAt: at(days: -100))

    /// Set up on a second phone before the first one's had come in. The first set up is in force, and this has every setting there is.
    private static let otherPhonesSettings: MacroSettings = {
        var settings = MacroSettings(
            id: MacroSettings.singletonID, onboardedAt: at(days: -30), assessmentStart: day(-30), dietHistory: .recentCut, phaseOverride: .cut,
            showAllMacros: false, allowCloudAI: false, saveToHealth: false, tracksSupplements: true, updatedAt: at(days: -2))
        settings.tracksDrinks = true
        settings.caffeineLimit = 300
        settings.caffeineCutBack = CaffeineCutBack(start: day(-7), from: 450, goal: 200)
        settings.waterTarget = 2_750
        settings.doseTimes = [.morning: 435, .bedtime: 1_335]
        settings.supplementReminders = true
        settings.tracksMealTiming = true
        settings.fastAlerts = false
        settings.fastingScreenSeen = at(days: -25)
        settings.checkInPutAway = day(-7)
        settings.logFirstHour = 5
        settings.logLastHour = 23
        settings.finishWaistCm = 88.5
        return settings
    }()

    private static let trip = LifeModePeriod(
        id: id(851), kind: .vacation, start: day(-42), end: day(-36), createdBy: .macroTrack, updatedAt: at(days: -50))
    /// Marked by mistake and deleted, which is kept so that every device hears of it.
    private static let cold = LifeModePeriod(
        id: id(852), kind: .illness(.aboveNeck), start: day(-6), createdBy: .macroTrack, updatedAt: at(days: -5), deletedAt: at(days: -5))

    /// A cut from 24 August for twelve weeks, begun when the weeks at maintenance were cut short, then four at maintenance.
    private static let cut = PlannedPhase(id: id(202), kind: .cut, ratePerWeek: -0.005, weeks: 12, start: day(-56))
    private static let phases = PhasePlan(
        id: id(201),
        phases: [
            PlannedPhase(id: id(203), kind: .maintenance, weeks: 6, start: day(-84), endedEarly: day(-57)), cut,
            PlannedPhase(id: id(204), kind: .maintenance, weeks: 4, start: day(28)),
        ],
        headline: "Twelve weeks down, then hold", reasons: ["Your waist has the most to give.", "The pace is one you can keep."],
        confidence: "Early days: the first weeks say how fast.", arc: "Lean by winter, then build slowly.", created: at(days: -84),
        updatedAt: at(days: -56), managed: true, goals: [.leaner, .stronger],
        decision: PlanDecision(
            deload: DayRange(day(-21), day(-15)), outcome: .carryOn, cause: .none, reason: "You're on pace and said you can keep going.",
            keptCutting: true, offerDeclined: false),
        breakWeek: DayRange(day(-21), day(-15)))

    // MARK: Food

    private static let bananaID = "usda:173944"
    private static let skyrID = "off:02900004711033"

    /// A packaged food whose label says otherwise than the catalog, so the numbers are this person's.
    private static let skyr = Food(
        id: skyrID, name: "Skyr naturell", brand: "Eksempelmeieriet", barcode: "02900004711033", basis: .g,
        nutrients: Nutrients(kcal: 62, protein: 11, carbs: 3.75, fat: 0.25, fiber: 0, sugar: 3.75, saturatedFat: 0.125, sodium: 45),
        extras: ["calcium": 125, "vitaminB12": 0.75], portions: [Portion(label: "1 beger", amount: 160)], source: .off, sourceVersion: 3,
        popularity: 2.5, processing: .whole, fermented: true)

    private static let oats = Food(
        id: "usda:173904", name: "Cereals, oats, regular and quick, not fortified, dry", basis: .g,
        nutrients: Nutrients(kcal: 375, protein: 13.5, carbs: 60, fat: 7, fiber: 10.5), extras: ["iron": 4.25],
        portions: [Portion(label: "1 cup", amount: 81)], source: .usda, processing: .whole)

    /// Read off its package.
    private static let labelled = CustomFoodRecord(
        id: id(601),
        food: Food(
            id: "", name: #"Knekkebrød "med alt" fra Ålesund"#, brand: "Eksempelmeieriet", barcode: "02900004711040", basis: .g,
            nutrients: Nutrients(kcal: 418, protein: 12.5, carbs: 46, fat: 18, fiber: 16.5, sugar: 1.5, saturatedFat: 2.25, sodium: 520),
            extras: ["iron": 5.5], portions: [Portion(label: "1 skive", amount: 13.5)], source: .label, processing: .processed),
        updatedAt: at(days: -12))

    /// Typed in, with no calories and only a serving to go by.
    private static let sparklingWater = CustomFoodRecord(
        id: id(602),
        food: Food(id: "", name: "Kullsyrevann med lime 🫧", basis: .serving, nutrients: .zero, source: .custom, sourceVersion: 2),
        updatedAt: at(days: -11))

    private static let entries: [FoodEntry] = {
        // Its lunch was the plan's, and so was Wednesday's until it was deleted.
        let planned = thisWeek.recipes[1].items.enumerated().map { n, item in
            FoodEntry(
                id: id(121 + n), date: at(6).addingTimeInterval(Double(n)), day: day(0), name: item.name, foodID: item.foodID,
                amountLabel: "\(Int(item.grams)) g", grams: item.grams, unitID: "g", count: item.grams, nutrients: item.nutrients,
                micros: item.micros, processing: item.processing, fermented: item.fermented, source: .plan, updatedAt: at(6))
        }
        return planned
            + breakfast.foods.enumerated().map { n, food in
                var eaten = food
                eaten.id = id(111 + n)
                eaten.source = .recipe
                return eaten
            } + [
                FoodEntry(
                    id: id(101), date: at(1), day: day(0), name: "Coffee, brewed", foodID: "usda:171890", amountLabel: "1 cup", grams: 237,
                    unitID: "portion:0", count: 1, nutrients: Nutrients(kcal: 2.5, protein: 0.25, carbs: 0, fat: 0), micros: ["caffeine": 95],
                    processing: .whole, fluid: 237, source: .drink, updatedAt: at(1)),
                // Eaten late on Tuesday, on Tuesday's page, and put right on Wednesday.
                FoodEntry(
                    id: id(102), date: at(days: 1, 15.5), day: day(1), name: #"Fiskegrateng "fra mor""#, amountLabel: "1 porsjon",
                    nutrients: Nutrients(kcal: 540, protein: 31, carbs: 48, fat: 24.5), source: .photo, confidence: 0.625,
                    updatedAt: at(days: 2, 1), loggedAt: at(days: 1, 15.75)),
                FoodEntry(
                    id: id(103), date: at(days: 2, 5), day: day(2), name: "Blåbær 🫐 og fløte", amountLabel: "Quick add",
                    nutrients: Nutrients(kcal: 310, protein: 2, carbs: 21, fat: 24), source: .quickAdd, updatedAt: at(days: 2, 5)),
                FoodEntry(
                    id: id(104), date: at(days: 2, 10), day: day(2), name: labelled.food.name, brand: labelled.food.brand, foodID: labelled.food.id,
                    amountLabel: "2 skive", grams: 27, unitID: "portion:0", count: 2, nutrients: labelled.food.nutrients(for: 27),
                    micros: labelled.food.extras(for: 27), processing: .processed, source: .label, updatedAt: at(days: 2, 10)),
                // Logged for later: Thursday's lunch, on Wednesday evening.
                FoodEntry(
                    id: id(105), date: at(days: 3, 6), day: day(3), name: skyr.name, brand: skyr.brand, foodID: skyr.id, amountLabel: "1 beger",
                    grams: 160, unitID: "portion:0", count: 1, nutrients: skyr.nutrients(for: 160), micros: skyr.extras(for: 160),
                    processing: .whole, fermented: true, source: .barcode, updatedAt: at(days: 2, 14)),
            ]
    }()

    /// A meal with a corrected food in it.
    private static let breakfast = SavedMeal(
        id: id(501), name: "Frokost på hytta ⛺️",
        foods: [
            FoodEntry(
                id: id(511), date: at(days: 1, 1), day: day(1), name: skyr.name, brand: skyr.brand, foodID: skyr.id, amountLabel: "200 g",
                grams: 200, unitID: "g", count: 200, nutrients: skyr.nutrients(for: 200), micros: skyr.extras(for: 200), processing: .whole,
                fermented: true, source: .favorite, updatedAt: at(days: 1, 1)),
            FoodEntry(
                id: id(512), date: at(days: 1, 1).addingTimeInterval(1), day: day(1), name: "Bananas, raw", foodID: bananaID,
                amountLabel: "1 medium", grams: 118, unitID: "portion:2", count: 1,
                nutrients: Nutrients(kcal: 105, protein: 1.25, carbs: 27, fat: 0.5, fiber: 3), micros: ["potassium": 422.5], processing: .whole,
                source: .search, updatedAt: at(days: 1, 1)),
        ],
        updatedAt: at(days: 1, 2))

    // MARK: Days

    private static let weighIns = [
        WeighIn(id: id(401), date: at(-0.25), kg: 86.4, source: .health(id(411)), updatedAt: at(0)),
        WeighIn(id: id(402), date: at(days: 1), kg: 86.15, updatedAt: at(days: 1)),
        // After a big dinner, and ignored.
        WeighIn(id: id(403), date: at(days: 1, 15), kg: 88.9, excluded: true, updatedAt: at(days: 1, 16)),
    ]

    private static let dayMarks = [
        DayStatus(id: id(451), day: day(0), state: .complete, updatedAt: at(16)),
        DayStatus(id: id(452), day: day(1), state: .partial, updatedAt: at(days: 1, 16)),
        DayStatus(id: id(453), day: day(-8), state: .fasting, updatedAt: at(days: -7)),
    ]

    private static let checkIns = [
        // From before the cut, in a lean bulk whose scale stood still.
        CheckIn(
            id: CheckIn.id(for: day(-98)), day: day(-98), expenditure: 2_750, kcal: 2_950, protein: 170, carbs: 360, fat: 92, status: .holding,
            reason: "Your lifts are climbing, so another week as you are.", graceWeeks: 1,
            madeFor: PhaseStamp(PlannedPhase(id: id(205), kind: .leanBulk, weeks: 12, start: day(-140))), updatedAt: at(days: -98)),
        CheckIn(
            id: CheckIn.id(for: day(-7)), day: day(-7), expenditure: 2_700, kcal: 2_250, protein: 180, carbs: 215, fat: 74, status: .updated,
            reason: "You're losing at the pace you chose.", planCheck: "Hold at maintenance for two weeks?",
            answers: WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes), waist: TapeReading(cm: 93.5, day: day(-8)),
            madeFor: PhaseStamp(cut), updatedAt: at(days: -8, 13)),
        // This person's own numbers, over the plan's.
        CheckIn(
            id: CheckIn.id(for: day(0)), day: day(0), expenditure: 2_650, kcal: 2_100, protein: 185, carbs: 175, fat: 73, status: .manual,
            reason: "Your own targets.", plan: MacroTargets(kcal: 2_200, protein: 180, carbs: 205, fat: 73),
            answers: WeekAnswers(hunger: .aLot, keepGoing: .notSure), madeFor: PhaseStamp(cut), updatedAt: at(1)),
    ]

    private static let vitaminD = Supplement(
        id: id(701),
        facts: SupplementFacts(
            id: "custom:\(id(711).uuidString)", name: "Vitamin D3", brand: "Eksempelmeieriet", barcode: "02900004711057", servingCount: 1,
            unit: "tablet",
            ingredients: [SupplementIngredient(name: "Vitamin D3", amount: 20, unit: "mcg")], source: .label),
        doses: [Dose(id: id(721), time: .morning, count: 1)], updatedAt: at(days: -60))

    private static let fishOil = Supplement(
        id: id(702),
        facts: SupplementFacts(
            id: "custom:\(id(712).uuidString)", name: #"Tran "som i gamle dager""#, servingCount: 5, unit: "ml",
            ingredients: [
                SupplementIngredient(name: "EPA", amount: 400, unit: "mg"), SupplementIngredient(name: "DHA", amount: 600, unit: "mg"),
                SupplementIngredient(name: "Lactobacillus", amount: 5_000_000_000, unit: "CFU"),
                SupplementIngredient(name: "Rosemary extract", amount: nil, unit: ""),
            ], source: .custom),
        doses: [
            Dose(id: id(722), time: .midday, count: 5, days: .weekdays([.monday, .thursday])),
            Dose(id: id(723), time: .evening, count: 2.5, days: .everyOtherDay(from: day(-60))),
        ], paused: true, updatedAt: at(days: -10))

    private static let powder = Supplement(
        id: id(703),
        facts: SupplementFacts(
            id: "custom:\(id(713).uuidString)", name: "Proteinpulver", servingCount: 1, unit: "scoop",
            ingredients: [
                SupplementIngredient(name: "Calories", amount: 120, unit: "kcal"), SupplementIngredient(name: "Protein", amount: 24, unit: "g"),
                SupplementIngredient(name: "Total Carbohydrate", amount: 3, unit: "g"),
                SupplementIngredient(name: "Total Fat", amount: 1.5, unit: "g"),
            ], source: .custom),
        doses: [
            Dose(id: id(724), time: .afternoon, count: 1, days: .trainingDays), Dose(id: id(725), time: .bedtime, count: 1, days: .restDays),
        ], updatedAt: at(days: -59))

    private static let doses = [
        SupplementLog(id: id(751), supplement: vitaminD, doseID: id(721), date: at(1), day: day(0), count: 1, updatedAt: at(1)),
        SupplementLog(
            id: id(752), supplement: vitaminD, doseID: id(721), date: at(days: 1, 1), day: day(1), count: 1, taken: false, updatedAt: at(days: 1, 2)),
        // One more than was planned.
        SupplementLog(id: id(753), supplement: powder, doseID: nil, date: at(10), day: day(0), count: 1.5, updatedAt: at(10)),
    ]

    private static let glass = WaterLog(id: id(302), date: at(days: 2, 3), day: day(2), ml: 473.176, updatedAt: at(days: 2, 3))

    private static let stoppedFast = Fast(id: id(801), start: at(days: -9, 14), goalHours: 24, end: at(days: -8, 13.5), updatedAt: at(days: -8, 13.5))
    private static let runningFast = Fast(id: id(802), start: at(days: 2, 13.5), goalHours: 16, updatedAt: at(days: 2, 13.5))

    // MARK: Meal plans

    private static func item(
        _ ingredient: String, _ food: Int, _ name: String, _ grams: Double, _ nutrients: Nutrients, _ micros: [String: Double] = [:],
        _ processing: Processing? = .whole, fermented: Bool? = nil, onTheDay: Bool = false
    ) -> PlannedItem {
        PlannedItem(
            ingredientID: ingredient, foodID: "usda:\(food)", name: name, grams: grams, nutrients: nutrients, micros: micros,
            processing: processing, fermented: fermented, onTheDay: onTheDay)
    }

    private static func bowl(_ profile: String, _ parts: String, _ title: String, servings: Int, _ items: [PlannedItem]) -> PlannedRecipe {
        PlannedRecipe(
            id: "bowl:\(profile):\(parts)", kind: .bowl, title: title, slots: [.lunch, .dinner], items: items, servings: servings, keeps: 3,
            freezes: true, profileID: profile, templateID: nil)
    }

    /// Two bowls that alternate, and a snack made on the day.
    private static let lastWeek: MealPlan = {
        let chicken = bowl(
            "tex-mex", "chicken-breast:rice-white:peppers", "Tex-Mex chicken, rice and peppers", servings: 7,
            [
                item(
                    "chicken-breast", 171_477, "Chicken breast", 170, Nutrients(kcal: 280.5, protein: 52.5, carbs: 0, fat: 6, sodium: 126),
                    ["potassium": 435]),
                item("rice-white", 168_878, "White rice", 180, Nutrients(kcal: 234, protein: 4.75, carbs: 50.75, fat: 0.5, fiber: 0.75)),
            ])
        let beef = bowl(
            "italian", "beef:pasta:zucchini", "Italian beef, pasta and zucchini", servings: 7,
            [
                item("beef", 174_755, "Lean ground beef", 150, Nutrients(kcal: 292.5, protein: 39, carbs: 0, fat: 14.25, saturatedFat: 5.5)),
                item("pasta", 168_910, "Whole-wheat pasta", 160, Nutrients(kcal: 238.5, protein: 9.5, carbs: 48, fat: 2.75, fiber: 6.25)),
            ])
        let snack = PlannedRecipe(
            id: "template:kefir-banana", kind: .template, title: "Kefir and a banana", slots: [.snack],
            items: [
                item(
                    "kefir", 170_904, "Plain kefir", 250, Nutrients(kcal: 102.5, protein: 9.5, carbs: 12, fat: 2.5), ["calcium": 325],
                    fermented: true, onTheDay: true)
            ], servings: 7, keeps: 0, freezes: false, profileID: nil, templateID: "kefir-banana")
        return MealPlan(
            id: id(551), start: day(-7),
            preferences: PlanPreferences(
                slots: [.lunch, .dinner, .snack], diet: .everything, avoid: ["fish", "tofu"], want: ["tex-mex"], cheaper: true),
            targets: PlanTargets(kcal: 2_250, protein: 180, carbs: 215, fat: 74), recipes: [chicken, beef, snack],
            meals: (0..<7).flatMap { n in
                let cooked = n < 3 ? PlannedMeal.Storage.fridge : .freezer
                return [
                    PlannedMeal(day: day(n - 7), slot: .lunch, recipeID: chicken.id, storage: cooked),
                    PlannedMeal(day: day(n - 7), slot: .dinner, recipeID: beef.id, storage: cooked),
                    PlannedMeal(day: day(n - 7), slot: .snack, recipeID: snack.id, storage: .onTheDay),
                ]
            },
            checked: [], logged: [:], createdAt: at(days: -8), updatedAt: at(days: -8))
    }()

    /// One dish for every lunch and dinner, swapped on Wednesday after lunch: the salmon stays where it was eaten. Monday's lunch was
    /// logged, and Wednesday's too, but what it logged was deleted.
    private static let thisWeek: MealPlan = {
        let salmon = bowl(
            "teriyaki", "salmon:rice-white:broccoli", "Teriyaki salmon, rice and broccoli", servings: 5,
            [
                item(
                    "salmon", 175_168, "Salmon fillets", 140,
                    Nutrients(kcal: 288.5, protein: 31, carbs: 0, fat: 17.25, saturatedFat: 3.5, sodium: 85.5),
                    ["potassium": 537.5, "vitaminD": 18.25]),
                item("rice-white", 168_878, "White rice", 180, Nutrients(kcal: 234, protein: 4.75, carbs: 50.75, fat: 0.5, fiber: 0.75)),
                item(
                    "kimchi", 170_392, "Kimchi", 50, Nutrients(kcal: 7.5, protein: 0.5, carbs: 1.25, fat: 0.25), [:], .processed, fermented: true,
                    onTheDay: true),
            ])
        let tofu = bowl(
            "japanese-curry", "tofu:rice-white:carrots", "Japanese curry tofu, rice and carrots", servings: 9,
            [
                item("tofu", 172_448, "Firm tofu", 220, Nutrients(kcal: 316.5, protein: 38, carbs: 6, fat: 19, fiber: 5), ["calcium": 1_502.5], nil),
                item("rice-white", 168_878, "White rice", 200, Nutrients(kcal: 260, protein: 5.25, carbs: 56.5, fat: 0.5, fiber: 0.75)),
            ])
        return MealPlan(
            id: id(552), start: day(0),
            preferences: PlanPreferences(
                slots: [.lunch, .dinner], diet: .pescatarian, avoid: ["shellfish"], want: ["japanese-curry", "tofu"], quicker: true, oneDish: true),
            targets: PlanTargets(kcal: 2_100, protein: 185, carbs: 175, fat: 73), recipes: [tofu, salmon],
            meals: (0..<7).flatMap { n in
                [MealSlot.lunch, .dinner].map { slot in
                    let isSalmon = n < 2 || (n == 2 && slot == .lunch)
                    return PlannedMeal(day: day(n), slot: slot, recipeID: isSalmon ? salmon.id : tofu.id, storage: n < 3 ? .fridge : .freezer)
                }
            },
            checked: ["broccoli", "rice-white", "salmon"],
            logged: ["\(day(0).iso).lunch": [id(121), id(122), id(123)], "\(day(2).iso).lunch": [id(125)]], createdAt: at(days: -1),
            updatedAt: at(days: 2, 7))
    }()

    // MARK: Shared files

    private static func shared() throws -> [String: Data] {
        [
            SharedKey.profile.path: try envelope(profile, schema: SharedProfile.schemaVersion),
            SharedKey.lifeModes.path: try envelope([trip, cold], schema: LifeModePeriod.schemaVersion),
        ]
    }

    private static func envelope<T: Codable & Sendable>(_ value: T, schema: Int) throws -> Data {
        try SystemJSON.encoder().encode(SharedEnvelope(schemaVersion: schema, writtenBy: .macroTrack, writtenAt: at(days: -5), payload: value))
    }
}
