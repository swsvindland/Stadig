import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// The sheets Today opens: a life mode, an activity and the check-in. The drafts and their rules are LiftEngine's, as iOS's sheets use
// them; what's here is which of them a request asks for, and which records a save lands in.
//
// A sheet's draft is Kotlin's to keep, so it outlives the process: it comes with each request and goes back in each answer. It carries the
// ids its records are saved under, made when the sheet opened, so a save that arrives twice writes the same rows.

extension LiftApp {
    // MARK: A life mode

    /// The life mode sheet after a `LifeModeRequest`, as `BridgeJSON` of a `LifeModeScreen`: a period opened, changed, saved, ended or
    /// deleted, as iOS's editor does it. One that can't apply isn't saved, one that can't end isn't ended, and `done` is then nil. A period
    /// that has been deleted is done with, whatever comes after for it.
    public func lifeModeJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: LifeModeRequest = try Self.decode(requestJSON)
        let action: LifeModeAction = try Self.named(request.action, "life mode action")
        try restoreLive(moment)
        let state = try current(moment)
        guard var draft = request.draft else {
            guard action == .show, request.change == nil else { throw .invalidRequest("There's no life mode to \(action.rawValue)") }
            let (period, stored) = try openedLifeMode(request, state, moment)
            return lifeModeScreen(period, openEnded: period.end == nil, changes: [], stored: stored, query: request.query, done: false, moment)
        }
        let id = try Self.id(draft.id, "life mode")
        let stored = state.lifeModes.first { $0.id == id }
        if let change = request.change {
            guard action == .show, request.moved == nil else { throw .invalidRequest("A tap in the injury's list goes by itself") }
            guard catalog[change.exerciseID] != nil else { throw .invalidRequest("No exercise '\(change.exerciseID)'") }
            try draft.tap(change)
        }
        var period = try draft.period(over: stored, id: id, now: moment.now)
        if let moved = request.moved {
            let end: LifeModeEnd = try Self.named(moved, "date")
            switch end {
            case .start: period.moveStart(to: period.start)
            case .end:
                guard let day = period.end else { throw .invalidRequest("An end that was moved is a day") }
                period.moveEnd(to: day)
            }
        }
        // A Save or an End that was sent before the delete was answered, or for a period Stadig Macro has deleted meanwhile: it would put a
        // live one over the tombstone.
        let late = stored == nil && (action == .save || action == .end) && state.allLifeModes.contains { $0.id == id && $0.isDeleted }
        let done =
            switch action {
            case .show: false
            case _ where late: true
            case .save: try save(lifeMode: period.edited(openEnded: draft.openEnded), moment)
            case .end: try end(lifeMode: period, stored: stored, moment)
            case .delete: try delete(lifeMode: stored, moment)
            }
        return lifeModeScreen(
            period, openEnded: draft.openEnded, changes: draft.injury?.changes ?? [], stored: stored, query: request.query, done: done, moment)
    }

    private enum LifeModeAction: String { case show, save, end, delete }
    /// The two dates of a period.
    private enum LifeModeEnd: String { case start, end }

    /// The period a sheet opens on, and as it's stored: one by its id, or a new one of a kind, which isn't.
    private func openedLifeMode(_ request: LifeModeRequest, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) -> (
        LifeModePeriod, stored: LifeModePeriod?
    ) {
        if let periodID = request.periodID {
            let id = try Self.id(periodID, "life mode")
            guard let period = state.lifeModes.first(where: { $0.id == id }) else { throw .invalidRequest("No life mode '\(periodID)'") }
            return (period, period)
        }
        let choice: LifeModeChoice = try Self.named(request.choice, "life mode")
        return (choice.newPeriod(today: moment.today, app: .liftTrack), nil)
    }

    private func lifeModeScreen(
        _ period: LifeModePeriod, openEnded: Bool, changes: [InjuryChangeView], stored: LifeModePeriod?, query: String?, done: Bool, _ moment: Moment
    ) -> String {
        BridgeJSON.string(
            LifeModeScreen(
                period, openEnded: openEnded, changes: changes, stored: stored, today: moment.today, catalog: catalog, query: query,
                done: done ? status(moment) : nil))
    }

    /// Saves a period with its dates in order, unless it's one that can't apply, as iOS's `save(lifeMode:)`. Whether it was saved.
    func save(lifeMode period: LifeModePeriod, _ moment: Moment) throws(LiftCoreError) -> Bool {
        var period = period.normalized()
        guard period.isValid else { return false }
        period.updatedAt = stamp(lifeMode: period.id, moment)
        try save([LifeModeRecord(period)])
        return true
    }

    /// What ending the period in the sheet does, with what was changed in it, as iOS's `end(lifeMode:)`; nil when it can't end. An injury
    /// whose joints have all been unticked says nowhere, which can't be kept, and iOS's button then does nothing. Here the stored one ends,
    /// as the person asked, and one that's over already (this End is the second) stays as it ended.
    static func ending(_ period: LifeModePeriod, stored: LifeModePeriod?, today: Day) -> LifeModePeriod.Ending? {
        guard let stored, period.canEnd(today: today) else { return nil }
        let ending = period.ending(today: today)
        guard case .ends(let ended) = ending, !ended.normalized().isValid else { return ending }
        if stored.canEnd(today: today) { return stored.ending(today: today) }
        return stored.start <= today ? .ends(stored) : nil
    }

    /// Ends the period in the sheet (`ending`). Whether it's over.
    private func end(lifeMode period: LifeModePeriod, stored: LifeModePeriod?, _ moment: Moment) throws(LiftCoreError) -> Bool {
        switch Self.ending(period, stored: stored, today: moment.today) {
        case .ends(let ended): return try save(lifeMode: ended, moment)
        case .callsOff: return try delete(lifeMode: stored, moment)
        case nil: return false
        }
    }

    /// Leaves a tombstone of the period as it was stored, for the delete to spread. Whether it's gone, which one that isn't there is.
    private func delete(lifeMode stored: LifeModePeriod?, _ moment: Moment) throws(LiftCoreError) -> Bool {
        if let stored { try save([LifeModeRecord(stored.deleted(at: stamp(lifeMode: stored.id, moment)))]) }
        return true
    }

    /// When a period is changed: past the copy that was changed, which can be Stadig Macro's and not yet in this app's own store.
    private func stamp(lifeMode id: UUID, _ moment: Moment) -> Date {
        RecordRules.changeStamp(now: moment.now, after: read?.allLifeModes.first { $0.id == id }?.updatedAt)
    }

    // MARK: An activity

    /// The activity sheet after an `ActivityRequest`, as `BridgeJSON` of an `ActivityScreen`: the draft kept in range, and saved when the
    /// request says so.
    public func activityJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: ActivityRequest = try Self.decode(requestJSON)
        try restoreLive(moment)
        let state = try current(moment)
        let recurring = state.profile?.recurring ?? []
        let draft: ActivityDraft
        if let view = request.draft {
            draft = try view.draft(recurring: recurring)
        } else {
            guard !request.save else { throw .invalidRequest("There's no activity to save") }
            draft = try openedActivity(request, recurring, moment)
        }
        if request.save { try save([ActivityRecord(log: draft.log(now: moment.now), updatedAt: moment.now)]) }
        return BridgeJSON.string(
            ActivityScreen(draft.normalized(now: moment.now), now: moment.now, done: request.save ? status(moment) : nil))
    }

    /// The activity a sheet opens on: a regular class as it was declared, or none in particular, when it happened.
    private func openedActivity(_ request: ActivityRequest, _ recurring: [RecurringActivity], _ moment: Moment) throws(LiftCoreError) -> ActivityDraft
    {
        var declared: RecurringActivity?
        if let declaredID = request.declaredID {
            let id = try Self.id(declaredID, "class")
            guard let item = recurring.first(where: { $0.id == id }) else { throw .invalidRequest("No regular class '\(declaredID)'") }
            declared = item
        }
        var start = moment.now
        if let millis = request.startMillis {
            start = Date(timeIntervalSince1970: TimeInterval(millis) / 1000)
        } else if let week = request.week {
            let monday = try Self.monday(week)
            // Only its days matter here, and the page may be a week behind the one that's asked about now.
            start = WeekReview(week: monday, sessions: [], classes: [], answers: WeekAnswers(week: monday, updatedAt: moment.now))
                .logOtherStart(now: moment.now, timeZone: moment.zone)
        }
        return ActivityDraft(declared: declared, start: start)
    }

    // MARK: The check-in

    /// The check-in after a `CheckInRequest`, as `BridgeJSON` of a `CheckInScreen`: a test held or rated, the benchmark picked, typed or
    /// recorded, and saved when the request says so and there's something to save that saving wouldn't lose.
    public func checkInJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: CheckInRequest = try Self.decode(requestJSON)
        try restoreLive(moment)
        let state = try current(moment)
        let measured = BodyFacts.measuredThisWeek(state.measurements, today: moment.today)
        guard let view = request.draft else {
            guard !request.save, request.changed == nil else { throw .invalidRequest("There's no check-in to change or save") }
            checkInRefusals = nil
            return BridgeJSON.string(
                CheckInScreen(CheckInDraft(benchmark: state.settings.benchmark), measured: measured, refusals: Refusals(), done: nil))
        }
        var draft = try view.draft()
        // Another check-in's are none of this one's.
        var refusals = checkInRefusals.flatMap { $0.id == draft.benchmarkID ? $0.refusals : nil } ?? Refusals()
        // Picking another benchmark, or switching "Record it" off, took the number, and what was refused of it goes too.
        if view.benchmark != view.enteredFor || (view.benchmarkValue != nil && draft.benchmarkValue == nil) {
            refusals.changed(.benchmark, refused: false, now: moment.now)
        }
        try change(&draft, &refusals, request, moment)
        let saves = request.save && !refusals.hold(now: moment.now) && draft.canSave
        // Kept ahead of the save, which can fail: the person has been told, so the next Save isn't held again.
        checkInRefusals = DraftRefusals(id: draft.benchmarkID, refusals: refusals)
        if saves { try save(checkIn: draft, state, moment) }
        return BridgeJSON.string(CheckInScreen(draft, measured: measured, refusals: refusals, done: saves ? status(moment) : nil))
    }

    private enum CheckInChange: String { case value, holdStart, holdStop }

    /// What was refused of the numbers typed in a sheet, by the id the draft is saved under (a check-in's is its benchmark's): made when the
    /// sheet opened, so another one has another.
    struct DraftRefusals {
        var id: UUID
        var refusals: Refusals
    }

    /// The change a request names, if any.
    private func change(
        _ draft: inout CheckInDraft, _ refusals: inout Refusals, _ request: CheckInRequest, _ moment: Moment
    ) throws(LiftCoreError) {
        guard let changed = request.changed else { return }
        let change: CheckInChange = try Self.named(changed, "change")
        switch change {
        case .value:
            guard let text = request.text?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                throw .invalidRequest("What was typed says so, if only nothing")
            }
            let benchmark: EnduranceBenchmark = try Self.named(request.benchmark, "benchmark")
            guard benchmark.measure != .timeSeconds else { throw .invalidRequest("A time isn't typed: '\(benchmark.rawValue)'") }
            // Another was picked before the number got here.
            guard benchmark == draft.benchmark else { return }
            let typed = TypedNumber.thousands(text)
            let refused = typed == nil && !text.isEmpty
            if !refused { draft.benchmarkValue = typed }
            refusals.changed(.benchmark, refused: refused, now: moment.now)
        case .holdStart, .holdStop:
            guard let index = draft.tests.firstIndex(where: { $0.test.rawValue == request.test && $0.test.measure == .seconds }) else {
                throw .invalidRequest("Not a test that's held: '\(request.test ?? "missing")'")
            }
            if change == .holdStop {
                draft.tests[index].clock.stop(now: moment.now)
            } else if !draft.tests[index].clock.isRunning {
                // Started once: the second tap of a double one doesn't set it back. Stopped, it's taken again.
                draft.tests[index].clock.start(now: moment.now)
            }
        }
    }

    /// The results, then the benchmark, then the settings that open on it next time, as iOS's check-in saves them. A save that fails part
    /// way can be made again: what was kept is written over.
    private func save(checkIn draft: CheckInDraft, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        let results = draft.results(day: moment.today)
        if !results.isEmpty { try save(results.map { MobilityRecord($0, updatedAt: moment.now) }) }
        guard let result = draft.benchmarkResult(day: moment.today) else { return }
        try save([BenchmarkRecord(result, updatedAt: moment.now)])
        if let settings = draft.remembering(in: state.settings) {
            try save([settings.saved(over: state.settings, today: moment.today, now: moment.now)])
        }
    }
}

extension RefusedNumber {
    /// The check-in's metres or floors, the only number typed there.
    static let benchmark = RefusedNumber(number: "benchmark", part: nil)
}
