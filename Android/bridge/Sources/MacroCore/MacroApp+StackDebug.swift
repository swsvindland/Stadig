import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

// The debug launch's stack, drinks and fasts: `-seedSupplements`, `-seedMealTiming` and `-seedFast`, as iOS's launch has them, and
// `-seedOverLimit`, `-reminders` and `-remindersAt`, which are Android's own.

extension MacroApp {
    /// What's tracked beside the food, for the sample person, once their food and their plan are in.
    func seedStack(_ seed: MacroDebugSeed, _ moment: Moment) throws(MacroCoreError) {
        if seed.supplements { try seedSupplements(moment) }
        if seed.overLimit { try seedOverLimit(moment) }
    }

    /// Four supplements, two weeks of them taken, and drinks: fish oil and a multivitamin in the morning, pre-workout in the afternoon on
    /// training days, the multivitamin again in the evening and gummies at bedtime; coffee most mornings, an energy drink some afternoons, and
    /// some water. By the draws iOS's launch makes, over labels of our own: the ones iOS finds in its catalog are somebody's products.
    private func seedSupplements(_ moment: Moment) throws(MacroCoreError) {
        let stack = [
            sampleSupplement(
                "Fish Oil 1200 mg", 1, "softgel", [("Calories", 10, "kcal"), ("EPA", 216, "mg"), ("DHA", 144, "mg")],
                [Dose(time: .morning, count: 2)], moment),
            sampleSupplement(
                "Multivitamin", 1, "tablet",
                [("Vitamin D3", 25, "mcg"), ("Vitamin C", 90, "mg"), ("Zinc", 11, "mg"), ("Magnesium", 50, "mg"), ("Vitamin B12", 25, "mcg")],
                [Dose(time: .morning), Dose(time: .evening)], moment),
            sampleSupplement(
                "Pre-Workout", 1, "scoop", [("Calories", 5, "kcal"), ("Caffeine Anhydrous", 150, "mg"), ("Beta-Alanine", 1.6, "g")],
                [Dose(time: .afternoon, days: .trainingDays)], moment),
            sampleSupplement(
                "Sleep Gummies", 2, "gummy", [("Calories", 15, "kcal"), ("Magnesium", 50, "mg"), ("Melatonin", 3, "mg")],
                [Dose(time: .bedtime, count: 2)], moment),
        ]
        try fill(stack, moment)

        let records = try records(at: moment)
        guard let profile = records.profile else { return }
        let calendar = moment.calendar
        let coffee = search.food("usda:171890", own: records.own)
        var rng = SampleRandom(seed: 14)
        var (logs, drinks, water): ([SupplementLog], [FoodEntry], [WaterLog]) = ([], [], [])
        for offset in 1...14 {
            let day = moment.today.adding(days: -offset)
            for dose in records.doses(on: day, profile, calendar) where Double.random(in: 0...1, using: &rng) < 0.85 {
                let date = day.at(minutes: records.settings.minutes(dose.dose.time), calendar: calendar).addingTimeInterval(
                    Double(Int.random(in: -20...40, using: &rng)) * 60)
                logs.append(
                    SupplementLog(
                        supplement: dose.supplement, doseID: dose.dose.id, date: date, day: day, count: dose.dose.count, updatedAt: moment.now))
            }
            if let coffee {
                for cup in 0..<(Double.random(in: 0...1, using: &rng) < 0.5 ? 2 : 1) {
                    drinks.append(cupOf(coffee, on: day, at: day.at(minutes: 450 + cup * 180, calendar: calendar)))
                }
            }
            if Double.random(in: 0...1, using: &rng) < 0.4 {
                drinks.append(canOfEnergyDrink(on: day, at: day.at(hour: 15, minute: 30, calendar: calendar)))
            }
            for hour in [9, 12, 15, 18] where Double.random(in: 0...1, using: &rng) < 0.7 {
                water.append(WaterLog(date: day.at(hour: hour, minute: 0, calendar: calendar), day: day, ml: 500, updatedAt: moment.now))
            }
        }
        let morning = moment.today.at(hour: 7, minute: 30, calendar: calendar)
        if let coffee, morning <= moment.now { drinks.append(cupOf(coffee, on: moment.today, at: morning)) }
        try fill(logs, moment)
        try fill(drinks, moment)
        try fill(water, moment)
        _ = try putSettings(moment) { $0.tracksDrinks = true }
    }

    /// Vitamin D at two and a half times the safe upper limit, taken every morning for two weeks: what Up Next puts before all else.
    private func seedOverLimit(_ moment: Moment) throws(MacroCoreError) {
        let vitaminD = sampleSupplement("Vitamin D3", 1, "softgel", [("Vitamin D3", 10_000, "IU")], [Dose(time: .morning)], moment)
        try fill([vitaminD], moment)
        let logs = (1...14).map { offset in
            let day = moment.today.adding(days: -offset)
            return SupplementLog(
                supplement: vitaminD, doseID: vitaminD.doses[0].id, date: day.at(hour: 8, minute: 0, calendar: moment.calendar), day: day, count: 1,
                updatedAt: moment.now)
        }
        try fill(logs, moment)
    }

