import Foundation
import NutritionEngine
import SystemCore

// The Log tab's day as Kotlin receives it (`LogContract.swift`), made from the records in memory and the last analysis. What's in
// it and in what order are NutritionEngine's (`DayCards`, `UsualMeals`, `NowLine`, `DaySummary`).

extension MacroRecords {
    /// What a past day has still to catch up, out of the log as suggestions read it (`MacroApp.suggested`); nothing for today and the days
    /// ahead.
    func catchUp(_ day: Day, suggested: [FoodEntry], _ moment: MacroApp.Moment) -> [UsualMeal] {
        guard day < moment.today else { return [] }
        let usual = UsualMeals.on(day, entries: suggested, today: moment.today, calendar: moment.calendar)
        return UsualMeals.missing(usual, on: day, today: moment.today, state: dayStatus.first { $0.day == day }?.state)
    }
}

extension MacroRecords {
    /// The targets a day stands under, by the last analysis. Nil without one.
    func targets(on day: Day, _ analysis: MacroAnalysis?, _ moment: MacroApp.Moment) -> DailyTargets? {
        guard let analysis, let state = macroState(moment) else { return nil }
        return MacroAnalyst.standing(on: day, state, analysis)
    }

    /// A day's food and what its supplements add to it, as far as the day has got.
    func intake(on day: Day, _ moment: MacroApp.Moment) -> DayIntake {
        DayIntake(entries(on: day), doses: supplementLogs.filter { $0.day == day }, now: moment.now)
    }

    /// The gap before each of a day's meals but its first, by the meal's first food, from what's been eaten: none while meal timing is off, and
    /// none on a past day that isn't logged in full, where a snack may be missing. Today counts so far.
    func gapsBefore(on day: Day, _ analysis: MacroAnalysis?, _ moment: MacroApp.Moment) -> [UUID: MealGap] {
        guard settings.mealTiming, let profile, day == moment.today || analysis?.usable[day] != nil else { return [:] }
        let person = MacroState(profile: profile, settings: settings, today: moment.today, now: moment.now)
        return MealTiming.day(
            day, entries: eaten(on: day.adding(days: -3)...day.adding(days: 1)), known: [day],
            bedtime: { person.bedtime(on: $0, calendar: moment.calendar) }, calendar: moment.calendar
        )?.gapsBefore ?? [:]
    }
}

extension MacroLogDay {
    /// `day` as the Log tab shows it, from the records in memory and the last analysis, which has to be for the moment's own day
    /// and zone. `chips` are today's, and `usual` what a past day has still to catch up.
    init(
        day: Day, records: MacroRecords, analysis: MacroAnalysis?, chips: [MacroNowChip], usual: [UsualOffers.Offer], status: MacroAppStatus,
        moment: MacroApp.Moment
    ) {
        let today = moment.today
        let calendar = moment.calendar
        let entries = records.entries(on: day)
        let missing = usual.map(\.meal)
        let now = day == today ? moment.now : nil
        let items = DayCards.items(DayHours.groups(on: day, entries: entries, calendar: calendar), held: missing.map(\.time), now: now)

        let gaps = records.gapsBefore(on: day, analysis, moment)

        let strip = DayRange(today.adding(days: -5), today.adding(days: 1)).days
        let logged = Set(records.entries(on: strip[0]...strip[strip.count - 1]).map(\.day))
        let window = LogHours.window(
            first: records.settings.logFirstHour, last: records.settings.logLastHour, bed: records.settings.doseTimes?[.bedtime])
        self.init(
            day: day.iso, named: NearDay(day, today: today).rawValue, today: today.iso, past: day < today, revision: status.revision,
            analysis: status.analysis,
            week: strip.map { MacroStripDay(day: $0.iso, logged: logged.contains($0)) },
            summary: MacroDaySummary(
                DaySummary(records.intake(on: day, moment), targets: records.targets(on: day, analysis, moment), day: day, today: today)),
            catchUpAll: CatchUp.offersAll(missing)
                ? MacroCatchUpAll(
                    ids: usual.map(\.id), meals: usual.count, kcal: Int(whole: missing.map(\.latest.nutrients.kcal).reduce(0, +))) : nil,
            items: items.map { item in
                switch item {
                case .meal(let meal):
                    MacroDayItem(
                        item, at: DayCards.addTime(to: meal, now: moment.now, calendar: calendar),
                        meal: MacroMealCard(meal, records, gap: gaps[meal.id], calendar))
                case .held(let group):
                    MacroDayItem(
                        item, at: DayHours.addTime(group, now: moment.now),
                        usual: usual.filter { group.start <= $0.meal.time && $0.meal.time < group.end }.map { MacroUsualMeal($0, records, moment) })
                case .now(let group):
                    MacroDayItem(item, at: DayHours.addTime(group, now: moment.now), chips: chips)
                case .hours(let hours):
                    MacroDayItem(item, at: hours[0].start, hours: MacroHours(hours, window: window, now: now))
                }
            },
            opening: DayCards.opening(items)?.id, dayState: day < today ? records.dayState(of: day, moment) : nil)
    }
}

