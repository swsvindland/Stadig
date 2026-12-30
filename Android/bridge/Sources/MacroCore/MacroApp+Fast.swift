import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// A fast's sheet (`FastScreen.swift`) and the taps on it. What a goal or a start can be, who isn't offered a long one and what a change
// leaves of a fast are NutritionEngine's (`FastSafety`, `FastEdits`). Whether one runs is never stored: it's worked out from the food each
// time (`Fasting.runs`), so a change is made to the fast as the store has it, and not to the one that's shown, whose start dessert may have
// moved.

/// How long a goal can be, for whoever asks: this is the one place it's worked out.
struct FastLimits {
    /// Why nothing over a day is offered to this person: their age, or their weight.
    let block: FastSafety.Block?
    /// The longest goal there is to pick. One of over a day may have notes to read first.
    let offered: Double
    /// The longest goal that can be saved now, by a start or a raise.
    let longest: Double
    /// The longest a goal that's lowered can come to: the person's own limit, whatever Android offers. Held to that too, one step down from 48
    /// hours would be to 24, and a fast is over twelve hours past its goal: it would end there with nothing said and nothing to take back.
    /// Notes that aren't read count only where they can be, once long fasts are offered.
    let lowered: Double
    private let seen: Date?

    /// `offersLong` is `MacroApp.offersLongFasts`. Nil with nobody set up.
    init?(_ records: MacroRecords, _ analysis: MacroAnalysis?, offersLong: Bool, _ moment: MacroApp.Moment) {
        guard let profile = records.profile else { return nil }
        seen = records.settings.fastingScreenSeen
        block = FastSafety.block(
            profile: profile, trend: analysis?.trend.latest, latest: WeighInForm.latest(records.weighIns), today: moment.today)
        let most = offersLong ? Fasting.maxHours : FastSafety.screenHours
        offered = min(most, FastSafety.longest(block))
        lowered = offersLong ? FastSafety.longest(block, seen: seen) : FastSafety.longest(block)
        longest = min(most, FastSafety.longest(block, seen: seen))
    }

    /// Whether the notes have to be read before a goal this long, which has to be one that's offered.
    func needsNotes(_ goalHours: Double) -> Bool { goalHours <= offered && FastSafety.needsScreen(goalHours: goalHours, seen: seen) }

    /// Whether there's a goal the notes would open.
    var hasNotes: Bool { needsNotes(FastSafety.screenHours + 1) }

    /// The goal that was picked, as far as there is one to pick.
    func picked(_ goalHours: Int) -> Double { min(max(Fasting.shortestGoal, Double(goalHours)), offered) }
}

extension MacroApp {
    /// Whether a fast can have a goal of over a day. Not until notifications say what the iPhone's do on the way, that salt matters from a day
    /// on and how to break the fast at its goal. This is all there is to change then.
    static let offersLongFasts = false

    // MARK: - Calls

