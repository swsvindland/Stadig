import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// The debug entry Android's `-seedSampleData` launch argument uses, with those that go with it: the same person iOS's debug launch
// fills an empty store with (NutritionEngine's `SampleEater`), so a screen can be looked at without weeks of logging. Kotlin calls
// it in debug builds only; a release build never does.

extension MacroApp {
    /// Fills an empty store as a debug launch asks (a `MacroDebugSeed`), in iOS's order, and returns the status as `BridgeJSON` of a
    /// `MacroAppStatus`:
    /// - `sample`: three and a half weeks of the sample person, up to yesterday. Without it the rest have nobody to be for, and
    ///   nothing is saved;
    /// - `plan`, `ownTargets`, and the others that put them on a plan (`seedPlans`);
    /// - `ownFoods`: with `sample`, foods of their own, stars and a correction (`seedOwnFoods`);
    /// - `supplements` and `overLimit`, with `sample`: a stack, two weeks of it taken, and drinks; and one that's too much (`seedStack`);
    /// - `longHistoryYears`: without `sample`, the person with years of log the timings are measured with (`LongHistory`), and with
    ///   `ownFoods` two foods they've corrected on each day of it (`seedDailyFoods`);
    /// - `upcoming`: dinner later today, while that's still to come, then lunch and dinner on the next two days, for either person;
    /// - `today`: yesterday's food from before 17:00, today, as far as the day has got;
    /// - `mealTiming` and `fast`, with `sample`: a night's fast that's over, and one that runs (`seedMealTiming`);
    /// - `reminders` and `remindersAt`: the doses' reminders on, for either person, and the next of them soon (`seedReminders`).
    ///
    /// A store with a profile or any food in it is somebody's, and is left as it is. A phase or a time that isn't one is refused before anything
    /// is saved, or the launch after, with the slip put right, would find somebody's store.
    public func debugSeed(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let arguments: MacroDebugSeed = try Self.decode(argumentsJSON)
        _ = try arguments.phaseKind()
        if let ahead = arguments.remindersAt, !(1..<1_440).contains(ahead) { throw .invalidRequest("No reminder is \(ahead) minutes ahead") }
        if arguments.sample || arguments.longHistoryYears != nil, try all(ProfileRecord.self).isEmpty, try all(FoodEntry.self).isEmpty {
            if arguments.sample {
                try saveSample(arguments, moment)
                try seedPlans(arguments, moment)
                if arguments.ownFoods { try seedOwnFoods(moment) }
                try seedStack(arguments, moment)
            } else if let years = arguments.longHistoryYears {
                try saveLongHistory(years, moment)
                if arguments.ownFoods { try seedDailyFoods(years, moment) }
            }
            if arguments.upcoming { try logAhead(moment) }
            if arguments.sample, arguments.today { try eatToday(moment) }
            if arguments.sample, arguments.mealTiming || arguments.fast { try seedMealTiming(running: arguments.fast, moment) }
            if arguments.reminders || arguments.remindersAt != nil { try seedReminders(minutesAhead: arguments.remindersAt, moment) }
        }
        try analysed(at: moment, settling: true)
        return BridgeJSON.string(status(moment))
    }

    /// Debug builds' "Erase everything", as `BridgeJSON` of the `MacroAppStatus` after it: nobody is set up. Once it's all gone it's no
    /// failure any more, also when what's left can't be read.
    public func debugErase(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        do {
            try database.eraseAll()
        } catch {
            throw MacroCoreError(error)
        }
        revision += 1
        for held in Held.allCases { letGo(of: held, after: .erase) }
        do throws(MacroCoreError) {
            try analysed(at: moment)
        } catch {
            Self.dataLog.error("Couldn't read again after an erase: \(String(describing: error), privacy: .public)")
        }
        return BridgeJSON.string(status(moment))
    }

    /// Whether this Swift was compiled as a release's is, which the timings say beside their numbers: they mean nothing otherwise, and
    /// DEBUG doesn't tell, since a build to measure with has it too. An assertion's condition is only worked out in one that isn't.
    public func debugIsOptimized() -> Bool {
        var optimized = true
        assert(
            {
                optimized = false
                return true
            }())
        return optimized
    }

