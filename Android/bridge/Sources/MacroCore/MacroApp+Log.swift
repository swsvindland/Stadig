import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// The Log tab's day, and logging food again, deleting it and taking either back. The rules are NutritionEngine's (`DayCards`,
// `UsualMeals`, `LogAgain`, `EntryEdits`); here are the records they're given, the one place new food is made ready to save, and
// what each write is said as.
//
// A write answers from the records in memory and waits for no analysis: Kotlin asks for that with `settleJSON` once the writes
// have stopped.

extension MacroApp {
    // MARK: - Calls

    /// Analyses what has been logged since the last analysis, saves what that has due, and ranks what to log again. Returns the
    /// status, as `BridgeJSON` of a `MacroAppStatus`, whose `analysis` has moved when there was anything to do. Kotlin calls it a
    /// moment after the last of a run of writes.
    public func settleJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try analysed(at: moment, settling: true)
        return BridgeJSON.string(status(moment))
    }

    /// A day of the Log tab (a `MacroLogRequest`), as `BridgeJSON` of a `MacroLogDay`.
    public func logDayJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroLogRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let (records, analysed) = try analysed(at: moment)
        let chips = day == moment.today ? nowChips(visit: request.visit, records, moment) : nil
        return BridgeJSON.string(
            MacroLogDay(day: day, records: records, analysis: analysed.analysis, chips: chips, status: status(moment), moment: moment))
    }

    /// Logs something again (a `MacroAgainRequest`), and says what was logged as `BridgeJSON` of a `MacroReceipt`. What isn't there
    /// any more, or has been caught up meanwhile, is "nothing".
    public func logAgainJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroAgainRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let picked = request.toMillis.map { Date(wholeMilliseconds: $0) }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            switch request.kind {
            case "food":
                let foods = records.entries(try Self.ids(request.ids))
                let date = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
                return try log(LogAgain.copy(NutritionEngine.Moment(entries: foods), to: date), as: .again, moment)
            case "meal":
                let foods = records.entries(try Self.ids(request.ids))
                return try log(LogAgain.copy(NutritionEngine.Moment(entries: foods), to: picked ?? moment.now), as: .again, moment)
            case "chip":
                return try logChip(request.ids.first ?? "", in: nowChips(visit: request.visit, records, moment), moment)
            case "usual", "allUsual":
                let missing = records.catchUp(day, moment).filter { request.kind == "allUsual" || $0.time == picked }
                return try logUsual(missing, records, moment)
            default: throw .invalidRequest("There's no logging a '\(request.kind)' again")
            }
        }
        return BridgeJSON.string(receipt)
    }

    /// Deletes foods (a `MacroFoodsRequest`), and says which as `BridgeJSON` of a `MacroReceipt`. Those that are gone already
    /// aren't counted.
    public func deleteFoodsJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFoodsRequest = try Self.decode(requestJSON)
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            let foods = records.entries(try Self.ids(request.ids))
            guard !foods.isEmpty else { return nothing(moment) }
            try delete(FoodEntry.self, ids: foods.map(\.id), moment)
            let undo = actions.undoable(.deleted(foods, past: MacroActions.past(foods.map(\.updatedAt), moment)))
            return receipt("deleted", foods, name: foods.count == 1 ? foods[0].name : nil, undo: undo, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Takes back the action whose receipt had this token, as `BridgeJSON` of a `MacroReceipt`: "undone", or "nothing" when
    /// another action has been made since or it's been taken back already. One that failed can be tried again.
    public func undoJSON(token: Int32, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let records = try records(at: moment)
        guard let step = actions.step(Int(token)) else { return BridgeJSON.string(nothing(moment)) }
        let receipt = try takeBack(step, records, moment)
        if receipt.kind != "notSaved" { actions.undone() }
        return BridgeJSON.string(receipt)
    }

    // MARK: - Writing food

    /// What food is logged as, for the line that says so.
    enum Logged {
        /// "Logged Greek yogurt", or "Logged 3 foods".
        case foods
        /// "Logged 3 foods again"; one alone is said as `foods`.
        case again
        /// "Logged Lunch".
        case meal(String)
        /// "Logged 3 meals".
        case meals(Int)
    }

    /// Logs food made by any of the engine's ways of making it, as new entries (`newEntries`), in one write with one Undo.
    func log(_ made: [FoodEntry], as what: Logged, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        guard !made.isEmpty else { return nothing(moment) }
        let entries = Self.newEntries(made, moment)
        let stored = try store(entries, moment)
        guard !stored.isEmpty else { return notSaved(entries, moment) }
        let undo = actions.undoable(.added(stored.map(\.id)))
        let one = stored.count == 1 ? FoodLabel.short(stored[0].name) : nil
        switch what {
        case .again where entries.count > 1: return receipt("loggedAgain", stored, of: entries.count, undo: undo, moment)
        case .foods, .again: return receipt("logged", stored, of: entries.count, name: one, undo: undo, moment)
        case .meal(let name): return receipt("loggedMeal", stored, of: entries.count, name: name, undo: undo, moment)
        case .meals(let count): return receipt("loggedMeals", stored, of: entries.count, meals: count, undo: undo, moment)
        }
    }

    /// Saves edits of foods in the log, each stamped past its own copy (`EntryEdits.edited`), and says so as `kind`. A food that's
    /// gone meanwhile isn't brought back by an edit.
    func update(_ edits: [FoodEntry], as kind: String, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let before = try records(at: moment).entries(Set(edits.map(\.id)))
        let there = Set(before.map(\.id))
        let edited = EntryEdits.edited(edits.filter { there.contains($0.id) }, over: before, at: moment.now, calendar: moment.calendar)
        guard !edited.isEmpty else { return nothing(moment) }
        let stored = try store(edited, moment)
        guard !stored.isEmpty else { return notSaved(edited, moment) }
        let changed = Set(stored.map(\.id))
        let undo = actions.undoable(.edited(before.filter { changed.contains($0.id) }))
        return receipt(kind, stored, of: edited.count, name: stored.count == 1 ? stored[0].name : nil, undo: undo, moment)
    }

    /// Every new entry is made ready here, whichever engine function or package made it, since most of those read the clock and
    /// the zone of the process: an id nothing else has, the day its time falls on in the call's zone, and the call's moment as
    /// its stamp, which is also when it was first logged. Then the batch is closed up to now, as iOS does (`LogAgain.settled`).
    static func newEntries(_ made: [FoodEntry], _ moment: Moment) -> [FoodEntry] {
        let entries = made.map { entry in
            var entry = entry
            entry.id = UUID()
            entry.day = Day(entry.date, calendar: moment.calendar)
            entry.updatedAt = moment.now
            entry.loggedAt = nil
            return entry
        }
        return LogAgain.settled(entries, now: moment.now, calendar: moment.calendar)
    }

    /// Saves entries in one batch, and gives back those the store took.
    private func store(_ entries: [FoodEntry], _ moment: Moment) throws(MacroCoreError) -> [FoodEntry] {
        let outcomes = try save(entries, moment)
        return entries.filter { outcomes[$0.id] == .written }
    }

    private func takeBack(_ step: UndoStep, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        switch step {
        case .added(let ids):
            let foods = records.entries(Set(ids))
            guard !foods.isEmpty else { return nothing(moment) }
            try delete(FoodEntry.self, ids: foods.map(\.id), moment)
            return receipt("undone", foods, moment)
        case .edited(let before):
            let now = records.entries(Set(before.map(\.id)))
            return try bringBack(EntryEdits.restored(before, over: now, at: moment.now, calendar: moment.calendar), moment)
        case .deleted(let foods, let past):
            return try bringBack(EntryEdits.broughtBack(foods, at: max(moment.now, past), calendar: moment.calendar), moment)
        case .meal(let meal, let past):
            let back = SavedMealEdits.stamped(meal, at: max(moment.now, past))
            guard try save([back], moment)[back.id] == .written else { return notSaved(meal.foods, moment) }
            return receipt("undone", meal.foods, name: meal.name, moment)
        }
    }

    private func bringBack(_ foods: [FoodEntry], _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let stored = try store(foods, moment)
        return stored.isEmpty ? notSaved(foods, moment) : receipt("undone", stored, of: foods.count, moment)
    }

    // MARK: - Logging again

    private func logChip(_ id: String, in chips: NowChips, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        if let chip = chips.meals.first(where: { $0.id == id }) {
            switch chip {
            case .sameAs(let usual): return try log(LogAgain.copy(usual, to: moment.now), as: .again, moment)
            case .saved(let meal): return try log(meal.entries(at: moment.now), as: .meal(meal.name), moment)
            }
        }
        guard let food = chips.foods.first(where: { $0.id == id }) else { return nothing(moment) }
        return try log([LogAgain.copy(food.template, to: moment.now)], as: .foods, moment)
    }

    /// Usual meals at their times, in one write: a day caught up. One alone is said by its name.
    private func logUsual(_ usual: [UsualMeal], _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let foods = usual.flatMap { LogAgain.copy($0.latest, to: $0.time) }
        guard usual.count < 2, let only = usual.first else { return try log(foods, as: .meals(usual.count), moment) }
        return try log(foods, as: foods.count == 1 ? .foods : .meal(SavedMeals.name(of: only.latest, in: records.savedMeals)), moment)
    }

    // MARK: - Receipts

    private func receipt(
        _ kind: String, _ foods: [FoodEntry], of asked: Int? = nil, name: String? = nil, meals: Int? = nil, undo: Int? = nil,
        _ moment: Moment
    ) -> MacroReceipt {
        var caffeine: Int?
        if case .caffeine(let mg) = LoggedAmount(foods) { caffeine = Int(mg.rounded()) }
        return MacroReceipt(
            kind: kind, name: name, foods: foods.count, of: asked == foods.count ? nil : asked, meals: meals,
            kcal: Int(Nutrients.sum(foods.map(\.nutrients)).kcal.rounded()), caffeine: caffeine, toNow: false, undo: undo,
            status: status(moment))
    }

    func nothing(_ moment: Moment) -> MacroReceipt { MacroReceipt(kind: "nothing", foods: 0, kcal: 0, toNow: false, status: status(moment)) }

    /// The store took none of them. They're named in full, as iOS names what it couldn't save, and have no calories: nothing was
    /// logged, and what can't be stored may have none that can be said.
    private func notSaved(_ foods: [FoodEntry], _ moment: Moment) -> MacroReceipt {
        MacroReceipt(
            kind: "notSaved", name: foods.count == 1 ? foods[0].name : nil, foods: foods.count, kcal: 0, toNow: false, status: status(moment))
    }

    // MARK: - Requests

    /// The day a request names, or today.
    static func day(_ iso: String?, _ moment: Moment) throws(MacroCoreError) -> Day {
        guard let iso else { return moment.today }
        guard let day = Day(iso: iso) else { throw .invalidRequest("'\(iso)' isn't a day") }
        return day
    }

    static func ids(_ ids: [String]) throws(MacroCoreError) -> Set<UUID> {
        var found: Set<UUID> = []
        for id in ids {
            guard let uuid = UUID(uuidString: id) else { throw .invalidRequest("'\(id)' isn't a food's id") }
            found.insert(uuid)
        }
        return found
    }
}

