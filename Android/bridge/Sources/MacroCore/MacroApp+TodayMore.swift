import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// What Today has besides its numbers: what's waiting, the Weight tile and whether the day's logging is done, and the weigh-in the tile
// opens. When each is there and what it says are NutritionEngine's (`UpNext`, `WhatFits`, `WeightGlance`, `DayStateEdit`, `WeighInForm`);
// here are the records they're given, a weight's rounding, and what's written.

extension MacroApp {
    // MARK: - Today

    /// What's waiting on Today and what's under it (a `MacroTodayMoreRequest`), as `BridgeJSON` of a `MacroTodayMore`. It changes with the
    /// clock as well, so Kotlin asks each minute while Today is shown.
    public func todayMoreJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroTodayMoreRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        return BridgeJSON.string(
            MacroTodayMore(
                revision: status(moment).revision, upNext: upNext(records, analysed.analysis, Self.isHidden(request.hidden, moment), moment),
                weight: MacroWeightTile(records, analysed.analysis, moment), dayState: records.dayState(of: moment.today, moment),
                shape: MacroShapeRow(board(records, analysed.analysis, moment))))
    }

    /// Logs the foods of a What fits row (a `MacroFitsRequest`) at their usual amounts, now, with one Undo, and says so as `BridgeJSON` of a
    /// `MacroReceipt`. It's what the row said, whatever fits by now. One that was never offered, or too long ago to know, is "tooLate".
    public func logFitsJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFitsRequest = try Self.decode(requestJSON)
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            guard let option = fitsOffers[request.id] else { return tooLate(moment) }
            // A second apart, so they keep their order.
            let foods = option.items.enumerated().map { place, food in
                LogAgain.copy(food, to: moment.now.addingTimeInterval(Double(place)), calendar: moment.calendar)
            }
            return try log(foods, as: .foods, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Marks a day, or takes its mark back (a `MacroDayStateRequest`), and answers with `BridgeJSON` of a `MacroReceipt`: "saved", which has
    /// nothing to say and no Undo, or "nothing" when the day is marked so already. When it throws, the mark may be in, with one from another
    /// device still beside it: send the same to finish.
    public func markDayJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroDayStateRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        var state: DayState?
        if let asked = request.state {
            state = DayState(rawValue: asked)
            guard state != nil else { throw .invalidRequest("A day can't be marked '\(asked)'") }
        }
        let stored = try records(at: moment).dayStatus
        guard let change = DayStateEdit.change(to: state, on: day, today: moment.today, now: moment.now, stored: stored) else {
            throw .invalidRequest("A day to come can't be marked")
        }
        guard stored.filter({ $0.day == day }).map(\.state) != [state].compactMap(\.self) else { return BridgeJSON.string(nothing(moment)) }
        if let mark = change.save {
            guard try save([mark], moment)[mark.id] == .written else { return BridgeJSON.string(notSaved([], moment)) }
        }
        // After it, and never the one just saved, which has the id of the first.
        try delete(DayStatus.self, ids: change.delete.filter { $0 != change.save?.id }, moment)
        return BridgeJSON.string(receipt(.saved, [], moment))
    }

    private func upNext(
        _ records: MacroRecords, _ analysis: MacroAnalysis?, _ isHidden: (String) -> Bool, _ moment: Moment
    ) -> [MacroUpNextItem] {
        // The log is gone through once for the eight weeks, and only when they're asked for, which is from five on.
        lazy var days = Dictionary(grouping: records.entries(on: moment.today.adding(days: -WhatFits.historyDays)...moment.today), by: \.day)
        let fits = WhatFits.tonight(
            ranking(records, moment).logAgain.map(\.template), targets: analysis?.targets, today: moment.today, foods: { days[$0] ?? [] },
            doses: records.supplementLogs.filter { $0.day == moment.today }, now: moment.now, calendar: moment.calendar)
        let items = UpNext.items(
            overLimit: analysis?.micros.flagged.filter { $0.overUpper && !isHidden($0.nutrient.key) } ?? [],
            weekCheckIn: Self.weekCheckIn(records, analysis), decision: analysis?.decision, goalsChange: analysis?.goalsChange,
            asksHowItFelt: analysis?.asksHowItFelt ?? false, actions: analysis?.actions ?? [], planMeals: [], whatFits: fits, now: moment.now,
            offers: { MacroUpNextKind($0) != nil })
        return items.compactMap { row($0, records, analysis, moment) }
    }

    /// The week's check-in, once the store has it as it's shown. One that waits to be saved, for a start's first targets, is made from
    /// numbers those take the place of, and the one that's saved then has its id: Got it would put away numbers nobody has seen.
    private static func weekCheckIn(_ records: MacroRecords, _ analysis: MacroAnalysis?) -> WeekCheckIn? {
        if case .targets(let checkIn, _) = analysis?.weekCheckIn, !records.checkIns.contains(checkIn) { return nil }
        return analysis?.weekCheckIn
    }

    private func row(_ item: UpNext.Item, _ records: MacroRecords, _ analysis: MacroAnalysis?, _ moment: Moment) -> MacroUpNextItem? {
        guard let kind = MacroUpNextKind(item) else { return nil }
        func row(_ actions: MacroUpNextAction..., title: String? = nil, detail: String? = nil) -> MacroUpNextItem {
            MacroUpNextItem(
                id: item.id, kind: kind.rawValue, actions: actions.map(\.rawValue), title: title, detail: detail, foods: [], onTarget: false)
        }
        var made: MacroUpNextItem
        switch item {
        case .overLimit(let reading):
            made = row(.putAway)
            made.overLimit = MacroOverLimit(
                key: reading.nutrient.key, label: reading.nutrient.label, source: reading.overLimitSource,
                upper: reading.upper.map { MacroQuantity($0, reading.nutrient.unit) })
        case .planCheck(let plan):
            made = row(.review, detail: plan.headline)
        case .decision(let decision):
            made =
                switch DecisionOffer(decision) {
                case .keepCutting: row(.keepCutting, title: decision.title, detail: decision.detail)
                case .changeGoal: row(.changeGoal, .notNow, title: decision.title, detail: decision.detail)
                case .seePlan: row(.seePlan, title: decision.title, detail: decision.detail)
                }
            made.of = records.plan?.id.uuidString
        case .goalsChanged(let change):
            made = row(.replan, detail: change.text)
        case .catchUp(let action):
            made = row(.catchUp, title: action.title, detail: action.detail)
            made.day = moment.today.adding(days: -1).iso
        case .plan(let action):
            made = row(.seePlan, title: action.title, detail: action.detail)
        case .whatFits(let option):
            made = row(.log)
            // By its foods as they were logged, so one offered with other amounts is another.
            made.id = fitsOffers.offer(option, as: option.items.map(MacroTile.id).joined(separator: "+"))
            made.foods = option.items.map {
                MacroUpNextFood(title: FoodLabel.title($0.name), short: FoodLabel.short($0.name), fullName: $0.name)
            }
            made.kcal = Int(whole: option.nutrients.kcal)
            made.leaves = Int(whole: option.leaves)
            made.onTarget = option.onTarget
        case .checkIn(let checkIn, let previous):
            let note = CheckInNote(checkIn, previous: previous, today: moment.today)
            let asked = CheckIns.answerable(records.checkIns, asksHowItFelt: analysis?.asksHowItFelt == true, today: moment.today)
            made = row(.gotIt, detail: checkIn.reason)
            made.of = checkIn.id.uuidString
            made.day = note.day.iso
            made.said = note.when.rawValue
            made.kcal = Int(whole: checkIn.kcal)
            made.change = note.change.map { Int(whole: $0) }
            made.questions = asked?.id == checkIn.id ? MacroWeekQuestions(on: checkIn) : nil
        case .protein(let action):
            made = row(.log, title: action.title, detail: action.detail)
        case .connectHealth, .planMeal:
            return nil
        }
        return made
    }

    // MARK: - The weigh-in

    /// The weigh-in's sheet as it opens, after a key, or after − or + (a `MacroWeighInRequest`), as `BridgeJSON` of a `MacroWeighInScreen`.
    public func weighInJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroWeighInRequest = try Self.decode(requestJSON)
        let records = try records(at: moment)
        let unit = records.weightUnit
        let start = try Self.start(request.day, records, moment)
        var value = request.text.map(Self.typed) ?? start.value
        if request.nudge != 0 { value = WeighInForm.nudged(value, by: Double(request.nudge), in: unit) }
        // A step is of what's shown, so what it comes to is rounded as it is: 82.4 and 0.1 down from it, and not 82.30000000000001.
        let text = request.text != nil && request.nudge == 0 ? nil : value.map { rounded($0, decimals: 0...1) } ?? ""
        let date = request.dateMillis.map { Date(wholeMilliseconds: $0) } ?? start.date
        let later = date > moment.now
        let isAWeight = WeighInForm.kg(text.map(Self.typed) ?? value, in: unit) != nil
        let isEmpty = (text ?? request.text ?? "").allSatisfy(\.isWhitespace)
        return BridgeJSON.string(
            MacroWeighInScreen(
                text: text, unit: unit.symbol, dateMillis: date.wholeMilliseconds,
                canSave: !later && isAWeight, later: later, refused: !isAWeight && !isEmpty,
                recent: records.weighIns.suffix(WeighInForm.recent).reversed().map { MacroWeighInRow($0, in: unit) }))
    }

    /// Saves the weigh-in, or ignores, uses again or deletes one that's kept (a `MacroWeighInSave`), and says so as `BridgeJSON` of a
    /// `MacroReceipt`. "weighedIn" has the weight; the rest are "saved", which their row shows. None has an Undo, as on iOS: each can be
    /// done to it again. It's "notSaved" without a weight a person could have, or for a time to come.
    public func saveWeighInJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroWeighInSave = try Self.decode(requestJSON)
        guard let kind = MacroWeighInKind(rawValue: request.kind) else { throw .invalidRequest("There's no '\(request.kind)' for a weigh-in") }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            switch kind {
            case .save: try weighIn(request, records, moment)
            case .ignore, .use, .delete: try change(Self.recordID(request.id), kind, records, moment)
            }
        }
        return BridgeJSON.string(receipt)
    }

    private func weighIn(_ request: MacroWeighInSave, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let id = try Self.recordID(request.record)
        // Not the person's as it is now: "80.4" typed as kilograms would be kept as pounds.
        guard let unit = WeightUnit.allCases.first(where: { $0.symbol == request.unit }) else {
            throw .invalidRequest("A weight is in kg or lb, not '\(request.unit ?? "missing")'")
        }
        let atOpening = try Self.start(request.day, records, moment).date
        let date = request.dateMillis.map { Date(wholeMilliseconds: $0) } ?? atOpening
        guard let kg = WeighInForm.kg(request.text.flatMap(Self.typed), in: unit),
            var weighIn = WeighInForm.weighIn(kg: kg, at: date, now: moment.now)
        else { return notSaved([], moment) }
        weighIn.id = id
        weighIn.updatedAt = try later(than: WeighIn.self, id: id, moment.now)
        guard try save([weighIn], moment)[id] == .written else { return notSaved([], moment) }
        // The line on screen gives way to this one, which has no Undo.
        var receipt = receipt(.weighedIn, [], moment)
        receipt.weight = MacroWeight(kg, in: unit)
        return receipt
    }

    /// Ignores, uses again or deletes the weigh-in with this id.
    private func change(_ id: UUID, _ kind: MacroWeighInKind, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let found = records.weighIns.first { $0.id == id }
        if kind == .delete {
            guard let found else { return nothing(moment) }
            if WeighInForm.canDelete(found) {
                try delete(WeighIn.self, ids: [id], moment)
                return receipt(.saved, [], moment)
            }
        }
        guard let found else { return tooLate(moment) }
        let ignored = kind != .use
        guard found.excluded != ignored else { return nothing(moment) }
        // Past the store's copy, which can be from a clock ahead of this one.
        let changed = WeighInForm.excluding(ignored, found, at: try later(than: WeighIn.self, id: id, moment.now))
        guard try save([changed], moment)[id] == .written else { return notSaved([], moment) }
        return receipt(.saved, [], moment)
    }

    /// The last weight kept, in the person's unit, and when a weigh-in for the day would be.
    private static func start(_ day: String?, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> (value: Double?, date: Date) {
        WeighInForm.start(
            records.weighIns, in: records.weightUnit, day: try Self.day(day, moment), today: moment.today, now: moment.now,
            calendar: moment.calendar)
    }

    /// The number typed, as iOS reads it: "82.5", "82,5" or "82 ½", in any script's digits. An amount's thousands are read by the phone's
    /// marks (`TypedNumber`) and a weight has none: "1,000" is nobody's, whichever way it's read.
    private static func typed(_ text: String) -> Double? { FoodUnits.parseCount(text) }

    private static func recordID(_ id: String?) throws(MacroCoreError) -> UUID {
        guard let id = id.flatMap(UUID.init(uuidString:)) else { throw .invalidRequest("A weigh-in's id is a UUID, not '\(id ?? "missing")'") }
        return id
    }
}

