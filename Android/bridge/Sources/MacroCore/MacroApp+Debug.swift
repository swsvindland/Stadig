import BridgeSupport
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
    /// - `plan`: the plan recommended is started;
    /// - `ownTargets`: a coach's numbers are the person's own, from today over a plan, else from the start of the assessment;
    /// - `longHistoryYears`: without `sample`, the person with years of log the timings are measured with (`LongHistory`);
    /// - `upcoming`: dinner later today, while that's still to come, then lunch and dinner on the next two days, for either person;
    /// - `today`: yesterday's food from before 17:00, today, as far as the day has got.
    ///
    /// A store with a profile or any food in it is somebody's, and is left as it is. The days of scores iOS's launch adds aren't
    /// saved: they come with the screen that shows them.
    public func debugSeed(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let arguments: MacroDebugSeed = try Self.decode(argumentsJSON)
        if arguments.sample || arguments.longHistoryYears != nil, try all(ProfileRecord.self).isEmpty, try all(FoodEntry.self).isEmpty {
            if arguments.sample {
                try saveSample(arguments, moment)
                if arguments.plan { try startRecommendedPlan(moment) }
                if arguments.ownTargets { try setCoachsTargets(moment) }
            } else if let years = arguments.longHistoryYears {
                try saveLongHistory(years, moment)
            }
            if arguments.upcoming { try logAhead(moment) }
            if arguments.sample, arguments.today { try eatToday(moment) }
        }
        try analysed(at: moment, settling: true)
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

    /// For the timings (`LogTimingTest`), until these have calls of their own: saves a weigh-in at the moment ("weighIn"), or marks
    /// yesterday finished and then partly logged by turns ("mark"), as those calls will. Returns the status, as a write does.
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
    private func fill<Record: StoredRecord>(_ records: [Record], _ moment: Moment) throws(MacroCoreError) { _ = try save(records, moment) }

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
    }

    /// `-seedPlan`: starts the plan recommended, as choosing it on Plan does on iOS.
    private func startRecommendedPlan(_ moment: Moment) throws(MacroCoreError) {
        let (read, analysed) = try analysed(at: moment)
        guard let analysis = analysed.analysis else { return }
        var plan = analysis.recommendedPlan()
        // Stamped from the clock as it's made, and the analysis reads the day from it.
        plan.created = moment.now
        let start = PlanStart.make(
            plan, fromPlanCheck: false, analysis: analysis, latestWeighIn: read.weighIns.last { !$0.excluded },
            storedPlans: try all(PhasePlan.self), current: read.plan, checkIns: try all(CheckIn.self), settings: read.settings,
            today: moment.today, now: moment.now)
        try delete(PhasePlan.self, ids: start.replacedPlans, moment)
        try fill([start.plan], moment)
        _ = try save(start.checkIns, moment)
        try putAwayTheWeeksCheckIn(start.settings, moment)
    }

    /// `-seedOwnTargets`: 180 g protein, 210 g carbs and 60 g fat, which is 2,100 kcal.
    private func setCoachsTargets(_ moment: Moment) throws(MacroCoreError) {
        let (read, analysed) = try analysed(at: moment)
        guard let analysis = analysed.analysis else { return }
        let coach = MacroTargets.grams(protein: 180, carbs: 210, fat: 60)
        if read.plan != nil {
            var own = OwnTargets.record(coach, analysis, today: moment.today)
            own.updatedAt = moment.now
            _ = try save(CheckInSaves.own(own, stored: try all(CheckIn.self)), moment)
            try putAwayTheWeeksCheckIn(read.settings, moment)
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

    /// `-seedToday`: breakfast, lunch and the afternoon's snacks as yesterday's were, so an evening has dinner left to fit.
    private func eatToday(_ moment: Moment) throws(MacroCoreError) {
        let yesterday = moment.today.adding(days: -1)
        let eaten = MacroReading.entries(try all(FoodEntry.self)).filter { $0.day == yesterday }
        try fill(SampleEater.today(like: eaten, today: moment.today, now: moment.now, calendar: moment.calendar), moment)
    }

    /// Saves `settings` with the week's check-in put away: the one the store holds now, after whatever was just saved.
    private func putAwayTheWeeksCheckIn(_ settings: MacroSettings, _ moment: Moment) throws(MacroCoreError) {
        var settings = settings
        settings.checkInPutAway = CheckInSaves.weekCheckInDay(try all(CheckIn.self), today: moment.today)
        settings.updatedAt = moment.now
        try fill([settings], moment)
    }
}
