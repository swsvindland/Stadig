import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

// How much of a food: one to log, or one that's logged and is changed. And calories typed in, for food that isn't worth finding. What a
// key does and what an amount comes to are FoodDatabase's and FoodLogging's (`AmountEntry`, `AmountDraft`, `AmountChoices`, `QuickAdd`);
// here are the food it's of, the state Kotlin holds between two keys, and what's written.

extension MacroApp {
    /// Numbers go to Kotlin with a point, and into the store too, whatever the process has for its locale.
    static let plain = Locale(identifier: "en_US_POSIX")

    /// The most a number typed can be, as on iOS (`FoodUnits.parseCount`): nobody eats a million of anything.
    private static let mostTyped = 1_000_000.0

    // MARK: - Calls

    /// A food's amount as its sheet opens, or after a key (a `MacroAmountRequest`), as `BridgeJSON` of a `MacroAmountScreen`.
    public func amountJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroAmountRequest = try Self.decode(requestJSON)
        let records = try records(at: moment)
        guard var open = try open(request, records, moment) else { return BridgeJSON.string(MacroAmountScreen(letGo: false)) }
        // A key on an amount that's gone was for what isn't on screen any more.
        if let key = request.key, open.isAsSent { try open.draft.press(key) }
        return BridgeJSON.string(MacroAmountScreen(amount: shown(open, request, records, moment), letGo: !open.isAsSent))
    }

    /// An amount as its sheet shows it, for a key and for new numbers of its food alike.
    func shown(_ open: OpenAmount, _ request: MacroAmountRequest, _ records: MacroRecords, _ moment: Moment) -> MacroAmount {
        let copy = open.draft.entry.map { openedFoods.offer($0, as: Self.copyID($0, in: request.meal)) }
        var amount = MacroAmount(
            open.draft, copy: copy ?? Self.numbersID(open.draft.food, records.ownRecords), records.own, locale: Self.plain)
        amount.nutrients = nutrients(of: open.draft, records.profile, moment)
        if copy != nil { amount.state.sheet = (open.isAsSent ? request.state?.sheet : nil) ?? UUID().uuidString }
        if request.meal != nil {
            amount.timeMillis = nil
            amount.canEdit = false
        }
        return amount
    }

    /// Saves an amount, a time or both, or logs the food (a `MacroAmountSave`), and says so as `BridgeJSON` of a `MacroReceipt`: "saved",
    /// which has nothing to say and no Undo, or "logged". It's "tooLate" when the food has gone, or when anything but this sheet has
    /// changed it since the sheet opened, and "notSaved" without an amount. A food to log is "tooLate" at other numbers than the sheet
    /// showed: asked for again it has them, at the amount that was set.
    public func saveAmountJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroAmountSave = try Self.decode(requestJSON)
        guard request.request.meal == nil else { throw .invalidRequest("A saved meal's food is changed with the meal") }
        let day = try Self.day(request.day, moment)
        let picked = request.toMillis.map { Date(wholeMilliseconds: $0) }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard let open = try open(request.request, records, moment), open.isAsSent else { return tooLate(moment) }
            let draft = open.draft
            if let entry = draft.entry {
                // The store keeps whole milliseconds, so the time that was on the page is its own, and only another moves its day.
                guard let edited = draft.edited(at: picked ?? entry.date, now: moment.now, locale: Self.plain) else {
                    return notSaved([entry.name], moment)
                }
                return try update([edited], as: .saved, silently: true, sheet: request.request.state?.sheet, moment)
            }
            guard let record = request.record, let source = request.source.flatMap(EntrySource.init(rawValue:)) else {
                throw .invalidRequest("A food to log needs its record's id and a source")
            }
            if let state = request.request.state, state.copy != Self.numbersID(draft.food, records.ownRecords) { return tooLate(moment) }
            guard let food = draft.food, let unit = draft.amount.unit, let count = draft.amount.count else {
                return notSaved(draft.food.map { [$0.name] } ?? [], moment)
            }
            let date = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
            let entry = FoodEntries.entry(for: food, count: count, unit: unit, source: source, date: date)
            var receipt = try log(entry, record: record, records, moment)
            if source == .barcode, receipt.kind == MacroReceiptKind.logged.rawValue {
                receipt.dayLeft = left(on: day, moment)
                receipt.status = status(moment)
            }
            return receipt
        }
        return BridgeJSON.string(receipt)
    }

    /// The calories left of a day as the line over the logger's search has them. Nil without a target, and when it can't be worked out: the
    /// food has been logged by then, and that's what has to be said.
    private func left(on day: Day, _ moment: Moment) -> Int? {
        guard let (records, analysed) = try? analysed(at: moment) else { return nil }
        let line = TypingSummary(
            targets: records.targets(on: day, analysed.analysis, moment), counted: records.intake(on: day, moment).counted, adding: nil)
        return line.reading == .left ? line.now : nil
    }

    /// What a quick add comes to as it's typed (a `MacroQuickAdd`), as `BridgeJSON` of a `MacroQuickAddScreen`.
    public func quickAddJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let entry = try Self.entry(try Self.decode(requestJSON), moment)
        return BridgeJSON.string(
            MacroQuickAddScreen(
                kcal: Int(whole: entry.nutrients.kcal), canAdd: QuickAdd.canAdd(entry.nutrients), day: MacroRelativeDay(of: entry.date, moment)))
    }

    /// Logs a quick add (a `MacroQuickAddSave`), and says so as `BridgeJSON` of a `MacroReceipt`. It's "notSaved" with nothing to add.
    public func saveQuickAddJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroQuickAddSave = try Self.decode(requestJSON)
        let entry = try Self.entry(request.typed, moment)
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard QuickAdd.canAdd(entry.nutrients) else { return notSaved([entry.name], moment) }
            return try log(entry, record: request.record, records, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// What the amount has of vitamins and minerals, against the day's targets as they were last worked out. At no amount too, as on iOS:
    /// the list stays as the last digit is deleted.
    private func nutrients(of draft: AmountDraft, _ profile: SharedProfile?, _ moment: Moment) -> MacroPortionNutrients? {
        guard let food = draft.food, let amount = draft.foldAmount else { return nil }
        return MacroPortionNutrients(
            PortionNutrients(
                food, count: amount.count, unit: amount.unit, sex: profile?.sex, age: profile?.age(on: moment.today),
                kcal: PortionNutrients.kcal(analysed?.analysis)))
    }

    // MARK: - The amount a request is of

    struct OpenAmount {
        var draft: AmountDraft
        /// Whether it's the amount that was sent. One set on a food that's been changed since, or in a unit it hasn't got any more, is
        /// lost, and this is the food as it opens.
        var isAsSent: Bool
    }

    /// The amount a request is of, which the screen is made from and a save stores, so that the two can't differ. Nil when its food has
    /// gone.
    func open(_ request: MacroAmountRequest, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> OpenAmount? {
        switch (request.entry, request.food) {
        case (let id?, nil):
            guard let stored = try food(id, in: request.meal, records) else { return nil }
            if let state = request.state, let copy = opened(stored, in: request.meal, as: state),
                let draft = AmountDraft(state, entry: copy, food: copy.foodID.flatMap { search.food($0, own: records.own) })
            {
                return OpenAmount(draft: draft, isAsSent: true)
            }
            let draft = AmountDraft(editing: stored, food: stored.foodID.flatMap { search.food($0, own: records.own) })
            return OpenAmount(draft: draft, isAsSent: request.state == nil)
        case (nil, let id?) where request.meal == nil:
            guard let food = search.food(id, own: records.own) else { return nil }
            if let state = request.state, let draft = AmountDraft(state, entry: nil, food: food) { return OpenAmount(draft: draft, isAsSent: true) }
            search.follow(records.foodLog.eaten, own: records.own, now: moment.now)
            let draft = AmountDraft(adding: food, last: search.personal.first { $0.food.id == id })
            return OpenAmount(draft: draft, isAsSent: request.state == nil)
        default: throw .invalidRequest("An amount is of a food that's logged or of one to log")
        }
    }

    /// A food that's logged, or one of a saved meal, at the person's numbers as the meal's page has it.
    private func food(_ id: String, in meal: String?, _ records: MacroRecords) throws(MacroCoreError) -> FoodEntry? {
        let ids = try Self.ids([id])
        guard let meal else { return records.entries(ids).first }
        return try storedMeal(meal).flatMap { records.own.asLogged($0).foods.first { ids.contains($0.id) } }
    }

    /// What names a food as it is now, in the log or in a saved meal, where a food keeps the id and the stamp it was logged with.
    static func copyID(_ food: FoodEntry, in meal: String?) -> String { MacroTile.id(food) + (meal.map { "/\($0)" } ?? "") }

    /// What names the numbers that a food to log has now. Nil for the catalog's.
    private static func numbersID(_ food: Food?, _ own: OwnRecords) -> String? {
        food.flatMap { food in own.stamp(of: food.id).map { "\(food.id)-\($0.wholeMilliseconds)" } }
    }

    /// The logged food as it was when its sheet opened, which is what the amount was set on: twice what was logged is twice that, also when
    /// it's saved again after an answer that was lost. On iOS the sheet holds the food itself. Nil when anything but this sheet has changed
    /// it since, moved it, say, which a save would take back, and when this process never had the one before.
    private func opened(_ stored: FoodEntry, in meal: String?, as state: MacroAmountState) -> FoodEntry? {
        guard let copy = state.copy else { return nil }
        let now = Self.copyID(stored, in: meal)
        if now == copy {
            // The iPhone sets an amount in a saved meal without another stamp for the food.
            if let before = openedFoods[copy], before != stored { return nil }
            // A Save can be the first this process hears of the sheet, and the one after it is of the same food.
            _ = openedFoods.offer(stored, as: copy)
            return stored
        }
        guard let sheet = state.sheet, sheetSaves[now] == sheet else { return nil }
        return openedFoods[copy]
    }

    // MARK: - Quick add

    /// The phone's decimal mark, as it's sent beside what's typed.
    static func decimalMark(_ text: String) throws(MacroCoreError) -> Character {
        guard let mark = text.first, text.count == 1 else { throw .invalidRequest("A decimal mark is one character") }
        return mark
    }

    /// A number typed in a field, by the phone's own mark. Nil for what isn't one, and for more than anybody eats.
    static func typedNumber(_ text: String, mark: Character) -> Double? {
        // What isn't in digits alone may be a fraction, "1½", which iOS reads in these fields too.
        let value = TypedNumber.amount(text, decimalMark: mark) ?? FoodUnits.parseCount(text)
        return value.flatMap { $0 <= mostTyped ? $0 : nil }
    }

    /// What the fields come to, on the day and at the time it would be logged at.
    private static func entry(_ typed: MacroQuickAdd, _ moment: Moment) throws(MacroCoreError) -> FoodEntry {
        let mark = try decimalMark(typed.mark)
        func number(_ text: String) -> Double { typedNumber(text, mark: mark) ?? 0 }
        let nutrients = QuickAdd.nutrients(
            kcal: number(typed.kcal), protein: number(typed.protein), carbs: number(typed.carbs), fat: number(typed.fat))
        let date = LogTime.date(
            picked: typed.toMillis.map { Date(wholeMilliseconds: $0) }, day: try day(typed.day, moment), today: moment.today, now: moment.now,
            calendar: moment.calendar)
        return QuickAdd.entry(name: typed.name, nutrients: nutrients, date: date)
    }
}

// MARK: - The state that crosses

extension AmountDraft {
    /// An amount as it stood, or nil when it can't be of this food: it's in a unit the food hasn't got, or the catalog has come or gone.
    fileprivate init?(_ state: MacroAmountState, entry: FoodEntry?, food: Food?) {
        let unit = food.flatMap { food in FoodUnits.units(for: food).first { $0.id == state.unit } }
        guard unit?.id == state.unit, (unit == nil) == (food == nil) else { return nil }
        self.init(
            entry: entry, food: food,
            amount: AmountEntry(text: state.text, unit: unit, isSelected: state.selected, isTyped: state.typed, base: state.base),
            original: (state.openedUnit, state.openedCount))
    }

    fileprivate mutating func press(_ key: MacroAmountKey) throws(MacroCoreError) {
        switch MacroAmountKeyKind(rawValue: key.kind) {
        case .digit:
            guard let digit = key.value.flatMap(Int.init), (0...9).contains(digit) else {
                throw .invalidRequest("A digit is 0 to 9")
            }
            amount.press(.digit(digit))
        case .fraction:
            guard let glyph = key.value, glyph.count == 1, AmountEntry.fractions.isSuperset(of: glyph) else {
                throw .invalidRequest("Not a fraction of the keypad's")
            }
            if takesFractions { amount.press(.fraction(glyph)) }
        case .point: amount.press(.point)
        case .delete: amount.press(.delete)
        case .less: amount.nudge(up: false)
        case .more: amount.nudge(up: true)
        case .choose:
            guard let value = key.number, value > 0 else { throw .invalidRequest("A choice is an amount") }
            amount.choose(value)
        case .ruler:
            guard let place = key.number else { throw .invalidRequest("A place on the ruler is a number") }
            if let ruler { amount.choose(FoodUnits.snapped(place, to: ruler.step)) }
        case .unit:
            guard let unit = units.first(where: { $0.id == key.value }) else { throw .invalidRequest("Not a unit of the food's") }
            amount.change(to: unit)
        case nil: throw .invalidRequest("There's no '\(key.kind)' key on an amount")
        }
    }

    fileprivate var takesFractions: Bool { !(amount.unit?.isFine ?? false) }
}

// MARK: - As Kotlin receives them

extension MacroAmount {
    /// `copy` is what names the logged food as it was when the sheet opened.
    fileprivate init(_ draft: AmountDraft, copy: String?, _ own: OwnFoods, locale: Locale) {
        let amount = draft.amount
        let count = amount.count
        let name = draft.food?.name ?? draft.entry?.name ?? ""
        let values: [(value: Double, text: String, unit: String?)]
        if let unit = amount.unit {
            values = AmountChoices.quick(base: amount.base, unit: unit).map { value in
                let words = AmountChoices.words(value, unit: unit, locale: locale)
                return (value, words.number, words.unit)
            }
        } else {
            values = AmountChoices.multipliers.map { ($0, AmountChoices.number($0, locale: locale), nil) }
        }
        let nutrients = draft.nutrients
        self.init(
            state: MacroAmountState(
                text: amount.text, unit: amount.unit?.id, selected: amount.isSelected, typed: amount.isTyped, base: amount.base,
                openedUnit: draft.original?.unitID, openedCount: draft.original?.count ?? 1, copy: copy),
            name: name, brand: draft.food == nil ? draft.entry?.brand : draft.food?.brandToShow, marker: FoodMarker.of(name),
            source: draft.food?.source.rawValue, corrected: draft.food.map { own.isCorrected($0.id) } ?? false,
            favorite: draft.entry == nil ? draft.food.map { own.favorites.contains($0.id) } : nil, shown: amount.display(locale: locale),
            unitLabel: amount.unit?.label,
            times: amount.unit == nil ? draft.entry?.amountLabel : nil,
            units: draft.units.count > 1 ? draft.units.map { MacroChoice(id: $0.id, label: $0.label) } : [], unit: amount.unit?.id,
            choices: values.map { choice in
                MacroAmountChoice(
                    value: choice.value, text: choice.text, unit: choice.unit, chosen: count.map { abs($0 - choice.value) < 0.001 } ?? false)
            },
            ruler: amount.unit.flatMap { unit in
                draft.ruler.map { ruler in
                    MacroAmountRuler(
                        value: count ?? 0, most: ruler.most, step: ruler.step, text: FoodUnits.format(count ?? 0, unit),
                        unit: FoodUnits.unitLabel(count: count ?? 0, unit: unit))
                }
            },
            kcal: Int(whole: nutrients.kcal), protein: Int(whole: nutrients.protein), carbs: Int(whole: nutrients.carbs),
            fat: Int(whole: nutrients.fat), canSave: count != nil, canEdit: amount.unit != nil, fractions: draft.takesFractions,
            changed: draft.amountChanged,
            timeMillis: draft.entry?.date.wholeMilliseconds)
    }
}
