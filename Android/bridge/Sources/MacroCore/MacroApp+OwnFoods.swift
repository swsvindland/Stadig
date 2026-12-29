import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SQLiteStore

// The person's own foods, the catalog's they starred and the ones whose numbers they corrected. Which food an id is and what a correction
// comes to are FoodLogging's (`OwnFoods`, `FoodEntries`); here is what a change to one of them leaves out of date, and how one is made.

extension MacroApp {
    /// The one place that hears of a change to the person's own foods, their stars or their corrections, whichever it was, and whether this
    /// handle wrote it or found it in the store.
    func ownFoodsChanged(from before: OwnFoods) {
        guard let own = records?.own, own != before else { return }
        search.logChanged()
        // A star changes which foods are listed, and not what any of them comes to.
        guard own.foods != before.foods || own.corrections != before.corrections else { return }
        suggestedLog?.take(corrections: own.corrections)
        forgetOffers()
        // As from another time of day, so that it's ranked again when it's next asked for.
        analysed?.ranking.at = .distantPast
    }

    /// Lets go of all that's on offer, when the numbers it says may not be the ones a tap would log now: nobody has read those, so it's too
    /// late for it. It's too late for what couldn't be saved as well, whichever food it was, or trying it again would log the old numbers or
    /// ones that weren't on the screen.
    func forgetOffers() {
        nowChips.forget()
        usualOffers.forget()
        tileOffers.forget()
        matchOffers.forget()
        fitsOffers.forget()
        loggerOffers.forget()
        fixes.forget()
        drinkOffers.forget()
        failedTaps.change { $0.outdate() }
    }

    // MARK: - The log as suggestions read it

    /// What's been eaten, as everything that offers it again reads it: the entries of a food the person has corrected since say their
    /// numbers (`OwnFoods.asSuggested`), which are what a tap logs. While nothing's corrected it's the log itself. Years of entries are gone
    /// through for it once. From then on it's kept: it follows the log here, and their corrections in `ownFoodsChanged`.
    func suggested(_ records: MacroRecords) -> [FoodEntry] {
        let (eaten, corrections) = (records.foodLog.eaten, records.own.corrections)
        guard !corrections.isEmpty else {
            suggestedLog = nil
            return eaten
        }
        if suggestedLog == nil { suggestedLog = SuggestedLog(eaten, corrections: corrections) }
        suggestedLog?.take(logged: eaten)
        return suggestedLog?.foods ?? eaten
    }
}

extension OwnFoods {
    /// A saved meal with its foods as a tap logs them: at the person's numbers, where they've corrected one since it was saved.
    func asLogged(_ meal: SavedMeal) -> SavedMeal { asLogged([meal])[0] }

    /// Many of them at once, since they have the same few foods.
    func asLogged(_ meals: [SavedMeal]) -> [SavedMeal] {
        var foods = asSuggested(meals.flatMap(\.foods))[...]
        return meals.map { meal in
            var meal = meal
            let count = meal.foods.count
            meal.foods = Array(foods.prefix(count))
            foods = foods.dropFirst(count)
            return meal
        }
    }
}

// MARK: - "Your numbers"

