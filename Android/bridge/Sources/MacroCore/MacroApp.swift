import BridgeSupport
import FoodDatabase
import FoodLogging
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
/// check-in, a managed plan's change and a plan's move onto the weeks (`MacroUpkeep`), and the day's scores (`ScoreDays`).
public final class MacroApp {
    let database: RecordDatabase

    /// USDA's foods, from the file Android copied out of the app's assets, and the packaged ones once they've come (`openCatalogsJSON`, which
    /// alone sets it): never the package's own copy, whose `Bundle.module` ends the process there. Without a file it can open, it finds
    /// nothing, and everything else works.
    var catalog: FoodCatalog

    /// The supplements' labels. Nil until they've come.
    var supplementCatalog: SupplementCatalog?

    /// The files the two are open on.
    var openCatalogs: OpenCatalogs

    /// The writes this handle has made, from 0: each batch of answers saved, and each reading that saved something.
    var revision = 0

    /// The analyses this handle has finished, from 0. What a screen says of targets, the plan and the week moves with it, `revision`
    /// or not: food logged for later comes due with nothing written.
    var analyses = 0

    /// The store's records, read by the first call that needs them and kept in step by the writes since. Nil until then.
    var records: MacroRecords?

    /// The last analysis. Nil until the first call that needs one.
    var analysed: Analysed?

    /// What the last analysis is worth now.
    private var due = AnalysisDue.now

    /// The person's scores day by day.
    var scores = ScoreDays()

    /// The last actions' answers, and what takes each of the last few back.
    var actions = MacroActions()

    /// The Now rows offered, as the visits to the Log tab took them.
    var nowChips = NowChips()

    /// The usual meals offered on past days.
    var usualOffers = UsualOffers()

    /// What the composer and the logger find food with: `catalog` and the person's own foods.
    var search: FoodSearch

    /// The log as the suggestions read it (`suggested`). Nil until it's asked for, and while nothing's corrected.
    var suggestedLog: SuggestedLog?

    /// The composer's one-tap foods, as they were offered: many times what a field shows.
    var tileOffers = Offers<FoodEntry>(kept: 64)

    /// What the composer has said that the food being typed could be: three at most in an answer, and two answers to a key, so those of
    /// the last thirty keys or more.
    var matchOffers = Offers<MatchOffer>(kept: 192)

    /// The rows the logger has listed, an answer's at a time: those of the last eight keys or more.
    var loggerOffers = Offers<[LoggerOffer]>(kept: 16)

    /// What the logger offers at the time it logs at, as last made.
    var loggerSuggestions: LoggerSuggestions?

    /// The taps in a composer or the logger whose save failed, by their action's id: each logs the same when it's tried again, until a
    /// food's numbers change (`forgetOffers`). One that the store has answered isn't among them, whatever it answered: what it refused can't
    /// be tried again.
    var failedTaps = Offers<FoodTap>(kept: 16)

    /// The logged foods whose amounts have been opened, each as it was then: a day's worth of sheets.
    var openedFoods = Offers<FoodEntry>(kept: 32)

    /// Those sheets, each by the copy it has saved, so that it can save again over its own save and over nothing else's, not even another
    /// sheet's of the same food (`MacroApp.opened`).
    var sheetSaves = Offers<String>(kept: 32)

    /// What Up next has said fits tonight, by its foods: a tap logs what its row said, whatever fits by then.
    var fitsOffers = Offers<WhatFits.Option>(kept: 32)

    /// The foods found for what the week's food calls for.
    var fixes = FixesOnOffer()

    /// The drinks beside the day's water, ten at most in an answer: those of the last three.
    var drinkOffers = Offers<DrinkOffer>(kept: 32)

    /// The plans Plan and Replan have put before the person.
    var offers = PlansOnOffer()

    /// Changes to the plan and the week's check-in that stopped half way, by their action, with what each has left to save (`change`).
    var unfinished: [UUID: UnfinishedChange] = [:]

    /// Those that a later change has finished, as they were sent, until an answer has said so (`MacroPlanResult.finished`).
    var finishedUnsaid: [String] = []

    /// How far this handle has got with a setup.
    var settingUp = SettingUp()

    /// Whether something was written that `records` isn't kept in step with, so the next call reads them all again: a retry never
    /// works from what was there before the write that did land.
    var stale = false