extension MacroDaySummary {
    init(_ summary: DaySummary) {
        self.init(
            kcal: summary.kcal, reading: summary.reading.rawValue, protein: summary.protein, proteinOver: summary.proteinOver,
            planned: summary.planned, fraction: summary.fraction)
    }
}

extension MacroDayItem {
    init(
        _ item: DayItem, at time: Date, meal: MacroMealCard? = nil, usual: [MacroUsualMeal] = [], chips: [MacroNowChip] = [],
        hours: MacroHours? = nil
    ) {
        let kind =
            switch item {
            case .meal: "meal"
            case .held: "held"
            case .now: "now"
            case .hours: "hours"
            }
        self.init(id: item.id, kind: kind, timeMillis: time.wholeMilliseconds, meal: meal, usual: usual, chips: chips, hours: hours)
    }
}

extension MacroMealCard {
    init(_ meal: Moment, _ records: MacroRecords, gap: MealGap?, _ calendar: Calendar) {
        let nutrients = meal.nutrients
        let all = records.settings.showAllMacros
        let save = MacroMealSave(meal.entries, records)
        self.init(
            title: save.name ?? MealName.of(meal, calendar: calendar),
            startMillis: meal.start.wholeMilliseconds, kcal: Int(whole: nutrients.kcal), protein: Int(whole: nutrients.protein),
            carbs: all ? Int(whole: nutrients.carbs) : nil, fat: all ? Int(whole: nutrients.fat) : nil,
            later: meal.entries.allSatisfy(records.foodLog.isUpcoming),
            foods: meal.entries.map { MacroFoodRow($0, later: records.foodLog.isUpcoming($0)) }, save: save,
            gap: gap.map { MacroGap(lasted: MacroDuration($0.duration), band: $0.band.rawValue, label: $0.band.label) })
    }
}

extension MacroFoodRow {
    init(_ entry: FoodEntry, later: Bool) {
        let lead = FoodRowFacts.lead(entry.nutrients)
        self.init(
            id: entry.id.uuidString, name: FoodLabel.short(entry.name), fullName: entry.name, caption: entry.amountLabel,
            marker: FoodMarker.of(entry.name), kcal: Int(whole: entry.nutrients.kcal), estimate: entry.isEstimate, later: later,
            leadMacro: lead?.macro.rawValue, leadGrams: lead.map { Int(whole: $0.grams) }, timeMillis: entry.date.wholeMilliseconds)
    }
}

extension MacroRelativeDay {
    /// The day `start` is in.
    init(of start: Date, _ moment: MacroApp.Moment) { self.init(Day(start, calendar: moment.calendar), moment) }

    init(_ day: Day, _ moment: MacroApp.Moment) { self.init(day: day.iso, said: RelativeDay(day, today: moment.today).rawValue) }
}

extension MacroUsualMeal {
    init(_ offer: UsualOffers.Offer, _ records: MacroRecords, _ moment: MacroApp.Moment) {
        let usual = offer.meal
        let foods = usual.latest.entries
        let fullName = SavedMeals.name(of: usual.latest, in: records.savedMeals)
        self.init(
            id: offer.id, title: MealName.of(usual.latest, calendar: moment.calendar), timeMillis: usual.time.wholeMilliseconds,
            sameAs: MacroRelativeDay(of: usual.latest.start, moment), kcal: Int(whole: usual.latest.nutrients.kcal),
            // A food alone comes with its full name, which a card has no room for.
            name: foods.count == 1 ? FoodLabel.title(fullName) : fullName, fullName: fullName, foods: foods.prefix(3).map { FoodMarker.of($0.name) })
    }
}

extension MacroNowChip {
    /// `id` is what a tap on a chip sends back (`NowChips.id`).
    static func row(_ line: NowLine, id: (String) -> String, _ moment: MacroApp.Moment) -> [MacroNowChip] {
        line.meals.map { chip in
            switch chip {
            case .sameAs(let usual):
                MacroNowChip(
                    id: id(chip.id), kind: "sameAs", name: SavedMeals.suggestedName(usual.entries),
                    detail: usual.entries.map(\.name).joined(separator: ", "), foods: usual.entries.count,
                    sameAs: MacroRelativeDay(of: usual.start, moment), kcal: Int(whole: usual.nutrients.kcal))
            case .saved(let meal):
                MacroNowChip(
                    id: id(chip.id), kind: "meal", name: meal.name, detail: meal.foods.map(\.name).joined(separator: ", "),
                    foods: meal.foods.count, kcal: Int(whole: meal.nutrients.kcal))
            }
        }
            + line.foods.map { food in
                MacroNowChip(
                    id: id(food.id), kind: "food", name: SavedMeals.shortName(food.template.name), detail: food.template.name, foods: 1,
                    kcal: Int(whole: food.template.nutrients.kcal))
            }
    }
}

extension MacroHours {
    init(_ hours: [HourGroup], window: ClosedRange<Int>, now: Date?) {
        let split = LogHours.split(hours, window: window)
        let offered = LogHours.offered(hours, window: window, now: now)
        func starts(_ hours: [HourGroup]) -> [Int64] { hours.map(\.start.wholeMilliseconds) }
        self.init(
            offered: starts(offered), more: LogHours.hasMore(hours, offered: offered), earlier: starts(split.earlier),
            shown: starts(split.shown), later: starts(split.later))
    }
}