    /// For the timings (`LogTimingTest`), until these have calls of their own: saves a weigh-in at the moment ("weighIn"), or marks yesterday
    /// finished and then partly logged by turns ("mark"), as those calls will. Returns the status, as a write does.
    public func debugSave(_ kind: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        #if DEBUG
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let held = try records(at: moment)
        switch kind {
        case "weighIn": _ = try save([WeighIn(date: moment.now, kg: 82, updatedAt: moment.now)], moment)
        case "mark":
            let day = moment.today.adding(days: -1)
            let state: DayState = held.dayStatus.first { $0.day == day }?.state == .complete ? .partial : .complete
            if let mark = DayStateEdit.change(to: state, on: day, today: moment.today, now: moment.now, stored: held.dayStatus)?.save {
                _ = try save([mark], moment)
            }
        default: throw .invalidRequest("There's no saving a '\(kind)'")
        }
        return BridgeJSON.string(status(moment))
        #else
        throw .invalidRequest("Only a build with DEBUG saves for the timings")
        #endif
    }

    /// Saves what a debug launch fills an empty store with: there's nothing in it for a record to be passed over for.
    func fill<Record: StoredRecord>(_ records: [Record], _ moment: Moment) throws(MacroCoreError) { _ = try save(records, moment) }

    private func saveSample(_ arguments: MacroDebugSeed, _ moment: Moment) throws(MacroCoreError) {
        let options = SampleEater.Options(
            units: arguments.imperial ? UnitPreference(weight: .lb, length: .inch) : UnitPreference(weight: .kg, length: .cm),
            processed: arguments.processed, skipsYesterday: arguments.emptyYesterday, savesMeals: !arguments.noMeals)
        var foods = SampleFoods(catalog: catalog, zone: moment.zone)
        let sample = SampleEater.sample(profile: nil, today: moment.today, now: moment.now, calendar: moment.calendar, options: options) {
            foods.entry($0, grams: $1, at: $2)
        }
        try fill([ProfileRecord(sample.profile)], moment)
        try fill([sample.settings], moment)
        try fill(sample.entries, moment)
        try fill(sample.weighIns, moment)
        try fill(sample.statuses, moment)
        try fill(sample.savedMeals, moment)
        // The scores day by day since they began, arriving at today's.
        let (records, analysed) = try analysed(at: moment)
        let lines = board(records, analysed.analysis, moment)
        let start = sample.settings.assessmentStart ?? moment.today
        // To the database itself, as the day's own are (`saveScores`): it's no write that a screen hears of, and the analysis stands.
        do {
            _ = try database.save(SampleEater.scores(arrivingAt: lines, since: start, today: moment.today, timeZone: moment.zone))
        } catch {
            throw MacroCoreError(error)
        }
        scores.days = nil
    }

    /// `-seedOwnTargets`: a coach's 180 g protein, 210 g carbs and 60 g fat, which is 2,100 kcal, as the person's own: from today over
    /// a plan, else from the start of the assessment.
    func setCoachsTargets(_ moment: Moment) throws(MacroCoreError) {
        let (read, analysed) = try analysed(at: moment)
        guard let analysis = analysed.analysis else { return }
        let coach = MacroTargets.grams(protein: 180, carbs: 210, fat: 60)
        if read.plan != nil {
            let save = BridgeJSON.string(MacroTargetsSave(action: UUID().uuidString, numbers: MacroTargetNumbers(coach)))
            _ = try saveTargetsJSON(requestJSON: save, nowMillis: moment.now.wholeMilliseconds, zoneID: moment.zone.identifier)
        } else if let start = read.settings.assessmentStart {
            // As if set at onboarding, so the assessment ran under them.
            var own = OwnTargets.record(coach, on: start, expenditure: analysis.maintenance.formula, plan: nil)
            own.updatedAt = moment.now
            try fill([own], moment)
        }
    }

    /// `-seedLongHistory`: years of the same log, through the real store, to see the app with a long history and measure it.
    /// `LongHistory` is compiled where DEBUG is, as a release of the app has no use for it.
    private func saveLongHistory(_ years: Int, _ moment: Moment) throws(MacroCoreError) {
        #if DEBUG
        let history = LongHistory(years: years, now: moment.now, calendar: moment.calendar)
        var settings = history.settings
        settings.id = MacroSettings.singletonID
        try fill([ProfileRecord(history.profile)], moment)
        try fill([settings], moment)
        try fill([history.plan], moment)
        try fill(history.entries, moment)
        try fill(history.weighIns, moment)
        try fill(history.statuses, moment)
        try fill(history.checkIns, moment)
        try fill(history.supplements, moment)
        try fill(history.supplementLogs, moment)
        try fill(history.water, moment)
        try fill(history.fasts, moment)
        try fill(history.savedMeals, moment)
        #else
        throw .invalidRequest("This build has no long history: it needs DEBUG")
        #endif
    }