    /// Whether a fast can have a goal of over a day (`MacroApp.offersLongFasts`). Only tests set it, to hold both ways to the rules.
    var offersLongFasts = MacroApp.offersLongFasts

    /// The package that's being scanned, or was last (`MacroApp+Scan`).
    var scan: RunningScan?

    /// Tests: called at the start of every read of the store; an error it returns fails that read.
    var beforeRead: (() -> MacroCoreError?)?

    /// Tests: called with each kind of record just before all of it is read, and can fail that read.
    var beforeReadOf: ((any StoredRecord.Type) -> MacroCoreError?)?

    /// Tests: called with the type of each batch of records just before it is saved.
    var beforeSave: ((any StoredRecord.Type) -> Void)?

    /// Tests: the same just before a batch is deleted.
    var beforeDelete: ((any StoredRecord.Type) -> Void)?

    /// Opens the store: the SQLite file at `path` (made, with its folder, if it isn't there), or a database that lives as long
    /// as the handle when `inMemory`, which ignores `path`. A file a newer version of the app wrote is `.newerData` and is left
    /// as it was; anything else SQLite or the file system refuses is `.storage`.
    ///
    /// `catalogPath` is the USDA catalog's file, or empty when there is none. `region` is the phone's, as in a `MacroCatalogsOpen`: what some
    /// foods are called goes by it, and which packaged foods come first.
    public init(path: String, catalogPath: String, region: String, inMemory: Bool) throws(MacroCoreError) {
        do {
            database = inMemory ? try RecordDatabase.inMemory() : try RecordDatabase(url: URL(fileURLWithPath: path))
        } catch {
            throw MacroCoreError(error)
        }
        openCatalogs = OpenCatalogs(usda: catalogPath, region: OpenCatalogs.region(region))
        catalog = Self.foods(usda: catalogPath, packaged: nil, region: openCatalogs.region)
        search = FoodSearch(catalog: catalog)
    }

    /// Whether the person has set up, as `BridgeJSON` of a `MacroAppStatus`.
    public func statusJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try analysed(at: moment, settling: true)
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

    /// Saves what setup collected (a `MacroOnboardingFinish`) as iOS does: the profile, the settings that start the
    /// assessment, then the first weigh-in, each unless the store already has it (`MacroSetup.finishing`), and the person's own targets
    /// when they set any, for the assessment to run under. Returns the status after it. Answers setup wouldn't go on with (no goal, a
    /// weight nobody has) are `.invalidRequest`, as targets the sheet can't save are, and nothing is saved.
    ///
    /// Finishing again saves nothing more. A finish that failed part-way, or whose reading after it did, carries on from where it
    /// stopped with the answers it's given now: the profile is saved again, and a weigh-in it had saved takes the new weight (and
    /// stays as it is when there's none now). Its own targets are saved again too, or go when the person has none by then.
    ///
    /// An app that's ended between two of these saves has a person who's set up without the later ones. It's one call, so while nothing
    /// fails that's within milliseconds of the tap, and iOS has the same. Somebody whose finish failed after the settings, and who closes
    /// the app on "That didn't work.", opens it set up too, without what wasn't saved: the weigh-in, or their own targets.
    public func completeOnboarding(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroOnboardingFinish = try Self.decode(requestJSON)
        let records = try OnboardingRecords(request.answers, now: moment.now)
        if let step = [MacroOnboardingStep.about, .weight].first(where: { !records.canContinue($0) }) {
            throw .invalidRequest("Setup can't finish with these answers to '\(step.rawValue)'")
        }
        var own: CheckIn?
        if let sent = request.own {
            // The maintenance under them starts where the starting point did, and there's no plan yet to carry.
            let start = try records.startingPoint(today: moment.today)
            own = OwnTargets.record(try Self.targets(sent), on: moment.today, expenditure: start.kcal, plan: nil)
        }
        // Somebody came in with a backup while setup was open: none of what was answered there is theirs.
        if !settingUp.savedSettings, try isSomebodySetUp() { settingUp.isFinished = true }
        if !settingUp.isFinished {
            let answered = records.answered(today: moment.today)
            let setup = MacroSetup.finishing(
                answered, weightKg: records.weightKg, hasProfile: try !all(ProfileRecord.self).isEmpty,
                settings: try all(MacroSettings.self), weighIns: try all(WeighIn.self).filter { $0.id != settingUp.weighIn },
                today: moment.today, now: moment.now, timeZone: moment.zone)
            // Each goes in past the store's own copy: with the clock set back since that was saved, what the person has just typed
            // would be passed over for it.
            //
            // Half done here, the store has a profile, and it's this setup's own: the person may have changed their answers since.
            if var profile = setup.profile ?? (settingUp.savedSettings ? answered : nil) {
                profile.updatedAt = try later(than: ProfileRecord.self, id: ProfileRecord.singletonID, moment.now)
                _ = try save([ProfileRecord(profile)], moment)
            }
            if var settings = setup.settings {
                settings.updatedAt = try later(than: MacroSettings.self, id: settings.id, moment.now)
                // Without these the person hasn't set up, and has to be told so.
                guard try save([settings], moment)[settings.id] == .written else { throw .storage("Setup's settings weren't saved") }
                settingUp.savedSettings = true
            }
            if var weighIn = setup.weighIn {
                weighIn.id = settingUp.weighIn ?? weighIn.id
                weighIn.updatedAt = try later(than: WeighIn.self, id: weighIn.id, moment.now)
                if try save([weighIn], moment)[weighIn.id] == .written { settingUp.weighIn = weighIn.id }
            }
            try saveSetups(own, moment)
        }
        try analysed(at: moment, settling: true)
        // Not before the reading: when that fails the person is still in setup, and can change their answers.
        settingUp.isFinished = true
        return BridgeJSON.string(status(moment))
    }

