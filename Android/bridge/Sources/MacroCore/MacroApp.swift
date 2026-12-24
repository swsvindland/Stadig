import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SQLiteStore
import SystemCore
import SystemRecords

/// Stadig Macro's app model on Android: the store, the records read by NutritionEngine's rules and their analysis. One per
/// process, used on the bridge's Swift thread (the database isn't safe to share between threads).
///
/// Kotlin asks, and gets screen JSON back (`BridgeJSON` of `MacroContract.swift`'s values). Every call is given the moment and
/// the zone it is for: nothing here reads the clock or the device's zone. Reading may save, as iOS's `AppModel` does: the week's
/// check-in, a managed plan's change and a plan's move onto the weeks (`MacroUpkeep`).
public final class MacroApp {
    let database: RecordDatabase

    /// USDA's foods, from the file Android copied out of the app's assets: never the package's own copy, whose `Bundle.module`
    /// ends the process there. Without a file it can open, it finds nothing, and everything else works.
    let catalog: FoodCatalog

    /// The writes this handle has made, from 0: each batch of answers saved, and each reading that saved something.
    var revision = 0

    /// What the store held when it was last read, and the analysis made from it. Nil until the first call needs it.
    var read: ReadState?

    /// Whether this handle has saved the settings that mark the person onboarded, and whether a finish has returned: between them
    /// it is half done, with the person still in setup. Finishing again after it saves nothing. Erasing everything, when Android
    /// can, has to put both back to false and `setupsWeighIn` to nil, or the setup after it would save nothing. It needs a new
    /// `MacroOnboardingViewModel` too: the activity keeps the one that finished, and its `finished` ignores every tap.
    private var savedSettings = false
    private var finishedSetup = false

    /// The weigh-in a half-done finish saved, which the next one puts right.
    private var setupsWeighIn: UUID?

    /// Whether a batch has been saved since the records were read, so the next call reads them again: a retry never works from
    /// what was there before the write that did land.
    private var stale = false

    /// Tests: called at the start of every read of the store; an error it returns fails that read.
    var beforeRead: (() -> MacroCoreError?)?

    /// Tests: called with the type of each batch of records just before it is saved.
    var beforeSave: ((any StoredRecord.Type) -> Void)?

    /// Opens the store: the SQLite file at `path` (made, with its folder, if it isn't there), or a database that lives as long
    /// as the handle when `inMemory`, which ignores `path`. A file a newer version of the app wrote is `.newerData` and is left
    /// as it was; anything else SQLite or the file system refuses is `.storage`.
    ///
    /// `catalogPath` is the USDA catalog's file, or empty when there is none.
    public init(path: String, catalogPath: String, inMemory: Bool) throws(MacroCoreError) {
        do {
            database = inMemory ? try RecordDatabase.inMemory() : try RecordDatabase(url: URL(fileURLWithPath: path))
        } catch {
            throw MacroCoreError(error)
        }
        // The region only ranks packaged foods, and USDA's are none.
        catalog = FoodCatalog(usda: catalogPath.isEmpty ? nil : URL(fileURLWithPath: catalogPath), off: nil, region: "us")
    }

