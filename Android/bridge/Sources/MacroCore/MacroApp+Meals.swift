import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// Saved meals: the page of one, the foods logged together that could be one, and every change to them. The rules are NutritionEngine's
// (`SavedMealEdits`, `SavedMeals`); here is the meal they're given, which is always the store's own copy, and what each change is said as.

extension MacroApp {
    // MARK: - Calls

    /// A saved meal, or the foods logged that others logged at a time would join (a `MacroMealRequest`), as `BridgeJSON` of a
    /// `MacroMealScreen`.
    public func mealJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroMealRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let picked = request.pickedMillis.map { Date(wholeMilliseconds: $0) }
        let skipping = try Self.ids(request.skipping)
        let records = try records(at: moment)
        let meal: MacroMeal?
        if let id = request.saved {
            let id = try Self.mealID(id)
            meal = records.savedMeals.first { $0.id == id }.map {
                MacroMeal(records.own.asLogged($0), skipping: skipping, time: MacroLoggerTime(picked: picked, day: day, moment))
            }
        } else {
            let time = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
            meal = Timeline.moment(joining: time, in: records.entries(on: Day(time, calendar: moment.calendar))).map {
                MacroMeal($0, records)
            }
        }
        return BridgeJSON.string(MacroMealScreen(meal: meal))
    }

    /// Changes, deletes or logs a saved meal, or makes one (a `MacroMealChange`), and says so as `BridgeJSON` of a `MacroReceipt`:
    /// "mealSaved", "mealUpdated", "mealDeleted" and "loggedMeal", or "saved" for what its page shows by itself, a name, an amount or a food
    /// taken out. Only a meal deleted and one logged have an Undo; what's "saved" leaves the one on screen as it is. It's "tooLate" when the
    /// meal has gone, and the foods to save as one have.
    public func changeMealJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroMealChange = try Self.decode(requestJSON)
        guard let kind = MacroMealChangeKind(rawValue: request.kind) else {
            throw .invalidRequest("There's no '\(request.kind)' of a saved meal")
        }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            switch kind {
            case .save: return try saveMeal(request, records, moment)
            case .log: return try logMeal(request, moment)
            case .update:
                let foods = records.entries(try Self.ids(request.foods))
                guard let meal = try storedMeal(request.meal), !foods.isEmpty else { return tooLate(moment) }
                return try save(SavedMealEdits.updated(meal, from: foods), as: .mealUpdated, moment)
            case .rename:
                guard let meal = try storedMeal(request.meal) else { return tooLate(moment) }
                return try apply(SavedMealEdits.renamed(meal, to: request.name ?? ""), moment)
            case .replace:
                guard let meal = try storedMeal(request.meal) else { return tooLate(moment) }
                return try replace(request.amount, in: meal, records, moment)
            case .remove:
                let foods = try Self.ids(request.foods)
                guard let food = foods.first, foods.count == 1 else { throw .invalidRequest("One food is taken out of a meal at a time") }
                guard let meal = try storedMeal(request.meal) else { return tooLate(moment) }
                return try apply(SavedMealEdits.replacing(food: food, in: meal, with: nil), moment)
            case .delete:
                guard let meal = try storedMeal(request.meal) else { return nothing(moment) }
                return try delete(meal, moment)
            }
        }
        return BridgeJSON.string(receipt)
    }

    // MARK: - What a change writes

    private func saveMeal(_ request: MacroMealChange, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let foods = records.entries(try Self.ids(request.foods))
        let id = try Self.mealID(request.record)
        guard !foods.isEmpty else { return tooLate(moment) }
        var meal = SavedMealEdits.made(named: request.name ?? "", from: foods)
        meal.id = id
        return try save(meal, as: .mealSaved, moment)
    }

    /// Logs the meal, as it was at the tap that failed when this is that one again (`FoodTap`).
    private func logMeal(_ request: MacroMealChange, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let day = try Self.day(request.day, moment)
        let skipping = try Self.ids(request.foods)
        return try log(request.action, asked: .meal(request), moment) { () throws(MacroCoreError) in
            guard let meal = try storedMeal(request.meal) else { return nil }
            let time = LogTime.date(
                picked: request.pickedMillis.map { Date(wholeMilliseconds: $0) }, day: day, today: moment.today, now: moment.now,
                calendar: moment.calendar)
            let foods = meal.entries(at: time, skipping: skipping, calendar: moment.calendar)
            return FoodTap(asked: .meal(request), foods: try newEntries(foods, moment), said: .meal(meal.name, of: meal.foods.count))
        }?.receipt ?? tooLate(moment)
    }

    /// The food of the amount on screen, at that amount from now on. It's "tooLate" when the food has gone, or when anything but this sheet has
    /// changed it since the sheet opened, and "notSaved" without an amount.
    private func replace(
        _ request: MacroAmountRequest?, in meal: SavedMeal, _ records: MacroRecords, _ moment: Moment
    ) throws(MacroCoreError) -> MacroReceipt {
        guard let request, request.meal.flatMap(UUID.init(uuidString:)) == meal.id else {
            throw .invalidRequest("A meal's food is replaced by an amount of it")
        }
        guard let open = try open(request, records, moment), open.isAsSent, let before = open.draft.entry,
            let stored = meal.foods.first(where: { $0.id == before.id })
        else { return tooLate(moment) }
        // The sheet has the food at the person's numbers, as Log logs it. With the amount left alone the meal keeps the ones it was saved
        // with, as on iOS, or they'd stay in it after the correction was taken away.
        let draft = open.draft.amountChanged ? open.draft : AmountDraft(editing: stored, food: open.draft.food)
        guard var food = draft.edited(at: before.date, now: moment.now, locale: Self.plain) else { return notSaved([before.name], moment) }
        // A change to a food that's logged stamps it, and it's by its stamp that a sheet knows the food it opened on.
        food.updatedAt = max(moment.now, stored.updatedAt.addingTimeInterval(0.001))
        let receipt = try apply(SavedMealEdits.replacing(food: food.id, in: meal, with: food), moment)
        if receipt.wrote, let sheet = request.state?.sheet { _ = sheetSaves.offer(sheet, as: Self.copyID(food, in: request.meal)) }
        return receipt
    }

    private func apply(_ change: SavedMealEdits.Change, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        switch change {
        case .save(let meal): try save(meal, as: .saved, moment)
        case .delete(let meal): try delete(meal, moment)
        case .nothing: nothing(moment)
        }
    }

    private func save(_ meal: SavedMeal, as kind: MacroReceiptKind, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        // Past its deletion too, for one that's made again under its id.
        let meal = SavedMealEdits.stamped(meal, at: try later(than: SavedMeal.self, id: meal.id, moment.now))
        guard try save([meal], moment)[meal.id] == .written else { return notSaved([meal.name], moment) }
        return receipt(kind, meal.foods, name: meal.name, moment)
    }

    private func delete(_ meal: SavedMeal, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        try delete(SavedMeal.self, ids: [meal.id], moment)
        let undo = actions.undoable(.meal(meal, past: MacroActions.past([meal.updatedAt], moment)))
        return receipt(.mealDeleted, meal.foods, name: meal.name, undo: undo, moment)
    }

    /// The saved meal as the store has it, and not as it's held: a change to an older copy would be passed over, or take a later one back.
    func storedMeal(_ id: String?) throws(MacroCoreError) -> SavedMeal? { try get(SavedMeal.self, id: try Self.mealID(id)) }

    private static func mealID(_ id: String?) throws(MacroCoreError) -> UUID {
        guard let uuid = id.flatMap(UUID.init(uuidString:)) else { throw .invalidRequest("A saved meal's id is a UUID, not '\(id ?? "")'") }
        return uuid
    }
}

