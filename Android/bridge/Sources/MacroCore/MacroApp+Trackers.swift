import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// What's tracked beside the food: a day's water, caffeine, doses and meal times (`Trackers.swift`), and the taps on them. What a mark or a
// glass is comes from NutritionEngine (`DoseMarks`, `Hydration`), and a drink is food, logged as any other is (`log(_:as:)`).
//
// A day comes with each tap: the page's own, so that one drawn before midnight marks the day it showed.

/// A drink that a tap logs.
enum DrinkOffer {
    /// A standard one, as the food it was found to be.
    case quick(QuickDrink, Food)
    /// One of the person's own, as they last logged it.
    case usual(FoodEntry)
}

extension MacroApp {
    // MARK: - Calls

    /// What's tracked on a day (a `MacroTrackersRequest`), as `BridgeJSON` of a `MacroTrackers`. A dose or a glass shows in it as soon as it's
    /// saved, before anything is settled.
    public func trackersJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroTrackersRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let (records, analysed) = try analysed(at: moment)
        guard let profile = records.profile, day <= moment.today else {
            return BridgeJSON.string(MacroTrackers(day: day, status: status(moment), moment: moment))
        }
        return BridgeJSON.string(
            MacroTrackers(
                day: day, records: records, profile: profile, analysis: analysed.analysis,
                offered: records.settings.drinks ? offerDrinks(records, moment) : DrinksOnOffer(), status: status(moment), moment: moment))
    }

    /// Marks doses taken or skipped, or takes their marks off (a `MacroDoseMark`), and says so as `BridgeJSON` of a `MacroReceipt`: "saved" for
    /// one, which its row shows, and "dosesTaken" with an Undo for a time of day's. A dose that isn't in the plan any more is "tooLate".
    public func markDosesJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroDoseMark = try Self.decode(requestJSON)
        let day = try Self.dayToMark(request.day, moment)
        guard let state = MacroDoseState(rawValue: request.state) else { throw .invalidRequest("A dose can't be marked '\(request.state)'") }
        let asked = try Set(request.doses.map(DoseID.init))
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard state != .open else { return try unmark(asked, on: day, records, moment) }
            guard let time = request.time else { return try mark(asked, state, on: day, records, moment) }
            guard let time = DoseTime(rawValue: time), state == .taken else { throw .invalidRequest("All of a time of day are only taken") }
            return try takeAll(asked, time, on: day, records, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Takes one dose more than the plan has (a `MacroExtraRequest`), as `BridgeJSON` of a `MacroReceipt` with an Undo.
    public func takeExtraJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroExtraRequest = try Self.decode(requestJSON)
        let day = try Self.dayToMark(request.day, moment)
        let id = try Self.recordID(request.supplement)
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard let supplement = SupplementStack(records.supplements).active.first(where: { $0.id == id }),
                var extra = DoseMarks.extra(
                    supplement, on: day, today: moment.today, settings: records.settings, now: moment.now, calendar: moment.calendar)
            else { return tooLate(moment) }
            // By the action's own id, so that no dose counts twice when the answer was lost with the app.
            extra.id = try Self.actionID(request.action)
            guard try stamp(of: SupplementLog.self, id: extra.id) == nil else { return nothing(moment) }
            guard try save([extra], moment)[extra.id] == .written else { return notSaved([extra.name], moment) }
            let undo = actions.undoable(.doses([extra.id: extra.updatedAt]))
            return tracked(
                .extraTaken, name: extra.name, news: MacroTrackerNews(serving: MacroServing(extra.count, of: extra.unit)), undo: undo, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Deletes doses taken outside the plan (a `MacroDosesRequest`), as `BridgeJSON` of a `MacroReceipt`: nothing's said, as on iOS.
    public func deleteDosesJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroDosesRequest = try Self.decode(requestJSON)
        let ids = try Set(request.ids.map(Self.recordID))
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            let extras = records.supplementLogs.filter { $0.doseID == nil && ids.contains($0.id) }
            guard !extras.isEmpty else { return nothing(moment) }
            try delete(SupplementLog.self, ids: extras.map(\.id), moment)
            return tracked(.saved, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Adds a glass of water (a `MacroWaterRequest`), now, or at this time of a past day, as `BridgeJSON` of a `MacroReceipt` with an Undo.
    public func addWaterJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroWaterRequest = try Self.decode(requestJSON)
        let day = try Self.dayToMark(request.day, moment)
        // Either unit's: the person may have changed theirs since the page was drawn.
        let sizes = [false, true].flatMap { Hydration.glasses(fluidOunces: $0).map(\.ml) }
        guard sizes.contains(request.ml) else { throw .invalidRequest("There's no glass of that size") }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            let water = WaterLog(
                id: try Self.actionID(request.action), date: Self.time(on: day, moment), day: day, ml: request.ml, updatedAt: moment.now)
            guard try stamp(of: WaterLog.self, id: water.id) == nil else { return nothing(moment) }
            guard try save([water], moment)[water.id] == .written else { return notSaved([], moment) }
            let volume = MacroQuantity(ml: water.ml, ounces: records.fluidOunces)
            return tracked(.water, news: MacroTrackerNews(volume: volume), undo: actions.undoable(.water(water.id)), moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Logs a drink that was offered (a `MacroDrinkRequest`), now, or at this time of a past day, and says so as `BridgeJSON` of a
    /// `MacroReceipt`. One that isn't held any more is "tooLate".
    public func logDrinkJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroDrinkRequest = try Self.decode(requestJSON)
        let day = try Self.dayToMark(request.day, moment)
        guard let id = request.quick ?? request.usual, request.quick == nil || request.usual == nil else {
            throw .invalidRequest("A drink is a standard one or one of the person's own")
        }
        let receipt = try once(request.action, moment) { _ throws(MacroCoreError) in
            let date = Self.time(on: day, moment)
            switch drinkOffers[id] {
            case .quick(let drink, let food): return try log([drink.entry(for: food, at: date, calendar: moment.calendar)], as: .foods, moment)
            case .usual(let entry):
                return try log([LogAgain.copy(entry, to: date, source: .drink, calendar: moment.calendar)], as: .foods, moment)
            case nil: return tooLate(moment)
            }
        }
        return BridgeJSON.string(receipt)
    }

    // MARK: - What a tap is on

    /// The day of a page that can be marked on. No page offers a day ahead, where nothing has been taken or drunk yet.
    private static func dayToMark(_ iso: String, _ moment: Moment) throws(MacroCoreError) -> Day {
        let day = try day(iso, moment)
        guard day <= moment.today else { throw .invalidRequest("Nothing is marked or drunk on a day ahead") }
        return day
    }

    /// When something drunk with a tap was: now, or this time of day on a day being caught up.
    private static func time(on day: Day, _ moment: Moment) -> Date {
        LogTime.date(picked: nil, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
    }

    static func recordID(_ id: String) throws(MacroCoreError) -> UUID {
        guard let uuid = UUID(uuidString: id) else { throw .invalidRequest("A supplement, a dose, a log and a fast are named by a UUID") }
        return uuid
    }

    /// The drinks on the page: the standard ones the catalog has, and the person's own.
    private func offerDrinks(_ records: MacroRecords, _ moment: Moment) -> DrinksOnOffer {
        var offered = DrinksOnOffer()
        for drink in QuickDrink.standard {
            guard let food = search.food(drink.foodID, own: records.own) else { continue }
            offered.quick.append(
                MacroQuickDrink(id: drinkOffers.offer(.quick(drink, food), as: drink.id), kind: drink.id, name: drink.name))
        }
        // It reads two months, so years of food aren't gone through for it.
        let recent = records.eaten(on: moment.today.adding(days: -61)...moment.today.adding(days: 1))
        offered.usual = UsualDrinks.of(recent, now: moment.now).map { entry in
            MacroUsualDrink(
                id: drinkOffers.offer(.usual(entry), as: MacroTile.id(entry)), name: FoodLabel.firstTwoParts(entry.name),
                amount: entry.amountLabel)
        }
        return offered
    }

    // MARK: - Marks

    /// A tap on a dose, and what a swipe or a menu says of one.
    private func mark(
        _ asked: Set<DoseID>, _ state: MacroDoseState, on day: Day, _ records: MacroRecords, _ moment: Moment
    ) throws(MacroCoreError) -> MacroReceipt {
        let doses = due(asked, on: day, records, moment)
        guard !doses.isEmpty else { return tooLate(moment) }
        // One that's as it was to be already keeps its time and what it held.
        let marked = try save(marks: doses.filter { state == .taken ? !$0.taken : !$0.skipped }, state, on: day, records, moment)
        guard let marked else { return notSaved(marksOn: doses, moment) }
        let cleared = clear(but: doses.compactMap(\.log) + marked, of: doses, on: day, moment)
        return marked.isEmpty && !cleared ? nothing(moment) : tracked(.saved, moment)
    }

    /// "Take all" of a time of day: those the page offered that nobody has marked since, in one write with one Undo.
    private func takeAll(
        _ asked: Set<DoseID>, _ time: DoseTime, on day: Day, _ records: MacroRecords, _ moment: Moment
    ) throws(MacroCoreError) -> MacroReceipt {
        let open = due(asked, on: day, records, moment).filter(\.open)
        guard !open.isEmpty else { return nothing(moment) }
        guard let marked = try save(marks: open, .taken, on: day, records, moment) else {
            return notSaved(marksOn: open, moment)
        }
        // One alone shows on its row, as a tap on it does.
        guard marked.count > 1 else { return tracked(.saved, moment) }
        let undo = actions.undoable(.doses(Dictionary(marked.map { ($0.id, $0.updatedAt) }, uniquingKeysWith: max)))
        return tracked(.dosesTaken, news: MacroTrackerNews(doses: marked.count, time: time.label.lowercased()), undo: undo, moment)
    }

    /// Takes every mark off these doses: they're not known either way again.
    private func unmark(_ asked: Set<DoseID>, on day: Day, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let marks = records.supplementLogs.filter { log in log.day == day && DoseID(log).map(asked.contains) ?? false }
        guard !marks.isEmpty else { return nothing(moment) }
        try delete(SupplementLog.self, ids: marks.map(\.id), moment)
        return tracked(.saved, moment)
    }

    /// The day's doses with these ids: none for a supplement that's gone or paused, or a dose that was taken off its plan.
    private func due(_ asked: Set<DoseID>, on day: Day, _ records: MacroRecords, _ moment: Moment) -> [DueDose] {
        guard let profile = records.profile else { return [] }
        return records.doses(on: day, profile, moment.calendar).filter { asked.contains(DoseID($0)) }
    }

    /// Saves a mark on each dose, and gives back those the store took; nil when it took none of them. A dose with a mark has that one
    /// written over, so that it's marked once wherever this stops: the iPhone deletes the old one first.
    private func save(
        marks doses: [DueDose], _ state: MacroDoseState, on day: Day, _ records: MacroRecords, _ moment: Moment
    ) throws(MacroCoreError) -> [SupplementLog]? {
        guard !doses.isEmpty else { return [] }
        let (settings, today, now, calendar) = (records.settings, moment.today, moment.now, moment.calendar)
        var marks: [SupplementLog] = []
        for dose in doses {
            var mark =
                state == .skipped
                ? DoseMarks.skipped(dose, on: day, today: today, settings: settings, now: now, calendar: calendar)
                : DoseMarks.taken([dose], on: day, today: today, settings: settings, now: now, calendar: calendar).first
            if let before = dose.log?.id {
                mark?.id = before
                mark?.updatedAt = try later(than: SupplementLog.self, id: before, now)
            }
            if let mark { marks.append(mark) }
        }
        let outcomes = try save(marks, moment)
        let stored = marks.filter { outcomes[$0.id] == .written }
        return stored.isEmpty ? nil : stored
    }

    /// Deletes the other marks these doses have on the day, from two devices that each marked one before they synced: they'd count twice.
    /// Whether there were any. What the person asked for is saved by now, so when this fails it isn't said to have: the page shows the newest
    /// mark, and the next tap on the dose clears them.
    private func clear(but kept: [SupplementLog], of doses: [DueDose], on day: Day, _ moment: Moment) -> Bool {
        let (kept, of) = (Set(kept.map(\.id)), Set(doses.map(DoseID.init)))
        do throws(MacroCoreError) {
            let others = try records(at: moment).supplementLogs.filter { log in
                log.day == day && !kept.contains(log.id) && DoseID(log).map(of.contains) ?? false
            }
            guard !others.isEmpty else { return false }
            try delete(SupplementLog.self, ids: others.map(\.id), moment)
            return true
        } catch {
            Self.dataLog.error("Couldn't delete a dose's older marks: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    // MARK: - Taking back

    func takeBack(water id: UUID, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        guard records.water.contains(where: { $0.id == id }) else { return nothing(moment) }
        try delete(WaterLog.self, ids: [id], moment)
        return tracked(.undone, moment)
    }

    /// Takes off the marks that are as they were left. One that has been marked again since says what the person said last.
    func takeBack(doses marks: [UUID: Date], _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let there = records.supplementLogs.filter { marks[$0.id] != nil }
        guard !there.isEmpty else { return nothing(moment) }
        let asLeft = there.filter { $0.updatedAt.wholeMilliseconds == marks[$0.id]?.wholeMilliseconds }
        guard !asLeft.isEmpty else { return tooLate(moment) }
        try delete(SupplementLog.self, ids: asLeft.map(\.id), moment)
        return tracked(.undone, moment)
    }

    /// The store took none of the marks. One is named; of several the receipt would say "3 foods".
    private func notSaved(marksOn doses: [DueDose], _ moment: Moment) -> MacroReceipt {
        notSaved(doses.count == 1 ? doses.map(\.supplement.name) : [], moment)
    }

    /// A receipt for what isn't food.
    func tracked(
        _ kind: MacroReceiptKind, name: String? = nil, news: MacroTrackerNews? = nil, undo: Int? = nil, _ moment: Moment
    ) -> MacroReceipt {
        MacroReceipt(
            kind: kind.rawValue, name: name, foods: 0, kcal: 0, toNow: false, tracker: news, undo: undo, canRetry: kind.canRetry,
            repeated: false, status: status(moment))
    }
}

/// A dose of a supplement's plan.
private struct DoseID: Hashable {
    var supplement: UUID
    var dose: UUID

    init(_ id: MacroDoseID) throws(MacroCoreError) {
        supplement = try MacroApp.recordID(id.supplement)
        dose = try MacroApp.recordID(id.dose)
    }

    init(_ due: DueDose) { (supplement, dose) = (due.supplement.id, due.dose.id) }

    /// Nil for a dose outside the plan.
    init?(_ log: SupplementLog) {
        guard let dose = log.doseID else { return nil }
        (supplement, self.dose) = (log.supplementID, dose)
    }
}