    /// Whether the person has set up, as `BridgeJSON` of a `MacroAppStatus`.
    public func statusJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try refresh(moment)
        return BridgeJSON.string(status(moment))
    }

    /// Setup's screen for a request (a `MacroOnboardingRequest`), as `BridgeJSON` of a `MacroOnboardingScreen`. The store isn't
    /// read, and nothing is saved.
    public func onboardingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroOnboardingRequest = try Self.decode(requestJSON)
        let step = try OnboardingRecords.step(request.step)
        let records: OnboardingRecords
        if let answers = request.answers {
            records = try OnboardingRecords(answers, now: moment.now)
        } else {
            records = OnboardingRecords(locale: Locale(identifier: request.localeID), now: moment.now)
        }
        return BridgeJSON.string(
            MacroOnboardingScreen(step: try records.moved(from: step, by: request.move), records: records, today: moment.today))
    }

    /// Saves what setup collected (a `MacroOnboardingAnswers`) as iOS does: the profile, the settings that start the
    /// assessment, then the first weigh-in, each unless the store already has it (`MacroSetup.finishing`). Returns the status
    /// after it. Answers setup wouldn't go on with (no goal, a weight nobody has) are `.invalidRequest`, and nothing is saved.
    ///
    /// Finishing again saves nothing more. A finish that failed part-way, or whose reading after it did, carries on from where it
    /// stopped with the answers it's given now: the profile is saved again, and a weigh-in it had saved takes the new weight (and
    /// stays as it is when there's none now).
    public func completeOnboarding(answersJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let answers: MacroOnboardingAnswers = try Self.decode(answersJSON)
        let records = try OnboardingRecords(answers, now: moment.now)
        if let step = [MacroOnboardingStep.about, .weight].first(where: { !records.canContinue($0) }) {
            throw .invalidRequest("Setup can't finish with these answers to '\(step.rawValue)'")
        }
        if !finishedSetup {
            let answered = records.answered(today: moment.today)
            let setup = MacroSetup.finishing(
                answered, weightKg: records.weightKg, hasProfile: try !all(ProfileRecord.self).isEmpty,
                settings: try all(MacroSettings.self), weighIns: try all(WeighIn.self).filter { $0.id != setupsWeighIn },
                today: moment.today, now: moment.now, timeZone: moment.zone)
            // Half done here, the store has a profile, and it's this setup's own: the person may have changed their answers since.
            if let profile = setup.profile ?? (savedSettings ? answered : nil) { try save([ProfileRecord(profile)]) }
            if let settings = setup.settings {
                try save([settings])
                savedSettings = true
            }
            if var weighIn = setup.weighIn {
                weighIn.id = setupsWeighIn ?? weighIn.id
                try save([weighIn])
                setupsWeighIn = weighIn.id
            }
        }
        try refresh(moment)
        // Not before the reading: when that fails the person is still in setup, and can change their answers.
        finishedSetup = true
        return BridgeJSON.string(status(moment))
    }

    // MARK: The moment

    /// The moment a call is for and the zone it is in: today, setup's days and what the analysis takes a calendar for are read
    /// in it. What the engine reads without one is in the process's zone (`.current`): a weigh-in's day (`WeighIn.day`), a
    /// water fast's days, the day a plan was made and tonight's bedtime. Kotlin's `DeviceZone` keeps `TZ`, which `.current`
    /// follows, in step with the zone it sends, so on a phone the two are one.
    struct Moment {
        let now: Date
        let zone: TimeZone
        let today: Day

        init(nowMillis: Int64, zoneID: String) throws(MacroCoreError) {
            guard let zone = TimeZone(identifier: zoneID) else { throw .unknownTimeZone(zoneID) }
            now = Date(timeIntervalSince1970: TimeInterval(nowMillis) / 1000)
            self.zone = zone
            today = Day(now, timeZone: zone)
        }

        /// What the engine reads clock times in.
        var calendar: Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            return calendar
        }
    }

    func status(_ moment: Moment) -> MacroAppStatus {
        // Not while a finish is half done: the settings are saved and the weigh-in isn't, and a screen that read "onboarded" now
        // would leave setup before its retry. A store set up before this handle reads as it is.
        let halfDone = savedSettings && !finishedSetup
        return MacroAppStatus(onboarded: (read?.onboarded ?? false) && !halfDone, revision: revision, today: moment.today.iso)
    }

    static func decode<Value: Decodable>(_ json: String) throws(MacroCoreError) -> Value {
        do {
            return try JSONDecoder().decode(Value.self, from: Data(json.utf8))
        } catch {
            throw .invalidRequest(String(describing: error))
        }
    }

    // MARK: Reading the store

    /// The records as they were read, and what was made of them.
    struct ReadState {
        var profile: SharedProfile?
        var settings: MacroSettings
        /// Food in date order, split at the moment it was analysed for.
        var foodLog: FoodLog
        var weighIns: [WeighIn]
        var dayStatus: [DayStatus]
        var plan: PhasePlan?
        var checkIns: [CheckIn]
        var supplements: [Supplement]
        var supplementLogs: [SupplementLog]
        var water: [WaterLog]
        var fasts: [Fast]
        var lifeModes: [LifeModePeriod]
        var analysis: MacroAnalysis?
        /// The day `analysis` is for, and the zone it's that day in.
        var analysedOn: Day
        var zone: TimeZone

        var onboarded: Bool { MacroReading.onboarded(profile: profile, settings: settings) }

        /// The records as NutritionEngine takes them for `moment`, without what Stadig Lift publishes on iOS: no training calendar
        /// and no strength or measurements until the Android apps share them. Nil without a profile.
        func macroState(_ moment: Moment) -> MacroState? {
            guard let profile else { return nil }
            return MacroState(
                profile: profile, settings: settings, entries: foodLog.all, weighIns: weighIns, dayStatus: dayStatus, plan: plan,
                lifeModes: lifeModes, calendar: nil, lift: nil, checkIns: checkIns, supplements: supplements,
                supplementLogs: supplementLogs, water: water, fasts: fasts, today: moment.today, now: moment.now)
        }
    }

    /// The first read, and the analysis again once the day in the zone has moved, the zone has, or food logged for later has
    /// come due.
    func refresh(_ moment: Moment) throws(MacroCoreError) {
        guard let read, !stale else { return try reload(moment) }
        if read.analysedOn != moment.today || read.zone != moment.zone || read.foodLog.isStale(at: moment.now) {
            try analyse(read, moment)
        }
    }

    /// Reads every record again, then analyses them.
    private func reload(_ moment: Moment) throws(MacroCoreError) {
        if let failure = beforeRead?() { throw failure }
        let state = ReadState(
            profile: MacroReading.profile(try all(ProfileRecord.self)), settings: MacroReading.settings(try all(MacroSettings.self)),
            foodLog: FoodLog(sorted: MacroReading.entries(try all(FoodEntry.self)), now: moment.now),
            weighIns: MacroReading.weighIns(try all(WeighIn.self)), dayStatus: try all(DayStatus.self),
            plan: MacroReading.plan(try all(PhasePlan.self)), checkIns: MacroReading.checkIns(try all(CheckIn.self)),
            supplements: MacroReading.supplements(try all(Supplement.self)),
            supplementLogs: MacroReading.supplementLogs(try all(SupplementLog.self)), water: MacroReading.water(try all(WaterLog.self)),
            fasts: MacroReading.fasts(try all(Fast.self)),
            lifeModes: LifeModePeriod.merge([try all(LifeModeRecord.self).map(\.period)]).live, analysedOn: moment.today, zone: moment.zone)
        try analyse(state, moment)
    }

    /// Analyses records for the moment, and saves what the analysis says is due, in the order iOS's `recompute` and `show` do:
    /// the plan's move onto the weeks, the week's check-in, then a managed plan's change; with anything saved it's analysed once
    /// more. However many records that saves, it's one step of `revision`, also when it fails after the first. What was read
    /// before stands until all of it is done.
    private func analyse(_ records: ReadState, _ moment: Moment) throws(MacroCoreError) {
        let before = revision
        defer { if revision > before { revision = before + 1 } }
        var state = records
        state.analysedOn = moment.today
        state.zone = moment.zone
        if state.foodLog.isStale(at: moment.now) { state.foodLog = state.foodLog.at(moment.now) }

        if let plan = state.plan,
            let moved = MacroUpkeep.planOnWeeks(
                plan, stored: try get(PhasePlan.self, id: plan.id), onboarded: state.onboarded, today: moment.today,
                lifeModes: state.lifeModes)
        {
            try save([moved])
            state.plan = MacroReading.plan(try all(PhasePlan.self))
        }

        state.analysis = analysis(of: state, moment)
        if let found = state.analysis, try saveDue(found, &state, moment) { state.analysis = analysis(of: state, moment) }
        read = state
        stale = false
    }

    /// Saves the check-in and the managed plan's change `found` has due, and reads them back into `state`. Whether it saved any.
    private func saveDue(_ found: MacroAnalysis, _ state: inout ReadState, _ moment: Moment) throws(MacroCoreError) -> Bool {
        var saved = false
        if var due = MacroUpkeep.dueCheckIn(found, plan: state.plan, onboarded: state.onboarded) {
            // Stamped at the start of its day, it's older than a deletion made since: then it's saved from the clock.
            if try save([due])[due.id] != .written, try get(CheckIn.self, id: due.id) == nil {
                due.updatedAt = moment.now
                try save([due])
            }
            state.checkIns = MacroReading.checkIns(try all(CheckIn.self))
            saved = true
        }
        if found.managedUpdate != nil, let analysed = state.plan,
            let update = MacroUpkeep.managedUpdate(
                found, analysed: analysed, stored: try get(PhasePlan.self, id: analysed.id), onboarded: state.onboarded)
        {
            try save([update])
            state.plan = MacroReading.plan(try all(PhasePlan.self))
            saved = true
        }
        return saved
    }

    /// The analysis iOS makes of the same records. Nil without a profile.
    private func analysis(of state: ReadState, _ moment: Moment) -> MacroAnalysis? {
        state.macroState(moment).map { MacroAnalyst.analyse($0, calendar: moment.calendar) }
    }

    func all<Record: StoredRecord>(_ type: Record.Type) throws(MacroCoreError) -> [Record] {
        do {
            return try database.all(type)
        } catch {
            throw MacroCoreError(error)
        }
    }

    private func get<Record: StoredRecord>(_ type: Record.Type, id: UUID) throws(MacroCoreError) -> Record? {
        do {
            return try database.get(type, id: id)
        } catch {
            throw MacroCoreError(error)
        }
    }

    // MARK: Writing

    /// Saves one batch and counts the write. A failed commit writes none of it, and isn't counted. What the store did with each
    /// record, by id: one it passed over (`RecordOutcome`) isn't saved, and only this says so.
    @discardableResult
    func save<Record: StoredRecord>(_ records: [Record]) throws(MacroCoreError) -> [UUID: RecordOutcome] {
        beforeSave?(Record.self)
        let outcomes: [UUID: RecordOutcome]
        do {
            outcomes = try database.save(records)
        } catch {
            throw MacroCoreError(error)
        }
        revision += 1
        stale = true
        return outcomes
    }

    /// Saves check-ins a day at a time, each day's own first and the ones it replaces (`CheckInSaves`) deleted after, once the
    /// store says it wrote it. Stopped anywhere, no day is left without a check-in: a save that failed deletes nothing, and
    /// neither does one the store passed over, being older than its copy or its deletion of that id. Between the two writes a
    /// day has both, and the new one, stamped later than what it replaces, is in force.
    func save(_ checkIns: CheckInSaves, _ moment: Moment) throws(MacroCoreError) {
        let stored = try all(CheckIn.self)
        for checkIn in checkIns.saves {
            guard try save([checkIn])[checkIn.id] == .written else { continue }
            let replaced = stored.filter { $0.day == checkIn.day && checkIns.deletes.contains($0.id) }.map(\.id)
            try delete(CheckIn.self, ids: replaced, moment)
        }
    }

    /// Deletes one batch and counts the write, as `save` does.
    func delete<Record: StoredRecord>(_ type: Record.Type, ids: [UUID], _ moment: Moment) throws(MacroCoreError) {
        guard !ids.isEmpty else { return }
        do {
            try database.delete(type, ids: ids, now: moment.now)
        } catch {
            throw MacroCoreError(error)
        }
        revision += 1
        stale = true
    }
}

extension MacroCoreError {
    /// A store's error as this bridge has it: a file from a newer version is said as such, and everything else in the store's
    /// own words, for the log.
    init(_ error: SystemStoreError) {
        switch error {
        case .newerDatabase: self = .newerData
        default: self = .storage(String(describing: error))
        }
    }
}