// MARK: - The Now row's chips

/// The chips under the hour it is: the meals of now, then the foods.
struct NowChips {
    var visit: Int
    var day: Day
    var meals: [NowLineMeal]
    var foods: [LogAgainItem]
}

extension MacroApp {
    /// How long what's worth logging again stays right as the clock moves: iOS takes its order again after ten minutes away
    /// (`AppModel.awayLimit`).
    static let rankingLasts: TimeInterval = 10 * 60

    /// The chips of a visit to today, taken by the first call of it. They hold still while they're tapped, so a food logged stays
    /// where it was and doesn't move the next one out from under a thumb. An empty row is taken again: the first food ever logged
    /// has no order yet.
    func nowChips(visit: Int, _ records: MacroRecords, _ moment: Moment) -> NowChips {
        if let nowChips, nowChips.visit == visit, nowChips.day == moment.today, !nowChips.meals.isEmpty || !nowChips.foods.isEmpty {
            return nowChips
        }
        let made = analysed?.ranking
        let ranking = made.flatMap { abs(moment.now.timeIntervalSince($0.at)) < Self.rankingLasts ? $0 : nil } ?? Ranking(records, moment)
        analysed?.ranking = ranking
        let usual = LogAgain.usual(
            at: moment.now, entries: records.foodLog.eaten, logged: records.entries(on: moment.today), today: moment.today,
            calendar: moment.calendar)
        let chips = NowChips(
            visit: visit, day: moment.today, meals: SavedMealEdits.nowLine(usual: usual, suggestions: ranking.meals),
            foods: Array(ranking.logAgain.prefix(10)))
        nowChips = chips
        return chips
    }
}