    /// Saves the person's own targets from the end of setup, in place of any that a finish which failed had saved.
    private func saveSetups(_ own: CheckIn?, _ moment: Moment) throws(MacroCoreError) {
        if let before = settingUp.targets, before != own?.id {
            try delete(CheckIn.self, ids: [before], moment)
            settingUp.targets = nil
        }
        guard let own else { return }
        settingUp.targets = own.id
        guard try saveOwn(own, moment) else { throw .storage("Setup's own targets weren't saved") }
    }

    /// Whether the store has a person in it who has set up.
    private func isSomebodySetUp() throws(MacroCoreError) -> Bool {
        MacroReading.onboarded(
            profile: MacroReading.profile(try all(ProfileRecord.self)), settings: MacroReading.settings(try all(MacroSettings.self)))
    }

    // MARK: The moment

    /// The moment a call is for and the zone it is in: today, setup's days and what the analysis takes a calendar for are read
    /// in it. What the engine reads without one is in the process's zone (`.current`): a weigh-in's day (`WeighIn.day`) and
    /// the day a plan was made. Kotlin's `DeviceZone` keeps `TZ`, which `.current` follows, in step with the zone it sends, so on a
    /// phone the two are one.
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
        let halfDone = settingUp.savedSettings && !settingUp.isFinished
        return MacroAppStatus(
            onboarded: (records?.onboarded ?? false) && !halfDone, revision: revision, analysis: analyses, today: moment.today.iso,
            supplements: records?.tracksSupplements ?? false)
    }

    static func decode<Value: Decodable>(_ json: String) throws(MacroCoreError) -> Value {
        do {
            return try JSONDecoder().decode(Value.self, from: Data(json.utf8))
        } catch {
            throw .invalidRequest(LogWords.of(error))
        }
    }

    // MARK: Reading the store

    /// The last analysis, when it was made, the day and the zone it's for, and what was worth logging again then.
    struct Analysed {
        /// Nil without a profile.
        var analysis: MacroAnalysis?
        var at: Date
        var day: Day
        var zone: TimeZone
        var ranking: Ranking
    }

    /// Log Again's foods and the saved meals, best first for the time they were ranked at.
    struct Ranking {
        var logAgain: [LogAgainItem]
        var meals: [MealSuggestion]
        var at: Date

        /// How long a ranking stays right as the clock moves: as long away as counts as a new visit to the Log tab, whose hour is
        /// another. An analysis follows a write here, not every visit, so the Now row is mostly made of one from before.
        static let lasts: TimeInterval = 10 * 60

        /// `suggested` is the log as the suggestions read it (`MacroApp.suggested`).
        init(_ records: MacroRecords, suggested: [FoodEntry], _ moment: Moment) {
            let around = records.entries(on: moment.today.adding(days: -1)...moment.today.adding(days: 1))
            logAgain = LogAgain.rank(suggested, now: moment.now, calendar: moment.calendar)
            meals = SavedMeals.rank(
                records.savedMeals, entries: records.foodLog.eaten, logged: around, now: moment.now, calendar: moment.calendar)
            at = moment.now
        }
    }

    /// What the last analysis is worth now, from all to nothing: of two, the later one is what's due.
    enum AnalysisDue: Comparable {
        case no
        /// Only food, a saved meal or a day's mark has changed since, food for later has come due, or it's late enough to speak of
        /// protein. The records say what's eaten and how a day is marked, so the screens are right about that already, and the rest can
        /// wait for `settle`. Or a start's first targets failed again, which `settle` and the status try once more; a page that did would
        /// find something new each time it asked.
        case settle
        /// There is none yet, or it's from before something it can't be shown without: a weigh-in or a check-in, which the targets
        /// hang on, the plan or the profile.
        case now
    }

    /// The records for a call at `moment`: read if they never were, or if something was written they don't follow, and their food
    /// split at the moment. Nothing is analysed, which is all a write needs.
    @discardableResult
    func records(at moment: Moment) throws(MacroCoreError) -> MacroRecords {
        let before = records?.own
        var held: MacroRecords
        if let records, !stale {
            held = records
        } else {
            held = try read(moment)
            stale = false
            due = .now
            search.logChanged()
        }
        if held.foodLog.isStale(at: moment.now) {
            let split = held.foodLog.at(moment.now)
            if split.eaten.count != held.foodLog.eaten.count {
                if due == .no { due = .settle }
                search.logChanged()
            }
            held.foodLog = split
        }
        // iOS analyses again when somebody's back after a while, which is how the protein still to go comes there with nothing written.
        if due == .no, let analysed, MacroAnalyst.isDueByTheHour(since: analysed.at, at: moment.now, calendar: moment.calendar) { due = .settle }
        records = held
        if let before { ownFoodsChanged(from: before) }
        return held
    }

    /// The records and an analysis for the moment's own day and zone. Only food, a saved meal and a day's mark may be newer than the
    /// analysis (`AnalysisDue.settle`): with `settling` it's made again for those too. Making it can save what it says is due, and keeps
    /// the day's scores.
    @discardableResult
    func analysed(at moment: Moment, settling: Bool = false) throws(MacroCoreError) -> (records: MacroRecords, analysed: Analysed) {
        let held = try records(at: moment)
        if let analysed, analysed.day == moment.today, analysed.zone == moment.zone, due == .no || (due == .settle && !settling) {
            catchUpOnScores(held, analysed, moment)
            return (held, analysed)
        }
        return try analyse(held, moment)
    }

    /// Reads every record.
    private func read(_ moment: Moment) throws(MacroCoreError) -> MacroRecords {
        if let failure = beforeRead?() { throw failure }
        return MacroRecords(
            profile: MacroReading.profile(try all(ProfileRecord.self)), settings: MacroReading.settings(try all(MacroSettings.self)),
            foodLog: FoodLog(sorted: MacroReading.entries(try all(FoodEntry.self)), now: moment.now),
            weighIns: MacroReading.weighIns(try all(WeighIn.self)), dayStatus: try all(DayStatus.self),
            plan: MacroReading.plan(try all(PhasePlan.self)), checkIns: MacroReading.checkIns(try all(CheckIn.self)),
            supplements: MacroReading.supplements(try all(Supplement.self)),
            supplementLogs: MacroReading.supplementLogs(try all(SupplementLog.self)), water: MacroReading.water(try all(WaterLog.self)),
            fasts: MacroReading.fasts(try all(Fast.self)),
            lifeModes: LifeModePeriod.merge([try all(LifeModeRecord.self).map(\.period)]).live, savedMeals: try all(SavedMeal.self),
            ownRecords: OwnRecords(
                foods: try all(CustomFoodRecord.self), corrections: try all(FoodCorrection.self), favorites: try all(FavoriteRecord.self)))
    }

    /// Analyses records for the moment, and saves what the analysis says is due, in the order iOS's `recompute` and `show` do:
    /// the plan's move onto the weeks, the week's check-in, then a managed plan's change; with anything saved it's analysed once
    /// more. However many records that saves, it's one step of `revision`, also when it fails after the first, and one of
    /// `analyses` when all of it is done. The last analysis stands until then.
    ///
    /// A start with its first targets still to save is tried again (`saveFirstTargets`) once the day of its tap is over, or a check-in is
    /// due. Until they're in, the check-in waits for them, and the managed plan's change with it, which is worked out as if the check-in
    /// were made.
    private func analyse(_ held: MacroRecords, _ moment: Moment) throws(MacroCoreError) -> (records: MacroRecords, analysed: Analysed) {
        let before = revision
        defer { if revision > before { revision = before + 1 } }
        var state = held

        if let plan = state.plan,
            let moved = MacroUpkeep.planOnWeeks(
                plan, stored: try get(PhasePlan.self, id: plan.id), onboarded: state.onboarded, today: moment.today,
                lifeModes: state.lifeModes)
        {
            // Written or not, the store's is the one to go by.
            _ = try save([moved], moment)
            state.plan = MacroReading.plan(try all(PhasePlan.self))
        }

        var analysis = analysis(of: state, moment)
        var waits = false
        if let found = analysis, let tapped = firstTargetsToSave,
            tapped < moment.today || MacroUpkeep.dueCheckIn(found, plan: state.plan, onboarded: state.onboarded) != nil
        {
            waits = !saveFirstTargets(moment)
            // The plan in force is the started one, before and after.
            state.checkIns = MacroReading.checkIns(try all(CheckIn.self))
            state.settings = MacroReading.settings(try all(MacroSettings.self))
            analysis = self.analysis(of: state, moment)
        }
        if !waits, let found = analysis, try saveDue(found, &state, moment) { analysis = self.analysis(of: state, moment) }
        let made = Analysed(
            analysis: analysis, at: moment.now, day: moment.today, zone: moment.zone,
            ranking: Ranking(state, suggested: suggested(state), moment))
        records = state
        analysed = made
        stale = false
        due = waits ? .settle : .no
        analyses += 1
        recordScores(state, made.analysis, moment)
        return (state, made)
    }

    /// Saves the check-in and the managed plan's change `found` has due, and reads them back into `state`. Whether that changed
    /// anything, which has to be analysed again.
    private func saveDue(_ found: MacroAnalysis, _ state: inout MacroRecords, _ moment: Moment) throws(MacroCoreError) -> Bool {
        var saved = false
        if var due = MacroUpkeep.dueCheckIn(found, plan: state.plan, onboarded: state.onboarded) {
            var written = try save([due], moment)[due.id] == .written
            // Stamped at the start of its day, it's older than a deletion made since: then it's saved from the clock. A deletion
            // from a clock ahead of this one keeps it out until then, and it's due again the next time.
            if !written, try get(CheckIn.self, id: due.id) == nil {
                due.updatedAt = moment.now
                written = try save([due], moment)[due.id] == .written
            }
            // One passed over for a later copy brings that one in.
            let stored = MacroReading.checkIns(try all(CheckIn.self))
            saved = written || stored != state.checkIns
            state.checkIns = stored
        }
        if found.managedUpdate != nil, let analysed = state.plan,
            let update = MacroUpkeep.managedUpdate(
                found, analysed: analysed, stored: try get(PhasePlan.self, id: analysed.id), onboarded: state.onboarded)
        {
            let written = try save([update], moment)[update.id] == .written
            let stored = MacroReading.plan(try all(PhasePlan.self))
            saved = saved || written || stored != state.plan
            state.plan = stored
        }
        return saved
    }

    /// The analysis iOS makes of the same records. Nil without a profile.
    func analysis(of state: MacroRecords, _ moment: Moment) -> MacroAnalysis? {
        state.macroState(moment).map { MacroAnalyst.analyse($0, calendar: moment.calendar) }
    }

    func all<Record: StoredRecord>(_ type: Record.Type) throws(MacroCoreError) -> [Record] {
        if let failure = beforeReadOf?(type) { throw failure }
        do {
            return try database.all(type)
        } catch {
            throw MacroCoreError(error)
        }
    }

    func get<Record: StoredRecord>(_ type: Record.Type, id: UUID) throws(MacroCoreError) -> Record? {
        do {
            return try database.get(type, id: id)
        } catch {
            throw MacroCoreError(error)
        }
    }

    /// When the store's copy was written, a deletion's stamp included.
    func stamp<Record: StoredRecord>(of type: Record.Type, id: UUID) throws(MacroCoreError) -> Date? {
        do {
            return try database.stamp(of: type, id: id)
        } catch {
            throw MacroCoreError(error)
        }
    }

    // MARK: Writing

    /// Saves one batch, counts the write and has the held records follow it. A failed commit writes none of it, and isn't counted.
    /// What the store did with each record, by id: one it passed over (`RecordOutcome`) isn't saved, and only this says so, which
    /// is why it can't be left unread.
    func save<Record: StoredRecord>(_ batch: [Record], _ moment: Moment) throws(MacroCoreError) -> [UUID: RecordOutcome] {
        beforeSave?(Record.self)
        let outcomes: [UUID: RecordOutcome]
        do {
            outcomes = try database.save(batch)
        } catch {
            throw MacroCoreError(error)
        }
        revision += 1
        follow(Record.self, saved: batch.filter { outcomes[$0.id] == .written }, deleted: [], moment)
        // Passed over for a copy the held records may not have: they were read before it came.
        if outcomes.values.contains(where: { $0 == .notNewer || $0 == .newerSchemaStored }) { stale = true }
        return outcomes
    }

    /// Has the held records take in a write the store has made. It can't fail: past the commit nothing may, or a tap that logged
    /// would be told it hadn't.
    private func follow<Record: StoredRecord>(_ type: Record.Type, saved: [Record], deleted: Set<UUID>, _ moment: Moment) {
        // With none held, or some already out of step, the next call reads them all.
        guard records != nil, !stale else { return }
        if type is FoodEntry.Type { search.logChanged() }
        let before = records?.own
        if let after = records?.take(type, saved: saved, deleted: deleted, now: moment.now) {
            // Never less than was due before it: a star says nothing of the food logged a moment ago.
            due = max(due, after)
        } else {
            stale = true
        }
        if let before { ownFoodsChanged(from: before) }
    }

    /// Saves check-ins, all of them in one commit, so that no Monday has the targets of before the Sunday's. The ones they replace
    /// (`CheckInSaves`) are deleted after, once the store says it wrote their day's. Stopped anywhere, no day is left without a
    /// check-in: a save that failed deletes nothing, and neither does one the store passed over, being older than its copy or its
    /// deletion of that id. Between the two writes a day has both, and the new one, stamped later than what it replaces, is in force.
    /// What the store did with each day's, by id.
    func save(_ checkIns: CheckInSaves, _ moment: Moment) throws(MacroCoreError) -> [UUID: RecordOutcome] {
        let stored = try all(CheckIn.self)
        let outcomes = try save(checkIns.saves, moment)
        let written = Set(checkIns.saves.filter { outcomes[$0.id] == .written }.map(\.day))
        let replaced = stored.filter { written.contains($0.day) && checkIns.deletes.contains($0.id) }.map(\.id)
        try delete(CheckIn.self, ids: replaced, moment)
        return outcomes
    }

    /// Deletes one batch and counts the write, as `save` does.
    func delete<Record: StoredRecord>(_ type: Record.Type, ids: [UUID], _ moment: Moment) throws(MacroCoreError) {
        guard !ids.isEmpty else { return }
        beforeDelete?(type)
        do {
            try database.delete(type, ids: ids, now: moment.now)
        } catch {
            throw MacroCoreError(error)
        }
        revision += 1
        follow(type, saved: [], deleted: Set(ids), moment)
    }
}

/// How far a handle has got with a setup. Between the settings and the end it's half done, with the person still in setup, and the next
/// finish goes on from there; after it, finishing again saves nothing.
struct SettingUp {
    /// Whether the settings are saved, which mark the person onboarded.
    var savedSettings = false

    /// Whether a finish has returned.
    var isFinished = false

    /// The weigh-in a half-done finish saved, which the next one puts right.
    var weighIn: UUID?

    /// The person's own targets it saved, the same.
    var targets: UUID?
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