    /// `-seedOwnFoods` with `-seedLongHistory`: a banana and a coffee on each day of those years, by the ten grams, both at a package's numbers
    /// since. What offers food again reads all of it at those.
    private func seedDailyFoods(_ years: Int, _ moment: Moment) throws(MacroCoreError) {
        for (minute, id) in ["usda:173944", "usda:171890"].enumerated() {
            guard let food = search.food(id, own: OwnFoods()), let unit = FoodUnits.units(for: food).first(where: { $0.id == food.basis.rawValue }),
                let corrected = food.correcting(kcal: 120, protein: 2, carbs: 25, fat: 0.5, count: 100, unit: unit)
            else { continue }
            let eaten = (1...years * 365).map { ago in
                let day = moment.today.adding(days: -ago)
                let date = day.at(hour: 10, minute: minute, calendar: moment.calendar)
                var entry = FoodEntries.entry(for: food, count: Double(100 + ago % 8 * 10), unit: unit, source: .search, date: date)
                (entry.day, entry.updatedAt) = (day, date)
                return entry
            }
            try fill(eaten, moment)
            try fill([FoodCorrection(food: corrected, updatedAt: moment.now)], moment)
        }
    }

    /// `-seedUpcoming`: food logged for later.
    private func logAhead(_ moment: Moment) throws(MacroCoreError) {
        func food(_ name: String, kcal: Double, on day: Day, at hour: Int, _ minute: Int) -> FoodEntry {
            FoodEntry(
                date: day.at(hour: hour, minute: minute, calendar: moment.calendar), day: day, name: name, amountLabel: "1 serving",
                nutrients: Nutrients(kcal: kcal, protein: kcal / 15, carbs: kcal / 9, fat: kcal / 30), source: .search,
                updatedAt: moment.now)
        }
        var foods = [food("Salmon and rice", kcal: 650, on: moment.today, at: 19, 0)].filter { $0.date > moment.now }
        for ahead in 1...2 {
            let day = moment.today.adding(days: ahead)
            foods.append(food("Chicken salad", kcal: 480, on: day, at: 12, 30))
            foods.append(food("Pasta bake", kcal: 720, on: day, at: 19, 0))
        }
        try fill(foods, moment)
    }

    /// `-seedOwnFoods`: granola from its label and a stew by the serving, which nobody can make on Android yet, with a star on the stew and on a
    /// banana, and the banana at what its package says for 100 g.
    private func seedOwnFoods(_ moment: Moment) throws(MacroCoreError) {
        let granola = Food(
            id: "", name: "Granola", barcode: "00012345678905", basis: .g, nutrients: Nutrients(kcal: 450, protein: 10, carbs: 60, fat: 18),
            source: .label)
        let stew = CustomFoodRecord(
            food: Food(
                id: "", name: "Beef stew", basis: .serving, nutrients: Nutrients(kcal: 300, protein: 25, carbs: 20, fat: 13), source: .custom),
            // The one made last is listed first.
            updatedAt: moment.now.addingTimeInterval(-60))
        try fill([CustomFoodRecord(food: granola, updatedAt: moment.now), stew], moment)
        try fill([FavoriteRecord(foodID: stew.food.id, updatedAt: moment.now)], moment)
        // There's none to correct without the catalog.
        guard let banana = search.food("usda:173944", own: OwnFoods()), let grams = FoodUnits.units(for: banana).first(where: { $0.id == "g" }),
            let corrected = banana.correcting(kcal: 120, protein: 2, carbs: 25, fat: 0.5, count: 100, unit: grams)
        else { return }
        try fill([FavoriteRecord(foodID: banana.id, updatedAt: moment.now)], moment)
        try fill([FoodCorrection(food: corrected, updatedAt: moment.now)], moment)
    }

    /// `-seedToday`: breakfast, lunch and the afternoon's snacks as yesterday's were, so an evening has dinner left to fit.
    private func eatToday(_ moment: Moment) throws(MacroCoreError) {
        let yesterday = moment.today.adding(days: -1)
        let eaten = MacroReading.entries(try all(FoodEntry.self)).filter { $0.day == yesterday }
        try fill(SampleEater.today(like: eaten, today: moment.today, now: moment.now, calendar: moment.calendar), moment)
    }
}