    /// Meal timing on, with a night's fast that went to 16 hours earlier in the week, and with `running` one of 24 hours since the last meal.
    /// Last of all, as it goes by the food there is.
    func seedMealTiming(running: Bool, _ moment: Moment) throws(MacroCoreError) {
        guard try putSettings(moment, { $0.tracksMealTiming = true }) else { return }
        let (records, calendar) = (try records(at: moment), moment.calendar)
        // The latest evening at least two days back with its dinner logged.
        let nights = (2...7).lazy.map { moment.today.adding(days: -$0) }
        let dinner = nights.compactMap { night in
            MealTiming.lastMeal(before: night.at(hour: 23, minute: 0, calendar: calendar), entries: records.entries(on: night...night)).flatMap {
                $0.end >= night.at(hour: 18, minute: 0, calendar: calendar) ? (night: night, end: $0.end) : nil
            }
        }.first
        if records.fasts.isEmpty, let dinner {
            // Without the breakfast that would have ended it.
            let (end, next) = (dinner.end.addingTimeInterval(16 * 3600), dinner.night.adding(days: 1))
            let skipped = records.entries(on: next...next).filter { $0.date > dinner.end && $0.date < end }
            if !skipped.isEmpty { try delete(FoodEntry.self, ids: skipped.map(\.id), moment) }
            try fill([Fast(start: dinner.end, goalHours: 16, end: end, updatedAt: moment.now)], moment)
        }
        guard running else { return }
        let start = MacroFastStart(
            action: UUID().uuidString, draft: MacroFastDraft(goalHours: 24, fromLastMeal: true, read: false),
            atMillis: moment.now.wholeMilliseconds)
        _ = try startFastJSON(
            requestJSON: BridgeJSON.string(start), nowMillis: moment.now.wholeMilliseconds, zoneID: moment.zone.identifier)
    }

    /// The doses' reminders turned on. With `minutesAhead` the next time of day that has a dose is moved to that long from now, so it can be
    /// waited for, and any that would have come before it with it. Late in the evening it's sooner: the settings hold a time of day
    /// within its day.
    func seedReminders(minutesAhead: Int?, _ moment: Moment) throws(MacroCoreError) {
        let records = try records(at: moment)
        var moved: (times: [DoseTime], at: Int)?
        if let minutesAhead, let profile = records.profile {
            let clock = moment.calendar.dateComponents([.hour, .minute], from: moment.now)
            let now = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
            let at = now + minutesAhead
            let due = Set(records.doses(on: moment.today, profile, moment.calendar).filter(\.open).map(\.dose.time))
            let times = DoseTime.allCases.filter(due.contains).sorted { records.settings.minutes($0) < records.settings.minutes($1) }
            let ahead = times.filter { records.settings.minutes($0) > now }
            // With all of today's past, the last of them comes again.
            let next = ahead.first ?? times.last
            moved = (times.filter { $0 == next || ahead.contains($0) && records.settings.minutes($0) < at }, at)
        }
        _ = try putSettings(moment) { settings in
            settings.supplementReminders = true
            for time in moved?.times ?? [] { settings = settings.with(time, at: moved?.at ?? 0) }
        }
    }

    private func sampleSupplement(
        _ name: String, _ serving: Double, _ unit: String, _ lines: [(String, Double, String)], _ doses: [Dose], _ moment: Moment
    ) -> Supplement {
        let facts = SupplementFacts(
            id: "custom:\(name)", name: name, servingCount: serving, unit: unit,
            ingredients: lines.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: $0.2) }, source: .custom)
        return Supplement(facts: facts, doses: doses, updatedAt: moment.now)
    }

    /// A small cup, with the caffeine it's typically got when the catalog doesn't say.
    private func cupOf(_ coffee: Food, on day: Day, at date: Date) -> FoodEntry {
        let (ml, basis) = (237.0, coffee.basis.rawValue)
        let unit = PortionUnit(id: basis, label: basis, kind: coffee.basis == .ml ? .volume : .mass, amount: 1)
        var micros = FoodUnits.micros(coffee, count: ml, unit: unit)
        if micros["caffeine"] == nil { micros["caffeine"] = Caffeine.estimate(name: coffee.name, brand: coffee.brand, grams: ml) }
        return FoodEntry(
            date: date, day: day, name: "Coffee", brand: coffee.brand, foodID: coffee.id, amountLabel: FoodUnits.label(count: ml, unit: unit),
            grams: ml, unitID: unit.id, count: ml, nutrients: FoodUnits.nutrients(coffee, count: ml, unit: unit), micros: micros,
            processing: coffee.processing, fermented: coffee.fermented, fluid: ml, source: .drink, updatedAt: date)
    }

    /// One without sugar, typed in: the catalog's are all somebody's.
    private func canOfEnergyDrink(on day: Day, at date: Date) -> FoodEntry {
        let (ml, unit) = (473.0, PortionUnit(id: "ml", label: "ml", kind: .volume, amount: 1))
        return FoodEntry(
            date: date, day: day, name: "Energy drink", amountLabel: FoodUnits.label(count: ml, unit: unit), grams: ml, unitID: unit.id, count: ml,
            nutrients: Nutrients(kcal: 10, protein: 0, carbs: 2, fat: 0), micros: ["caffeine": 160], fluid: ml, source: .drink, updatedAt: date)
    }
}