extension MacroApp {
    /// A food's name and numbers for the amount on screen, as its fields open or with what's typed in them (a `MacroFoodEditorRequest`), as
    /// `BridgeJSON` of a `MacroFoodEditorScreen`.
    public func foodEditorJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFoodEditorRequest = try Self.decode(requestJSON)
        let records = try records(at: moment)
        var screen = MacroFoodEditorScreen()
        if let open = try openForNumbers(request.amount, records, moment), let numbers = Self.numbers(of: open) {
            screen.editor = try editor(numbers, copy: request.copy, typed: request.typed, records)
        }
        return BridgeJSON.string(screen)
    }

    /// Saves a food's numbers, or has it go by the catalog's again (a `MacroFoodSave`), and says what came of it as `BridgeJSON` of a
    /// `MacroFoodSaved`, with the amount sheet as it stands then.
    public func saveFoodJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFoodSave = try Self.decode(requestJSON)
        let saved = try once(request.action, moment) { records throws(MacroCoreError) in try saveFood(request, records, moment) }
        return BridgeJSON.string(saved)
    }

    /// Stars a food, or takes its star off (a `MacroFavoriteChange`), and says how it is then as `BridgeJSON` of a `MacroFavorite`.
    public func favoriteJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFavoriteChange = try Self.decode(requestJSON)
        guard !request.food.isEmpty else { throw .invalidRequest("A star is a food's") }
        let stars = try records(at: moment).ownRecords.favorites.filter { $0.foodID == request.food }
        if request.on, stars.isEmpty {
            // Past the star's deletion too: taken off before the clock was set back, it would stay off.
            let stamp = try later(than: FavoriteRecord.self, id: FavoriteRecord.id(for: request.food), moment.now)
            _ = try save([FavoriteRecord(foodID: request.food, updatedAt: stamp)], moment)
        } else if !request.on {
            try delete(FavoriteRecord.self, ids: stars.map(\.id), moment)
        }
        let on = records?.own.favorites.contains(request.food) ?? false
        return BridgeJSON.string(MacroFavorite(food: request.food, on: on, status: status(moment)))
    }

    // MARK: What the numbers are of

    private func openForNumbers(_ request: MacroAmountRequest, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> OpenAmount? {
        guard request.meal == nil else { throw .invalidRequest("A saved meal's food isn't put right from the meal") }
        return try open(request, records, moment)
    }

    /// The numbers of the food on the amount sheet, for as much of it as the sheet has. Nil for one that's in no catalog.
    private static func numbers(of open: OpenAmount) -> FoodNumbers? {
        guard let food = open.draft.food, let unit = open.draft.amount.unit else { return nil }
        return FoodNumbers(food: food, count: open.draft.amount.count ?? 0, unit: unit)
    }

    private func editor(
        _ numbers: FoodNumbers, copy: String? = nil, typed: MacroFoodTyped? = nil, _ records: MacroRecords
    ) throws(MacroCoreError) -> MacroFoodEditor {
        let typed = typed ?? MacroFoodTyped(opening: numbers)
        let number = try Self.reader(typed.mark)
        let (food, fields) = (numbers.food, typed.fields)
        let refused = numbers.refused(fields, number: number)
        return MacroFoodEditor(
            copy: copy ?? Self.copy(of: food.id, records.ownRecords), typed: typed, short: FoodLabel.short(food.name),
            marker: FoodMarker.of(typed.name), per: numbers.per, own: CustomFoodRecord.recordID(fromFoodID: food.id) != nil,
            catalog: records.own.isCorrected(food.id) ? search.catalogFood(food.id)?.source.rawValue : nil,
            refused: MacroFoodField.allCases.filter { refused.contains($0.field) }.map(\.rawValue),
            tooMuch: numbers.tooMuch(fields, number: number) != nil, canSave: numbers.corrected(fields, number: number) != nil)
    }

    /// Reads a number typed with `mark`. Nil for what isn't one, and for more than anybody eats.
    private static func reader(_ mark: String) throws(MacroCoreError) -> (String) -> Double? {
        let mark = try decimalMark(mark)
        return { typedNumber($0, mark: mark) }
    }

    /// A food and the record its numbers are from, by when that was written: the catalog's have none.
    private static func copy(of food: String, _ own: OwnRecords) -> String {
        "\(food)-\(own.stamp(of: food).map { "\($0.wholeMilliseconds)" } ?? "catalog")"
    }

    // MARK: Saving them

    private func saveFood(_ request: MacroFoodSave, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroFoodSaved {
        guard let open = try openForNumbers(request.amount, records, moment), let numbers = Self.numbers(of: open) else {
            return try changedSince(request, moment)
        }
        let food = numbers.food
        // As the store has them, and not as they're held: numbers nobody here has read aren't written over.
        let stored = OwnRecords(foods: try all(CustomFoodRecord.self), corrections: try all(FoodCorrection.self), favorites: [])
        guard request.copy == Self.copy(of: food.id, stored), open.isAsSent else { return try changedSince(request, moment) }

        func answer(_ kind: MacroFoodSavedKind, using food: Food? = nil) -> MacroFoodSaved {
            var open = open
            if let food { open.draft.use(food) }
            return MacroFoodSaved(
                kind: kind.rawValue, amount: shown(open, request.amount, self.records ?? records, moment), status: status(moment))
        }
        guard let typed = request.typed else {
            let corrections = stored.corrections.filter { $0.food.id == food.id }
            guard !corrections.isEmpty else { return answer(.unchanged) }
            // Without the catalog's, taking the person's away would take the food away.
            guard let catalogs = search.catalogFood(food.id) else { return answer(.notSaved) }
            try delete(FoodCorrection.self, ids: corrections.map(\.id), moment)
            return answer(.saved, using: catalogs)
        }
        // Read first, so that a mark that isn't one is refused whatever else was typed.
        let number = try Self.reader(typed.mark)
        // As they opened they're rounded for typing, and nothing the person said.
        guard typed.withPoints != MacroFoodTyped(opening: numbers) else { return answer(.unchanged) }
        guard let edited = numbers.corrected(typed.fields, number: number) else { return answer(.notSaved) }
        let written: RecordOutcome?
        switch FoodSave(edited, at: moment.now) {
        case .own(var record):
            record.updatedAt = try later(than: CustomFoodRecord.self, id: record.id, moment.now)
            written = try save([record], moment)[record.id]
        case .correction(var correction):
            correction.updatedAt = try later(than: FoodCorrection.self, id: correction.id, moment.now)
            written = try save([correction], moment)[correction.id]
        }
        return written == .written ? answer(.saved, using: edited) : answer(.notSaved)
    }

    /// The answer to a save on a food that has changed since its numbers were opened. Where it says what was typed already, an answer was
    /// lost, and it's saved. Else it's too late, with the food as it is now.
    private func changedSince(_ request: MacroFoodSave, _ moment: Moment) throws(MacroCoreError) -> MacroFoodSaved {
        // Before the store is read again: a mark that isn't one is refused, and nothing says then that the revision has moved.
        let number = try Self.reader(request.typed?.mark ?? ".")
        // The store can have what this handle hasn't read.
        stale = true
        let records = try records(at: moment)
        guard let open = try openForNumbers(request.amount, records, moment) else {
            return MacroFoodSaved(kind: MacroFoodSavedKind.tooLate.rawValue, status: status(moment))
        }
        var saved = MacroFoodSaved(
            kind: MacroFoodSavedKind.tooLate.rawValue, amount: shown(open, request.amount, records, moment), status: status(moment))
        guard let numbers = Self.numbers(of: open) else { return saved }
        let saysSo: Bool
        if let typed = request.typed {
            // An amount the food hasn't got any more was in calories, before it was put at none: its numbers were for 100 g, or a serving.
            let typedFor = open.isAsSent ? numbers : FoodNumbers(food: numbers.food, count: 0, unit: numbers.unit)
            saysSo = typedFor.corrected(typed.fields, number: number) == numbers.food
        } else {
            saysSo = !records.own.isCorrected(numbers.food.id)
        }
        if saysSo { saved.kind = MacroFoodSavedKind.saved.rawValue } else { saved.editor = try editor(numbers, records) }
        return saved
    }
}

extension MacroFoodSaved: MacroAnswer {
    var wrote: Bool { kind == MacroFoodSavedKind.saved.rawValue }

    func again(with status: MacroAppStatus) -> MacroFoodSaved {
        var saved = self
        saved.status = status
        return saved
    }
}

extension MacroFoodField {
    var field: WritableKeyPath<FoodNumbers.Fields, String> & Sendable {
        switch self {
        case .kcal: \.kcal
        case .protein: \.protein
        case .carbs: \.carbs
        case .fat: \.fat
        }
    }
}

extension MacroFoodTyped {
    /// What the fields open with, written with a point, and a thousand without a comma, as `plain` writes them.
    init(opening numbers: FoodNumbers) {
        let fields = numbers.opened { value, digits in
            value.formatted(.number.precision(.fractionLength(0...digits)).locale(MacroApp.plain))
        }
        self.init(
            name: fields.name, brand: fields.brand, kcal: fields.kcal, protein: fields.protein, carbs: fields.carbs, fat: fields.fat, mark: ".")
    }

    var fields: FoodNumbers.Fields { FoodNumbers.Fields(name: name, brand: brand, kcal: kcal, protein: protein, carbs: carbs, fat: fat) }

    /// The same with a point for the mark, as the fields open.
    var withPoints: MacroFoodTyped {
        func point(_ text: String) -> String { text.replacingOccurrences(of: mark, with: ".") }
        return MacroFoodTyped(
            name: name, brand: brand, kcal: point(kcal), protein: point(protein), carbs: point(carbs), fat: point(fat), mark: ".")
    }
}
