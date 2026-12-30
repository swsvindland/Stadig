import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// The Log tab's calls: its day (`LogDay.swift`), and logging food again, deleting it and taking either back. The rules are
// NutritionEngine's (`UsualMeals`, `LogAgain`, `CatchUp`, `EntryEdits`); here are the records they're given, the one place new food
// is made ready to save, and what each write is said as.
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
        let chips = day == moment.today ? MacroNowChip.row(nowChips(visit: request.visit, records, moment), id: nowChips.id(of:), moment) : []
        let usual = usualOffers.offer(day < moment.today ? records.catchUp(day, suggested: suggested(records), moment) : [], records)
        return BridgeJSON.string(
            MacroLogDay(
                day: day, records: records, analysis: analysed.analysis, chips: chips, usual: usual, status: status(moment), moment: moment))
    }

    /// Logs something again (a `MacroAgainRequest`), and says what was logged as `BridgeJSON` of a `MacroReceipt`. A usual meal
    /// is "nothing" only when all of it is in the log already (`UsualOffers.isIn`). Food that isn't there any more is "tooLate".
    public func logAgainJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroAgainRequest = try Self.decode(requestJSON)
        let day = try Self.day(request.day, moment)
        let picked = request.toMillis.map { Date(wholeMilliseconds: $0) }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            switch MacroAgainKind(rawValue: request.kind) {
            case .food:
                let foods = records.entries(try Self.ids(request.ids))
                guard !foods.isEmpty else { return tooLate(moment) }
                let date = LogTime.date(picked: picked, day: day, today: moment.today, now: moment.now, calendar: moment.calendar)
                return try log(LogAgain.copy(NutritionEngine.Moment(entries: foods), to: date, calendar: moment.calendar), as: .again, moment)
            case .meal:
                let foods = records.entries(try Self.ids(request.ids))
                guard !foods.isEmpty else { return tooLate(moment) }
                let copies = LogAgain.copy(NutritionEngine.Moment(entries: foods), to: picked ?? moment.now, calendar: moment.calendar)
                return try log(copies, as: .again, moment)
            case .chip: return try logChip(nowChips.chip(request.ids.first ?? "", visit: request.visit), moment)
            case .usual, .allUsual: return try logUsual(request.ids, records, moment)
            case nil: throw .invalidRequest("There's no logging a '\(request.kind)' again")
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
            return receipt(.deleted, foods, name: foods.count == 1 ? foods[0].name : nil, undo: undo, moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Takes back the action whose receipt had this token, as `BridgeJSON` of a `MacroReceipt`: "undone", "nothing" when it's been
    /// taken back already or the food it logged is gone, or "tooLate" when a later action changed the same food or too many have been
    /// made since (`MacroActions.keptSteps`). One that failed can be tried again.
    public func undoJSON(token: Int32, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let records = try records(at: moment)
        let token = Int(token)
        guard let step = actions.step(token) else {
            let gone = actions.logged(token).map { records.entries($0).isEmpty } ?? false
            return BridgeJSON.string(gone || actions.isUndone(token) ? nothing(moment) : tooLate(moment))
        }
        let receipt = try takeBack(step, records, moment)
        if receipt.canRetry == nil { actions.use(token) }
        return BridgeJSON.string(receipt)
    }

    // MARK: - Writing food

    /// What food is logged as, for the line that says so.
    enum Logged {
        /// "Logged Greek yogurt", or "Logged 3 foods".
        case foods
        /// "Logged 3 foods again"; one alone is said as `foods`.
        case again
        /// "Logged Lunch", or "Logged Lunch, 2 of 3" with `of`, how many foods the meal has, when some were left out of it.
        case meal(String, of: Int? = nil)
        /// "Logged 3 meals".
        case meals(Int)
    }

    /// Logs food made by any of the engine's ways of making it, as new entries (`newEntries`), in one write with one Undo.
    func log(_ made: [FoodEntry], as what: Logged, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        try log(ready: try newEntries(made, moment), as: what, moment)
    }

    /// Logs the one food of a sheet, as the record the sheet has had an id for since it opened. Another tap, when the answer to the one
    /// before was lost, takes the place of what that one logged, and keeps when it was first logged.
    func log(_ made: FoodEntry, record: String, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        guard let id = UUID(uuidString: record) else { throw .invalidRequest("A record's id is a UUID, not '\(record)'") }
        var entries = try newEntries([made], moment)
        entries[0].id = id
        entries[0].updatedAt = try later(than: FoodEntry.self, id: id, moment.now)
        entries[0].loggedAt = records.entries([id]).first?.firstLogged
        return try log(ready: entries, as: .foods, moment)
    }

    /// Logs new entries as they are, which are kept from one try to the next when the first fails.
    func log(ready entries: [FoodEntry], as what: Logged, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        guard !entries.isEmpty else { return nothing(moment) }
        let fasting = try records(at: moment).runningFast(at: moment.now)
        let stored = try store(entries, moment)
        guard !stored.isEmpty else { return notSaved(entries.map(\.name), moment) }
        var receipt = logged(stored, of: entries.count, as: what, moment)
        receipt.fast = change(since: fasting, moment)
        return receipt
    }

    private func logged(_ stored: [FoodEntry], of all: Int, as what: Logged, _ moment: Moment) -> MacroReceipt {
        let undo = actions.undoable(.added(stored.map(\.id)))
        let one = stored.count == 1 ? FoodLabel.short(stored[0].name) : nil
        let unsaved = all - stored.count
        switch what {
        case .again where all > 1: return receipt(.loggedAgain, stored, unsaved: unsaved, undo: undo, moment)
        case .foods, .again: return receipt(.logged, stored, unsaved: unsaved, name: one, undo: undo, moment)
        case .meal(let name, let of):
            return receipt(
                .loggedMeal, stored, of: of.flatMap { $0 > all ? $0 : nil }, unsaved: unsaved, name: name, undo: undo, moment)
        case .meals(let count): return receipt(.loggedMeals, stored, unsaved: unsaved, meals: count, undo: undo, moment)
        }
    }

    /// Saves edits of foods in the log, each stamped past its own copy (`EntryEdits.edited`), and says so as `kind`. A food that's
    /// gone meanwhile isn't brought back by an edit. With `silently` nothing is said, so there's no Undo of it, and the one still on
    /// screen goes on taking back what it says. An amount's sheet that saves gives its id (`sheet`), and can save again over what this stores
    /// (`sheetSaves`).
    func update(
        _ edits: [FoodEntry], as kind: MacroReceiptKind, silently: Bool = false, sheet: String? = nil, _ moment: Moment
    ) throws(MacroCoreError) -> MacroReceipt {
        let before = try records(at: moment).entries(Set(edits.map(\.id)))
        let there = Set(before.map(\.id))
        let edited = EntryEdits.edited(edits.filter { there.contains($0.id) }, over: before, at: moment.now, calendar: moment.calendar)
        guard !edited.isEmpty else { return tooLate(moment) }
        let stored = try store(edited, moment)
        guard !stored.isEmpty else { return notSaved(edited.map(\.name), moment) }
        if let sheet { for food in stored { _ = sheetSaves.offer(sheet, as: MacroTile.id(food)) } }
        let changed = Set(stored.map(\.id))
        let undo = silently ? nil : actions.undoable(.edited(before.filter { changed.contains($0.id) }))
        return receipt(
            kind, stored, unsaved: edited.count - stored.count, name: stored.count == 1 ? stored[0].name : nil, undo: undo, moment)
    }

    /// Every new entry is made ready here, whichever engine function or package made it, since most of those read the clock and
    /// the zone of the process: an id nothing else has, the day its time falls on in the call's zone, and the call's moment as
    /// its stamp, which is also when it was first logged. A food the person has corrected gets their numbers here and nowhere else, so
    /// there's no way to log one without them: a tap that failed before the correction, whose foods were made ready then, is too late
    /// (`FoodTap.outdate`). Then the batch is closed up to now, as iOS does (`LogAgain.settled`).
    func newEntries(_ made: [FoodEntry], _ moment: Moment) throws(MacroCoreError) -> [FoodEntry] {
        let corrections = try records(at: moment).own.corrections
        let entries = made.map { entry in
            var entry = FoodEntries.withCorrection(entry, from: corrections)
            entry.id = UUID()
            entry.day = Day(entry.date, calendar: moment.calendar)
            entry.updatedAt = moment.now
            entry.loggedAt = nil
            return entry
        }
        return LogAgain.settled(entries, now: moment.now, calendar: moment.calendar)
    }

    /// Saves entries in one batch, and gives back those the store took.
    func store(_ entries: [FoodEntry], _ moment: Moment) throws(MacroCoreError) -> [FoodEntry] {
        let outcomes = try save(entries, moment)
        return entries.filter { outcomes[$0.id] == .written }
    }

    private func takeBack(_ step: UndoStep, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        switch step {
        case .added(let ids):
            let foods = records.entries(Set(ids))
            guard !foods.isEmpty else { return nothing(moment) }
            try delete(FoodEntry.self, ids: foods.map(\.id), moment)
            return receipt(.undone, foods, moment)
        case .edited(let before):
            let now = records.entries(Set(before.map(\.id)))
            guard !now.isEmpty else { return tooLate(moment) }
            return try bringBack(EntryEdits.restored(before, over: now, at: moment.now, calendar: moment.calendar), moment)
        case .moved(let before, let copies): return try takeBack(before, copies: copies, records, moment)
        case .deleted(let foods, let past):
            return try bringBack(EntryEdits.broughtBack(foods, at: max(moment.now, past), calendar: moment.calendar), moment)
        case .meal(let meal, let past):
            let back = SavedMealEdits.stamped(meal, at: max(moment.now, past))
            guard try save([back], moment)[back.id] == .written else { return notSaved(meal.foods.map(\.name), as: .notUndone, moment) }
            return receipt(.undone, meal.foods, name: meal.name, moment)
        case .water(let id): return try takeBack(water: id, records, moment)
        case .doses(let marks): return try takeBack(doses: marks, records, moment)
        case .fastStarted(let id): return try takeBack(startOf: id, moment)
        case .fastEnded(let id): return try takeBack(endOf: id, records, moment)
        }
    }

    private func bringBack(_ foods: [FoodEntry], _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        let stored = try store(foods, moment)
        guard !stored.isEmpty else { return notSaved(foods.map(\.name), as: .notUndone, moment) }
        return receipt(.undone, stored, unsaved: foods.count - stored.count, moment)
    }

    // MARK: - Logging again

    /// Nil is a chip that was never offered, or too long ago to know.
    private func logChip(_ chip: NowChips.Chip?, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        switch chip {
        case .meal(.sameAs(let usual)): try log(LogAgain.copy(usual, to: moment.now, calendar: moment.calendar), as: .again, moment)
        case .meal(.saved(let meal)): try log(meal.entries(at: moment.now, calendar: moment.calendar), as: .meal(meal.name), moment)
        case .food(let food): try log([LogAgain.copy(food.template, to: moment.now, calendar: moment.calendar)], as: .foods, moment)
        case nil: tooLate(moment)
        }
    }

    /// Usual meals at their times, in one write, as they were offered: whatever else the day has had since, and however it's been
    /// marked. On iOS too the button holds the meal. Those that are in already (`UsualOffers.isIn`) are left alone. Any that was never
    /// offered, or too long ago to know, makes it too late.
    private func logUsual(_ ids: [String], _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        guard !ids.isEmpty, let offered = usualOffers.offers(ids) else { return tooLate(moment) }
        let out = offered.filter { !usualOffers.isIn($0, records) }
        guard let caughtUp = CatchUp(out.map(\.meal), savedMeals: records.savedMeals, calendar: moment.calendar) else { return nothing(moment) }
        let what: Logged =
            switch caughtUp.said {
            case .food: .foods
            case .meal(let name): .meal(name)
            case .meals(let count): .meals(count)
            }
        let entries = try newEntries(caughtUp.entries, moment)
        let receipt = try log(ready: entries, as: what, moment)
        usualOffers.log(out, as: entries)
        return receipt
    }

    // MARK: - Receipts

    func receipt(
        _ kind: MacroReceiptKind, _ foods: [FoodEntry], of: Int? = nil, unsaved: Int = 0, name: String? = nil, meals: Int? = nil,
        undo: Int? = nil, _ moment: Moment
    ) -> MacroReceipt {
        var caffeine: Int?
        if case .caffeine(let mg) = LoggedAmount(foods) { caffeine = Int(whole: mg) }
        return MacroReceipt(
            kind: kind.rawValue, name: name, foods: foods.count, of: of, unsaved: unsaved > 0 ? unsaved : nil, meals: meals,
            kcal: Int(whole: Nutrients.sum(foods.map(\.nutrients)).kcal), caffeine: caffeine, toNow: false, undo: undo, canRetry: kind.canRetry,
            repeated: false, status: status(moment))
    }

    /// It's as it was to be already, so there's nothing to say.
    func nothing(_ moment: Moment) -> MacroReceipt { receipt(.nothing, [], moment) }

    /// It can't be done any more, and the person has to be told: they'd take it for done.
    func tooLate(_ moment: Moment) -> MacroReceipt { receipt(.tooLate, [], moment) }

    /// The store took none of them, or there was nothing in them to save. They're named in full, as iOS names what it couldn't save, and
    /// have no calories: nothing was logged, and what can't be stored may have none that can be said.
    func notSaved(_ foods: [String], as kind: MacroReceiptKind = .notSaved, _ moment: Moment) -> MacroReceipt {
        MacroReceipt(
            kind: kind.rawValue, name: foods.count == 1 ? foods[0] : nil, foods: foods.count, kcal: 0, toNow: false,
            canRetry: kind.canRetry, repeated: false, status: status(moment))
    }

    // MARK: - Requests

    /// The day a request names, or today.
    static func day(_ iso: String?, _ moment: Moment) throws(MacroCoreError) -> Day {
        guard let iso else { return moment.today }
        guard let day = Day(iso: iso) else { throw .invalidRequest("Not a day") }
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

/// The now lines this app has offered under the hour it was, each as a visit to a day took it. The last is the one on screen. Those
/// before it stay, so that a chip whose food couldn't be saved can be tried again when the row has been taken for another visit: on iOS
/// the button holds the meal itself.
struct NowChips {
    struct Line {
        var visit: Int
        var day: Day
        var line: NowLine
    }

    enum Chip {
        case meal(NowLineMeal)
        case food(LogAgainItem)
    }

    /// How many are kept: the comings and goings of a day or more.
    static let kept = 32

    private var lines: [Line] = []

    /// How many times the lines have been let go of, which a chip's id then says.
    private var times = 0

    /// What a chip is known by, from the line's own id for it: another once the lines have been let go of, or a tap on a chip from before
    /// would be one on the chip that has its place now.
    func id(of chip: String) -> String { times == 0 ? chip : "\(chip)~\(times)" }

    /// Lets go of what has been offered. With nothing offered since the last time there's no chip from before.
    mutating func forget() {
        guard !lines.isEmpty else { return }
        lines = []
        times += 1
    }

    /// The line of a visit to a day, unless it's due to be taken.
    func held(visit: Int, day: Day) -> NowLine? {
        guard let last = lines.last, !last.line.isDue(newVisit: last.visit != visit || last.day != day) else { return nil }
        return last.line
    }

    mutating func take(_ line: Line) {
        lines.append(line)
        if lines.count > Self.kept { lines.removeFirst() }
    }

    /// The chip a visit was offered under this id, as it last was. A visit has one row, but for the moment after midnight, when Kotlin
    /// hasn't heard yet that it's over.
    func chip(_ id: String, visit: Int) -> Chip? {
        for line in lines.reversed() where line.visit == visit {
            if let meal = line.line.meals.first(where: { self.id(of: $0.id) == id }) { return .meal(meal) }
            if let food = line.line.foods.first(where: { self.id(of: $0.id) == id }) { return .food(food) }
        }
        return nil
    }
}

// MARK: - The usual meals offered

/// The usual meals this app has offered to log on past days, as they were offered, and the foods that went in from them. A page that's
/// asked for again offers what is still missing by then, and a tap on the one before it, or one that couldn't be saved and is tried
/// again, is for what that one offered.
///
/// A tap that does nothing says nothing, so it's only for a meal that is all in: each of its foods, in whatever amount, from any offer
/// of that time, and whatever went in with them. Any other is logged as it was offered, though some of it, or another meal, is there
/// already: that's said, and can be undone.
struct UsualOffers {
    struct Offer {
        /// Its number, from 1.
        var id: String
        var meal: UsualMeal
        /// Foods from the offers before this one that were there when it was made, and hadn't kept it from being made: they'd been moved
        /// away. This is another helping, so they never count for it, wherever they go from there.
        var leftOut: Set<UUID>
    }

    /// How many are kept: weeks of days looked at.
    static let kept = 128

    private var offers: [Offer] = []
    private var made = 0
    /// What went in from the offers of each usual time, and the time each food was logged at.
    private var logged: [Date: [UUID: Date]] = [:]

    /// Offers these, which `records` have still to catch up. One keeps the id it was offered under for as long as a tap would log the
    /// same. What went in at its time and is offered all the same has been moved away: then it's an offer of its own, for more of it.
    mutating func offer(_ meals: [UsualMeal], _ records: MacroRecords) -> [Offer] {
        let offered = meals.map { meal in
            let there = Set(foods(from: meal.time, records).map(\.id))
            let before = offers.last { $0.meal.time == meal.time && Self.logTheSame($0.meal, meal) }
            if let before, before.leftOut.isSuperset(of: there) { return Offer(id: before.id, meal: meal, leftOut: before.leftOut) }
            made += 1
            return Offer(id: String(made), meal: meal, leftOut: there)
        }
        let ids = Set(offered.map(\.id))
        offers = (offers.filter { !ids.contains($0.id) } + offered).suffix(Self.kept)
        let times = Set(offers.map(\.meal.time))
        logged = logged.filter { times.contains($0.key) }
        return offered
    }

    /// Lets go of what has been offered. The numbers go on, so nothing offered after it has the id of one from before.
    mutating func forget() { offers = [] }

    /// The offers with these ids, earliest first; nil unless all of them are known.
    func offers(_ ids: [String]) -> [Offer]? {
        let ids = Set(ids)
        let found = offers.filter { ids.contains($0.id) }
        return found.count == ids.count ? found.sorted { $0.meal.time < $1.meal.time } : nil
    }

    /// `taken` were logged as `entries`: each one's foods, one offer after another (`CatchUp`). Those the store didn't take are never
    /// found in the log.
    mutating func log(_ taken: [Offer], as entries: [FoodEntry]) {
        var rest = entries[...]
        for offer in taken {
            let foods = offer.meal.latest.entries.count
            for food in rest.prefix(foods) { logged[offer.meal.time, default: [:]][food.id] = food.date }
            rest = rest.dropFirst(foods)
        }
    }

    /// Whether every food of the offer is in from it or another of its time, as many times as the offer has it. One that's been moved so
    /// far from where it was logged that it isn't that time's meal any more (`UsualMeals.radius`) is not.
    func isIn(_ offer: Offer, _ records: MacroRecords) -> Bool {
        let times = logged[offer.meal.time] ?? [:]
        var there = foods(from: offer.meal.time, records).filter { food in
            guard !offer.leftOut.contains(food.id), let time = times[food.id] else { return false }
            return abs(food.date.timeIntervalSince(time)) < UsualMeals.radius
        }
        return offer.meal.latest.entries.allSatisfy { food in
            guard let place = there.firstIndex(where: { $0.name == food.name && $0.brand == food.brand }) else { return false }
            there.remove(at: place)
            return true
        }
    }

    /// What's still in the log of the foods that went in from a usual time's offers, wherever it is by now.
    private func foods(from time: Date, _ records: MacroRecords) -> [FoodEntry] {
        guard let foods = logged[time] else { return [] }
        return records.entries(Set(foods.keys))
    }

    /// Whether a tap logs the same for either, whichever days they were learned from: a day that's caught up has its foods as copies.
    private static func logTheSame(_ one: UsualMeal, _ other: UsualMeal) -> Bool {
        let foods = LogAgain.copy(one.latest, to: one.time)
        let others = LogAgain.copy(other.latest, to: other.time)
        return foods.count == others.count
            && zip(foods, others).allSatisfy { food, other in
                // Each copy is made with an id and a stamp of its own.
                var other = other
                other.id = food.id
                other.updatedAt = food.updatedAt
                return food == other
            }
    }
}

extension MacroApp {
    /// The now line of a visit to today, taken by the first call of it.
    func nowChips(visit: Int, _ records: MacroRecords, _ moment: Moment) -> NowLine {
        if let held = nowChips.held(visit: visit, day: moment.today) { return held }
        let ranking = ranking(records, moment)
        var line = NowLine(
            at: moment.now, logAgain: ranking.logAgain, suggestions: ranking.meals, eaten: suggested(records),
            logged: records.entries(on: moment.today), today: moment.today, calendar: moment.calendar)
        // A chip says what a tap on it logs.
        line.meals = line.meals.map { chip in
            guard case .saved(let meal) = chip else { return chip }
            return .saved(records.own.asLogged(meal))
        }
        nowChips.take(NowChips.Line(visit: visit, day: moment.today, line: line))
        return line
    }

    /// What's worth logging again about now: the last ranking, or a new one once that's from another time of day.
    func ranking(_ records: MacroRecords, _ moment: Moment) -> Ranking {
        if let made = analysed?.ranking, abs(moment.now.timeIntervalSince(made.at)) < Ranking.lasts { return made }
        let ranking = Ranking(records, suggested: suggested(records), moment)
        analysed?.ranking = ranking
        return ranking
    }
}