// MARK: - As Kotlin receives them

extension MacroRecords {
    /// The unit the person has for a weight: kilograms while there's no profile to say.
    var weightUnit: WeightUnit { profile?.units.weight ?? .kg }
}

extension MacroUpNextKind {
    /// Nil for what Android has no row for yet.
    init?(_ item: UpNext.Item) {
        switch item {
        case .overLimit: self = .overLimit
        case .planCheck: self = .planCheck
        case .decision: self = .decision
        case .goalsChanged: self = .goalsChanged
        case .catchUp: self = .catchUp
        case .plan: self = .plan
        case .whatFits: self = .whatFits
        case .checkIn: self = .checkIn
        case .protein: self = .protein
        case .connectHealth, .planMeal: return nil
        }
    }
}

extension MacroWeight {
    /// As it's shown: to one decimal, and none on a whole one.
    init(_ kg: Double, in unit: WeightUnit) {
        self.init(text: rounded(unit.fromKilograms(kg), decimals: 0...1), unit: unit.symbol)
    }
}

extension MacroWeightTile {
    /// Nil when Today hasn't got the tile.
    fileprivate init?(_ records: MacroRecords, _ analysis: MacroAnalysis?, _ moment: MacroApp.Moment) {
        let unit = records.weightUnit
        let glance = WeightGlance(records.weighIns, today: moment.today, weeklyChange: analysis?.weeklyChange)
        guard glance.isShown(mode: analysis?.targets.mode) else { return nil }
        switch glance {
        case .weighIn(let last):
            self.init(
                kind: MacroWeightTileKind.weighIn.rawValue, weight: last.map { MacroWeight($0.kg, in: unit) },
                day: last.map { MacroRelativeDay(day: $0.day.iso, said: RelativeDay($0.day, today: moment.today).rawValue) })
        case .weighed(let reading, let weekly):
            let pace = weekly == nil ? nil : analysis?.pace
            self.init(
                kind: MacroWeightTileKind.weighed.rawValue, weight: MacroWeight(reading.kg, in: unit),
                weekly: weekly.map { MacroWeight(weekly: $0, in: unit) }, verdict: pace?.rawValue, pace: pace?.asEnding,
                paceShort: pace?.asWord)
        }
    }
}

extension MacroWeighInRow {
    fileprivate init(_ weighIn: WeighIn, in unit: WeightUnit) {
        let canDelete = WeighInForm.canDelete(weighIn)
        self.init(
            id: weighIn.id.uuidString, day: weighIn.day.iso, weight: MacroWeight(weighIn.kg, in: unit), health: !canDelete,
            ignored: weighIn.excluded, canDelete: canDelete)
    }
}

extension MacroRecords {
    /// How complete today or a day gone by is said to be, and what it can be marked. Nil for one that isn't asked (`DayStateEdit.asks`).
    func dayState(of day: Day, _ moment: MacroApp.Moment) -> MacroDayState? {
        let state = dayStatus.first { $0.day == day }?.state
        let hasEntries = !entries(on: day).isEmpty
        guard DayStateEdit.asks(about: day, today: moment.today, hasEntries: hasEntries, state: state) else { return nil }
        return MacroDayState(
            day: day.iso, chosen: state?.rawValue,
            choices: DayStateEdit.choices(hasEntries: hasEntries).map { MacroChoice(id: $0.rawValue, label: $0.label) })
    }
}