// MARK: - As Kotlin receives them

extension MacroMeal {
    /// Foods logged.
    fileprivate init(_ meal: Moment, _ records: MacroRecords) {
        let save = MacroMealSave(meal.entries, records)
        self.init(
            name: save.name, startMillis: meal.start.wholeMilliseconds, meal.entries, skipping: [], later: records.foodLog.isUpcoming, save: save)
    }

    /// A saved meal, its foods as a tap on Log would log them.
    fileprivate init(_ meal: SavedMeal, skipping: Set<UUID>, time: MacroLoggerTime) {
        self.init(name: meal.name, meal.foods, skipping: skipping, later: { _ in false }, time: time)
    }

    private init(
        name: String?, startMillis: Int64? = nil, _ foods: [FoodEntry], skipping: Set<UUID>, later: (FoodEntry) -> Bool,
        save: MacroMealSave? = nil, time: MacroLoggerTime? = nil
    ) {
        let kept = foods.filter { !skipping.contains($0.id) }
        let total = Nutrients.sum(kept.map(\.nutrients))
        self.init(
            name: name, startMillis: startMillis,
            foods: foods.map { food in
                var row = MacroFoodRow(food, later: later(food))
                row.caption = FoodRowFacts.caption(food, estimate: false)
                return MacroMealFood(food: row, kept: !skipping.contains(food.id))
            },
            kept: kept.count, kcal: Int(whole: total.kcal), protein: Int(whole: total.protein), carbs: Int(whole: total.carbs),
            fat: Int(whole: total.fat), save: save, time: time)
    }
}

extension MacroMealSave {
    init(_ foods: [FoodEntry], _ records: MacroRecords) {
        let state: MacroMealState
        var meal: SavedMeal?
        switch SavedMealEdits.state(of: foods, in: records.savedMeals) {
        case .new: state = foods.count > 1 ? .new : .alone
        case .saved(let saved): (state, meal) = (.saved, saved)
        case .changed(let saved): (state, meal) = (.changed, saved)
        }
        self.init(state: state.rawValue, meal: meal?.id.uuidString, name: meal?.name, suggestedName: SavedMeals.suggestedName(foods))
    }
}
