import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// Foods picked out on the Log tab and taken somewhere else. Where each one lands is NutritionEngine's (`FoodMove`, `Placing`); here are
// the foods as the store has them, the one write it all is, and what takes it back.

extension MacroApp {
    /// Moves or copies foods (a `MacroPlaceRequest`), and says where to as `BridgeJSON` of a `MacroReceipt`: "moved" or "copied", which
    /// count the foods picked out and not their copies, or "tooLate" when every one of them has been deleted. A move to several days is one
    /// write, so that either all of it is in or nothing has moved.
    public func placeFoodsJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroPlaceRequest = try Self.decode(requestJSON)
        guard let intent = FoodMove.Intent(rawValue: request.intent) else { throw .invalidRequest("Foods aren't taken to '\(request.intent)'") }
        let place = try FoodPlace(request)
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            let foods = try stored(records.entries(try Self.ids(request.ids)))
            guard !foods.isEmpty else { return tooLate(moment) }
            // What's moved can end the last fast or, moved away from it, set it running again. A copy is food that's logged.
            let fast = intent == .move ? records.fasts.last.map { records.run(of: $0, at: moment.now) } : records.runningFast(at: moment.now)
            var receipt = try save(place.move(foods, intent, moment), of: foods, as: intent == .move ? .moved : .copied, moment)
            if receipt.wrote { receipt.fast = change(since: fast, moment) }
            let there = intent == .move && receipt.said == .copied ? place.ofTheCopies : place
            if receipt.wrote { there.say(in: &receipt, moment) }
            return receipt
        }
        return BridgeJSON.string(receipt)
    }

    /// The foods as the store has them, in date order, and at one moment in the order they're held, which is the page's. Not as they're held:
    /// a food the store has a later copy of would be passed over and stay where it was, with its copies on the other days.
    private func stored(_ held: [FoodEntry]) throws(MacroCoreError) -> [FoodEntry] {
        var foods: [FoodEntry] = []
        for food in held {
            if let food = try get(FoodEntry.self, id: food.id) { foods.append(food) }
        }
        return MacroReading.entries(foods)
    }

    /// Saves a move of `foods`, or copies of them, with one Undo for all of it. The store can pass a food over that has a later copy of its
    /// own, and none of the copies, which are new to it. When it passes over every one of a move's, the copies are what's left to say and to
    /// take back.
    private func save(_ placed: FoodMove, of foods: [FoodEntry], as kind: MacroReceiptKind, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let moved = EntryEdits.edited(placed.moved, over: foods, at: moment.now, calendar: moment.calendar).map { food in
            var food = food
            // An edit that leaves the time alone leaves the day as well, which for a food logged in another time zone is another day than the
            // one it's sent to.
            food.day = Day(food.date, calendar: moment.calendar)
            return food
        }
        // The foods in their order, and in it again for each day.
        let all = moved + (try newEntries(placed.copies, moment))
        let stored = try store(all, moment)
        guard !stored.isEmpty else { return notSaved(foods.map(\.name), moment) }

        let ids = Set(stored.map(\.id))
        let there = foods.filter { ids.contains($0.id) }
        let left = moved.map(\.id).filter { !ids.contains($0) }.map(\.uuidString)
        let copies = stored.map(\.id).filter { id in !there.contains { $0.id == id } }
        let undo = actions.undoable(there.isEmpty ? .added(copies) : .moved(there, copies: copies))
        var receipt = receipt(
            there.isEmpty ? .copied : kind, stored, unsaved: left.count, name: foods.count == 1 ? foods[0].name : nil, undo: undo, moment)
        receipt.foods = there.isEmpty ? foods.count : there.count
        receipt.left = left.isEmpty ? nil : left
        return receipt
    }

    /// Takes a move back: the foods at the times and on the days they were, and then its copies out. Only those: a food's amount changed since
    /// stays changed. The copies go last, so that nothing's lost when that fails, and the Undo that then threw can be tried again. They go
    /// when the foods themselves have been deleted since, too.
    func takeBack(_ before: [FoodEntry], copies: [UUID], _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let now = records.entries(Set(before.map(\.id)))
        let copies = records.entries(Set(copies)).map(\.id)
        guard !now.isEmpty || !copies.isEmpty else { return tooLate(moment) }
        let back = now.map { food in
            var food = food
            if let was = before.first(where: { $0.id == food.id }) { (food.date, food.day) = (was.date, was.day) }
            return food
        }
        let stored = try store(EntryEdits.restored(back, over: now, at: moment.now, calendar: moment.calendar), moment)
        guard !stored.isEmpty || back.isEmpty else { return notSaved(back.map(\.name), as: .notUndone, moment) }
        try delete(FoodEntry.self, ids: copies, moment)
        return receipt(.undone, stored, unsaved: back.count - stored.count, moment)
    }
}

/// Where a `MacroPlaceRequest` takes foods.
private enum FoodPlace {
    case now
    case time(Date)
    /// At least one, earliest first.
    case days([Day])

    init(_ request: MacroPlaceRequest) throws(MacroCoreError) {
        switch (request.now, request.toMillis, request.days.isEmpty) {
        case (true, nil, true): self = .now
        case (false, let millis?, true): self = .time(Date(wholeMilliseconds: millis))
        case (false, nil, false):
            var days: Set<Day> = []
            for iso in request.days {
                guard let day = Day(iso: iso) else { throw .invalidRequest("Not a day") }
                days.insert(day)
            }
            self = .days(days.sorted())
        default: throw .invalidRequest("Foods go to now, to a time or to days")
        }
    }

    /// Where a move leaves copies: on the days after its first.
    var ofTheCopies: FoodPlace {
        guard case .days(let days) = self else { return self }
        return .days(Array(days.dropFirst()))
    }

    func move(_ foods: [FoodEntry], _ intent: FoodMove.Intent, _ moment: MacroApp.Moment) -> FoodMove {
        switch self {
        case .now: FoodMove(foods, intent, to: .now(moment.now), calendar: moment.calendar)
        case .time(let time): FoodMove(foods, intent, to: .starting(time), calendar: moment.calendar)
        case .days(let days): FoodMove(foods, intent, on: days, calendar: moment.calendar)
        }
    }

    /// "to now", "to today, 9:00", "to tomorrow" or "to 3 days".
    func say(in receipt: inout MacroReceipt, _ moment: MacroApp.Moment) {
        switch self {
        case .now: receipt.toNow = true
        case .time(let time):
            receipt.toDay = MacroRelativeDay(takenTo: Day(time, calendar: moment.calendar), moment)
            receipt.toMillis = time.wholeMilliseconds
        case .days(let days) where days.count == 1: receipt.toDay = MacroRelativeDay(takenTo: days[0], moment)
        case .days(let days): receipt.toDays = days.count
        }
    }
}

extension MacroRelativeDay {
    /// The day food was taken to, which can be tomorrow by name.
    fileprivate init(takenTo day: Day, _ moment: MacroApp.Moment) { self.init(day: day.iso, said: PlacedDay(day, today: moment.today).rawValue) }
}
