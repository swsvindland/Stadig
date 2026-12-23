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
    /// - `today`: yesterday's food from before 17:00, today, as far as the day has got.
    ///
    /// A store with a profile or any food in it is somebody's, and is left as it is. The days of scores iOS's launch adds aren't
    /// saved: they come with the screen that shows them.
    public func debugSeed(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let arguments: MacroDebugSeed = try Self.decode(argumentsJSON)
        if arguments.sample, try all(ProfileRecord.self).isEmpty, try all(FoodEntry.self).isEmpty {
            try saveSample(arguments, moment)
            if arguments.plan { try startRecommendedPlan(moment) }
            if arguments.ownTargets { try setCoachsTargets(moment) }
            if arguments.today { try eatToday(moment) }
        }
        try refresh(moment)
        return BridgeJSON.string(status(moment))
    }

    private func saveSample(_ arguments: MacroDebugSeed, _ moment: Moment) throws(MacroCoreError) {
        let options = SampleEater.Options(
            units: arguments.imperial ? UnitPreference(weight: .lb, length: .inch) : UnitPreference(weight: .kg, length: .cm),
            processed: arguments.processed, skipsYesterday: arguments.emptyYesterday, savesMeals: !arguments.noMeals)
        var foods = SampleFoods(catalog: catalog, zone: moment.zone)
        let sample = SampleEater.sample(profile: nil, today: moment.today, now: moment.now, calendar: moment.calendar, options: options) {
            foods.entry($0, grams: $1, at: $2)
        }
        try save([ProfileRecord(sample.profile)])
        try save([sample.settings])
        try save(sample.entries)
        try save(sample.weighIns)
        try save(sample.statuses)
        try save(sample.savedMeals)
    }

    /// `-seedPlan`: starts the plan recommended, as choosing it on Plan does on iOS.
    private func startRecommendedPlan(_ moment: Moment) throws(MacroCoreError) {
        try refresh(moment)
        guard let read, let analysis = read.analysis else { return }
        var plan = analysis.recommendedPlan()
        // Stamped from the clock as it's made, and the analysis reads the day from it.
        plan.created = moment.now
        let start = PlanStart.make(
            plan, fromPlanCheck: false, analysis: analysis, latestWeighIn: read.weighIns.last { !$0.excluded },
            storedPlans: try all(PhasePlan.self), current: read.plan, checkIns: try all(CheckIn.self), settings: read.settings,
            today: moment.today, now: moment.now)
        try delete(PhasePlan.self, ids: start.replacedPlans, moment)
        try save([start.plan])
        try save(start.checkIns, moment)
        try putAwayTheWeeksCheckIn(start.settings, moment)
    }

    /// `-seedOwnTargets`: 180 g protein, 210 g carbs and 60 g fat, which is 2,100 kcal.
    private func setCoachsTargets(_ moment: Moment) throws(MacroCoreError) {
        try refresh(moment)
        guard let read, let analysis = read.analysis else { return }
        let coach = MacroTargets.grams(protein: 180, carbs: 210, fat: 60)
        if read.plan != nil {
            var own = OwnTargets.record(coach, analysis, today: moment.today)
            own.updatedAt = moment.now
            try save(CheckInSaves.own(own, stored: try all(CheckIn.self)), moment)
            try putAwayTheWeeksCheckIn(read.settings, moment)
        } else if let start = read.settings.assessmentStart {
            // As if set at onboarding, so the assessment ran under them.
            var own = OwnTargets.record(coach, on: start, expenditure: analysis.maintenance.formula, plan: nil)
            own.updatedAt = moment.now
            try save([own])
        }
    }

    /// `-seedToday`: breakfast, lunch and the afternoon's snacks as yesterday's were, so an evening has dinner left to fit.
    private func eatToday(_ moment: Moment) throws(MacroCoreError) {
        let yesterday = moment.today.adding(days: -1)
        let eaten = MacroReading.entries(try all(FoodEntry.self)).filter { $0.day == yesterday }
        try save(SampleEater.today(like: eaten, today: moment.today, now: moment.now, calendar: moment.calendar))
    }

    /// Saves `settings` with the week's check-in put away: the one the store holds now, after whatever was just saved.
    private func putAwayTheWeeksCheckIn(_ settings: MacroSettings, _ moment: Moment) throws(MacroCoreError) {
        var settings = settings
        settings.checkInPutAway = CheckInSaves.weekCheckInDay(try all(CheckIn.self), today: moment.today)
        settings.updatedAt = moment.now
        try save([settings])
    }
}