// MARK: - The day

extension MacroRecords {
    /// What a past day has still to catch up; nothing for today and the days ahead, whose log isn't read for it.
    func catchUp(_ day: Day, _ moment: MacroApp.Moment) -> [UsualMeal] {
        guard day < moment.today else { return [] }
        let usual = UsualMeals.on(day, entries: foodLog.eaten, today: moment.today, calendar: moment.calendar)
        return UsualMeals.missing(usual, on: day, today: moment.today, state: dayStatus.first { $0.day == day }?.state)
    }
}

extension MacroLogDay {
    /// `day` as the Log tab shows it, from the records in memory and the last analysis, which has to be for the moment's own day
    /// and zone. `chips` are today's.
    init(
        day: Day, records: MacroRecords, analysis: MacroAnalysis?, chips: NowChips?, status: MacroAppStatus, moment: MacroApp.Moment
    ) {
        let today = moment.today
        let calendar = moment.calendar
        let entries = records.entries(on: day)
        let missing = records.catchUp(day, moment)
        let now = day == today ? moment.now : nil
        let items = DayCards.items(DayHours.groups(on: day, entries: entries, calendar: calendar), held: missing.map(\.time), now: now)

        let intake = DayIntake(entries, doses: records.supplementLogs.filter { $0.day == day }, now: moment.now)
        var targets = analysis?.keptTargets(on: day, today: today)
        if targets == nil, let analysis, let state = records.macroState(moment) { targets = MacroAnalyst.targets(on: day, state, analysis) }

        let strip = DayRange(today.adding(days: -5), today.adding(days: 1)).days
        let logged = Set(records.entries(on: strip[0]...strip[strip.count - 1]).map(\.day))
        let window = LogHours.window(
            first: records.settings.logFirstHour, last: records.settings.logLastHour, bed: records.settings.doseTimes?[.bedtime])
        self.init(
            day: day.iso, today: today.iso, revision: status.revision, analysis: status.analysis,
            week: strip.map { MacroStripDay(day: $0.iso, logged: logged.contains($0)) },
            summary: MacroDaySummary(DaySummary(intake, targets: targets, day: day, today: today)),
            catchUpAll: missing.count > 1
                ? MacroCatchUpAll(meals: missing.count, kcal: Int(missing.map(\.latest.nutrients.kcal).reduce(0, +).rounded())) : nil,
            items: items.map { item in
                switch item {
                case .meal(let meal):
                    MacroDayItem(
                        item, at: DayCards.addTime(to: meal, now: moment.now, calendar: calendar), meal: MacroMealCard(meal, records, calendar))
                case .held(let group):
                    MacroDayItem(
                        item, at: DayHours.addTime(group, now: moment.now),
                        usual: missing.filter { group.start <= $0.time && $0.time < group.end }.map { MacroUsualMeal($0, records, calendar) })
                case .now(let group):
                    MacroDayItem(item, at: DayHours.addTime(group, now: moment.now), chips: chips?.contract(calendar) ?? [])
                case .hours(let hours):
                    MacroDayItem(item, at: hours[0].start, hours: MacroHours(hours, window: window, now: now))
                }
            },
            opening: DayCards.opening(items)?.id)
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
    init(_ meal: Moment, _ records: MacroRecords, _ calendar: Calendar) {
        let nutrients = meal.nutrients
        self.init(
            title: SavedMeals.meal(for: meal.entries, in: records.savedMeals)?.name ?? MealName.of(meal, calendar: calendar),
            startMillis: meal.start.wholeMilliseconds, kcal: whole(nutrients.kcal), protein: whole(nutrients.protein),
            carbs: whole(nutrients.carbs), fat: whole(nutrients.fat), later: meal.entries.allSatisfy(records.foodLog.isUpcoming),
            foods: meal.entries.map { MacroFoodRow($0, later: records.foodLog.isUpcoming($0)) })
    }
}

extension MacroFoodRow {
    init(_ entry: FoodEntry, later: Bool) {
        let lead = FoodRowFacts.lead(entry.nutrients)
        self.init(
            id: entry.id.uuidString, name: FoodLabel.short(entry.name), fullName: entry.name, caption: entry.amountLabel,
            marker: FoodMarker.of(entry.name), kcal: whole(entry.nutrients.kcal), estimate: entry.isEstimate, later: later,
            leadMacro: lead?.macro.rawValue, leadGrams: lead.map { whole($0.grams) }, timeMillis: entry.date.wholeMilliseconds)
    }
}

extension MacroUsualMeal {
    init(_ usual: UsualMeal, _ records: MacroRecords, _ calendar: Calendar) {
        let foods = usual.latest.entries
        let name = SavedMeals.name(of: usual.latest, in: records.savedMeals)
        self.init(
            title: MealName.of(usual.latest, calendar: calendar), timeMillis: usual.time.wholeMilliseconds,
            sameAs: Day(usual.latest.start, calendar: calendar).iso, kcal: whole(usual.latest.nutrients.kcal),
            // A food alone comes with its full name, which a card has no room for.
            name: foods.count == 1 ? FoodLabel.title(name) : name, foods: foods.prefix(3).map { FoodMarker.of($0.name) })
    }
}

extension NowChips {
    func contract(_ calendar: Calendar) -> [MacroNowChip] {
        meals.map { chip in
            switch chip {
            case .sameAs(let usual):
                MacroNowChip(
                    id: chip.id, kind: "sameAs", name: SavedMeals.suggestedName(usual.entries),
                    detail: usual.entries.map(\.name).joined(separator: ", "), sameAs: Day(usual.start, calendar: calendar).iso,
                    kcal: whole(usual.nutrients.kcal))
            case .saved(let meal):
                MacroNowChip(
                    id: chip.id, kind: "meal", name: meal.name, detail: meal.foods.map(\.name).joined(separator: ", "),
                    kcal: whole(meal.nutrients.kcal))
            }
        }
            + foods.map { food in
                MacroNowChip(
                    id: food.id, kind: "food", name: SavedMeals.shortName(food.template.name), detail: food.template.name,
                    kcal: whole(food.template.nutrients.kcal))
            }
    }
}

extension MacroHours {
    init(_ hours: [HourGroup], window: ClosedRange<Int>, now: Date?) {
        let split = LogHours.split(hours, window: window)
        func starts(_ hours: [HourGroup]) -> [Int64] { hours.map(\.start.wholeMilliseconds) }
        self.init(
            offered: starts(LogHours.offered(hours, window: window, now: now)), earlier: starts(split.earlier), shown: starts(split.shown),
            later: starts(split.later))
    }
}

private func whole(_ value: Double) -> Int { Int(value.rounded()) }