    /// The fast's sheet for a `MacroFastRequest`, as `BridgeJSON` of a `MacroFastScreen`: the fast that runs, or one to start.
    public func fastJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFastRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        guard let limits = limits(records, analysed, moment) else {
            return BridgeJSON.string(MacroFastScreen(status: status(moment), moment: moment))
        }
        return BridgeJSON.string(
            MacroFastScreen(
                draft: request.draft, records: records, phase: analysed.analysis?.phase?.kind, limits: limits, status: status(moment),
                moment: moment))
    }

    /// Starts a fast (a `MacroFastStart`), and says from when and toward what as `BridgeJSON` of a `MacroReceipt` with an Undo. A goal is held
    /// to what the person can have now. While one runs, or when this one has been started before, it's "nothing".
    ///
    /// With the notes read for it, that's saved first and stays saved: stopped after it, they have been read, no fast runs, and the same
    /// request goes on from there.
    public func startFastJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFastStart = try Self.decode(requestJSON)
        let id = try Self.actionID(request.action)
        let draft = request.draft
        let (records, analysed) = try analysed(at: moment)
        if draft.read, let limits = limits(records, analysed, moment), limits.needsNotes(limits.picked(draft.goalHours)) {
            guard try saveNotesRead(moment) else { return BridgeJSON.string(notSaved([], moment)) }
        }
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard let limits = limits(records, analysed, moment) else { return tooLate(moment) }
            // By the action's own id, so that it's never started twice when the answer was lost with the app, nor again once it's gone.
            guard try stamp(of: Fast.self, id: id) == nil, records.runningFast(at: moment.now) == nil else { return nothing(moment) }
            let week = records.lastWeek(moment)
            let start = draft.start(after: week, at: Self.tapped(request.atMillis, moment))
            let fast = FastEdits.started(
                id: id, goalHours: limits.picked(draft.goalHours), from: start, entries: week, longest: limits.longest, now: moment.now)
            guard try write(.save(fast), moment) else { return notSaved([], moment) }
            let news = MacroTrackerNews(from: MacroMoment(fast.start, moment), goal: MacroGoal(hours: fast.goalHours))
            return tracked(.fastStarted, news: news, undo: actions.undoable(.fastStarted(id)), moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Ends a fast by hand, when End was tapped (a `MacroFastEnd`), and says how long it ran as `BridgeJSON` of a `MacroReceipt` with an Undo.
    /// One that's over already is "nothing", and one that's gone "tooLate".
    public func endFastJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFastEnd = try Self.decode(requestJSON)
        let id = try Self.recordID(request.id)
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard let stored = try get(Fast.self, id: id) else { return tooLate(moment) }
            guard records.run(of: stored, at: moment.now).isRunning else { return nothing(moment) }
            let ended = FastEdits.ended(stored, at: Self.tapped(request.atMillis, moment))
            // From where the page had it begin.
            let lasted = records.run(of: ended, at: moment.now).duration(at: moment.now)
            guard try write(.save(ended), moment) else { return notSaved([], moment) }
            return tracked(.fastEnded, news: MacroTrackerNews(lasted: MacroDuration(lasted)), undo: actions.undoable(.fastEnded(id)), moment)
        }
        return BridgeJSON.string(receipt)
    }

    /// Changes the goal or the start of the fast that runs, or says that the notes for a long one have been read (a `MacroFastEdit`), as
    /// `BridgeJSON` of a `MacroReceipt`: "saved", which the page shows. A fast that's over or gone is "tooLate", and so is a longer goal than
    /// there is.
    public func changeFastJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFastEdit = try Self.decode(requestJSON)
        let id = try request.id.map(Self.recordID)
        let analysed = try analysed(at: moment).analysed
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard let limits = limits(records, analysed, moment) else { return tooLate(moment) }
            switch (MacroFastEditKind(rawValue: request.kind), id, request.goalHours, request.startMillis) {
            case (.read, nil, nil, nil):
                if records.settings.fastingScreenSeen != nil { return nothing(moment) }
                guard limits.hasNotes else { return tooLate(moment) }
                return try saveNotesRead(moment) ? tracked(.saved, moment) : notSaved([], moment)
            case (.goal, let id?, let hours?, nil): return try change(goalOf: id, to: hours, limits, records, moment)
            case (.start, let id?, nil, let millis?):
                return try change(startOf: id, to: Date(wholeMilliseconds: millis), limits, records, moment)
            default: throw .invalidRequest("A fast is given another goal or another start, or its notes have been read")
            }
        }
        return BridgeJSON.string(receipt)
    }

    /// Takes a fast that's over off the record (a `MacroFastDelete`), as `BridgeJSON` of a `MacroReceipt`: nothing's said, as on iOS. One that
    /// runs again by now is "tooLate".
    public func deleteFastJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroFastDelete = try Self.decode(requestJSON)
        let id = try Self.recordID(request.id)
        let receipt = try once(request.action, moment) { records throws(MacroCoreError) in
            guard let stored = try get(Fast.self, id: id) else { return nothing(moment) }
            guard !records.run(of: stored, at: moment.now).isRunning else { return tooLate(moment) }
            _ = try write(.delete(id), moment)
            return tracked(.saved, moment)
        }
        return BridgeJSON.string(receipt)
    }

    // MARK: - What a tap is on

    /// Nil while there's no page of a fast: with meal timing off nothing would show one, and it would quiet the app unseen.
    private func limits(_ records: MacroRecords, _ analysed: Analysed, _ moment: Moment) -> FastLimits? {
        guard records.settings.mealTiming else { return nil }
        return FastLimits(records, analysed.analysis, offersLong: offersLongFasts, moment)
    }

    /// When a button was tapped, which one that's tried again was before now. A clock that has been set back since had it ahead.
    private static func tapped(_ millis: Int64, _ moment: Moment) -> Date { min(Date(wholeMilliseconds: millis), moment.now) }

    private func saveNotesRead(_ moment: Moment) throws(MacroCoreError) -> Bool {
        try putSettings(moment) { $0.fastingScreenSeen = moment.now }
    }

    private func change(
        goalOf id: UUID, to hours: Int, _ limits: FastLimits, _ records: MacroRecords, _ moment: Moment
    ) throws(MacroCoreError) -> MacroReceipt {
        guard let stored = try get(Fast.self, id: id), records.run(of: stored, at: moment.now).isRunning else { return tooLate(moment) }
        let asked = max(Fasting.shortestGoal, Double(hours))
        guard asked != stored.goalHours else { return nothing(moment) }
        let longest = asked < stored.goalHours ? limits.lowered : limits.longest
        let changed = FastEdits.changed(stored, goalHours: asked, start: nil, entries: [], longest: longest, now: moment.now)
        // A fast can be longer than what's offered, from before that was so: asked for more, it isn't cut to it.
        guard asked < stored.goalHours || changed.goalHours > stored.goalHours else { return tooLate(moment) }
        return try write(.save(changed), moment) ? tracked(.saved, moment) : notSaved([], moment)
    }

    private func change(
        startOf id: UUID, to start: Date, _ limits: FastLimits, _ records: MacroRecords, _ moment: Moment
    ) throws(MacroCoreError) -> MacroReceipt {
        guard let stored = try get(Fast.self, id: id) else { return tooLate(moment) }
        let run = records.run(of: stored, at: moment.now)
        guard run.isRunning else { return tooLate(moment) }
        let changed = FastEdits.changed(
            stored, goalHours: nil, start: start, entries: records.lastWeek(moment), longest: limits.longest, now: moment.now)
        guard changed.start.wholeMilliseconds != run.fast.start.wholeMilliseconds else { return nothing(moment) }
        return try write(.save(changed), moment) ? tracked(.saved, moment) : notSaved([], moment)
    }

    // MARK: - Writing

    private enum FastWrite {
        case save(Fast)
        case delete(UUID)
    }

    /// Every start, end, change and deletion of a fast goes through here, and its Undo. Whether the store has it so.
    ///
    /// Whoever has something to do when a fast's hours are others, as its reminders have, does it here and at every write of food as well: a
    /// meal ends a fast, dessert moves its start and a meal's Undo, its deletion or a new time for it can set it running again, and none of
    /// those writes the fast.
    private func write(_ what: FastWrite, _ moment: Moment) throws(MacroCoreError) -> Bool {
        switch what {
        case .save(var fast):
            fast.updatedAt = try later(than: Fast.self, id: fast.id, moment.now)
            return try save([fast], moment)[fast.id] == .written
        case .delete(let id):
            try delete(Fast.self, ids: [id], moment)
            return true
        }
    }

    /// Turns meal timing on or off. Turned off, a fast that runs ends now, and before the switch: nothing would show it, and it would go on
    /// quieting the app and holding the check-in. Whether the store has it so.
    func trackMealTimes(_ on: Bool, _ moment: Moment) throws(MacroCoreError) -> Bool {
        if !on {
            let records = try records(at: moment)
            for fast in records.fasts where records.run(of: fast, at: moment.now).isRunning {
                guard try write(.save(FastEdits.ended(fast, at: moment.now)), moment) else { return false }
            }
        }
        return try putSettings(moment) { $0.tracksMealTiming = on }
    }

    // MARK: - Taking back

    func takeBack(startOf id: UUID, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        _ = try write(.delete(id), moment)
        return tracked(.undone, moment)
    }

    /// Takes the end off a fast, which goes on as if it had never stopped. Not under another that has been started since, as there's one at a
    /// time, and not while meal timing is off, when no page would show it.
    func takeBack(endOf id: UUID, _ records: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> MacroReceipt {
        guard records.settings.mealTiming, let stored = try get(Fast.self, id: id) else { return tooLate(moment) }
        if let running = records.runningFast(at: moment.now), running.id != id { return tooLate(moment) }
        guard try write(.save(FastEdits.running(stored)), moment) else { return notSaved([], as: .notUndone, moment) }
        return tracked(.undone, moment)
    }

    // MARK: - What food does to it

    /// What has become of the fast that ran like `before`, once food was logged or moved: the food ended it, or it runs again. Nil when it
    /// goes on as it did.
    func change(since before: FastRun?, _ moment: Moment) -> MacroFastChange? {
        guard let before, let records, let fast = records.fasts.first(where: { $0.id == before.id }) else { return nil }
        let after = records.run(of: fast, at: moment.now)
        guard after.isRunning != before.isRunning else { return nil }
        return after.isRunning
            ? MacroFastChange(kind: MacroFastChangeKind.running.rawValue)
            : MacroFastChange(kind: MacroFastChangeKind.ended.rawValue, lasted: MacroDuration(after.duration(at: moment.now)))
    }
}

extension MacroRecords {
    /// A fast as it ran, by all of the food that's been eaten: it ends at the first meal after it began, however long ago that was.
    func run(of fast: Fast, at now: Date) -> FastRun {
        Fasting.runs([fast], entries: foodLog.eaten, now: now).first ?? FastRun(fast: fast, end: fast.end)
    }

    /// Every fast as it ran, earliest first.
    func fastRuns(at now: Date) -> [FastRun] { Fasting.runs(fasts, entries: foodLog.eaten, now: now) }

    func runningFast(at now: Date) -> FastRun? { Fasting.active(fastRuns(at: now)) }

    /// What a fast's start is held by: what's been eaten in the last week. With the day ahead, for a meal eaten in a zone where it was that
    /// day already.
    func lastWeek(_ moment: MacroApp.Moment) -> [FoodEntry] { eaten(on: moment.today.adding(days: -8)...moment.today.adding(days: 1)) }
}
