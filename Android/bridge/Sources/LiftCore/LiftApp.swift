import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SQLiteStore
import SystemCore
import SystemRecords

/// Stadig Lift's app model on Android: the store, the records read by LiftEngine's rules and their analysis. One per
/// process, used on the bridge's Swift thread (the database isn't safe to share between threads).
///
/// Kotlin asks, and gets screen JSON back (`BridgeJSON` of `AppContract.swift`'s values). Every call is given the
/// moment and the zone it is for: nothing here reads the clock or the device's zone, so the same call at the same
/// moment answers the same. The analysis is redone after every write, and when the zone passed, or the day in it, differs
/// from the one analysed.
public final class LiftApp {
    let database: RecordDatabase

    /// The writes this handle has made, from 0: records saved, and the live session's changes. A call in another zone than the
    /// last moves it too: what a screen shows can change with the zone and the day stay the same.
    var revision = 0

    /// What the store held when it was last read, and the analysis made from it. Nil until the first call needs it.
    var read: ReadState?

    /// The files this app shares with Stadig Macro, in a folder of its own, and what this handle has written of them (`LiftApp+Shared.swift`).
    let sharedFiles: SharedFiles
    var publishing = Publishing()
    /// The folder of a store in memory, which goes with the handle.
    let temporaryFolder: URL?

    // MARK: The live session

    /// The live session's file, `LiveSessionFile.name` beside the store; none for a store in memory. Kotlin never reads it.
    let liveURL: URL?
    /// Where what waits for Health Connect is written down (`keepWaiting`), beside the live file. Nil for a store in memory.
    let waitingURL: URL?
    /// What's in that file, nil until it has been read (`takeUpWaiting`).
    var keptWaiting: [HealthWriting.Kept]?

    /// The session in progress, and the numbers for the set in front of it. Both are kept here, in memory: only the session is in the
    /// file, so a handle opened again starts the draft again from the prescription (P60).
    var live: LiveSession?
    var draft = SessionDraft()
    /// When the session reached mobility and whether "Do it" was said. Kept on this handle alone, as iOS keeps it.
    var mobility = MobilityQuestion()
    /// The correction that is open and the sauna's thermometer and timer: kept here, in memory, so a screen that is made again finds them.
    var edit: EditState?
    var heat: HeatDraft?
    /// The mobility test being taken, kept as they are: what's picked or held, until it's saved.
    var test: MobilityTestDraft?
    /// What was refused of the dock's numbers, and whether Missed is asking how many.
    var dockState = DockState()
    /// The set last logged from the dock, while it still is (`DockView.logged`).
    var lastLogged: UUID?
    /// Which exercise the session's page shows, for as long as the requests go on naming it (`SessionRequest.look`). The screen's own,
    /// as on iOS: never in the file.
    var look = SessionLook()
    /// What was refused of the check-in's typed number, for the check-in it was typed in. Its draft is Kotlin's; this is kept here, in
    /// memory, as the dock's is.
    var checkInRefusals: DraftRefusals?
    /// The same of the tape's sheet, which opens over the check-in.
    var measurementRefusals: DraftRefusals?
    /// What each session this handle ended was set against, and what it taught, for its summary.
    var endings: [UUID: SummaryBaseline] = [:]
    /// Those of them no summary has asked about yet. What they taught goes by the record as it's read again, and that can fail as one ends.
    var untaught: [UUID: SessionEnding] = [:]
    /// The sessions this handle finished, each with the id of the summary it kept (nil when it kept nothing), so finishing again
    /// saves nothing more and answers the first's.
    var finished: [UUID: Finished] = [:]
    /// The summary Kotlin hasn't opened yet: of the session left past the window and closed when this handle read it, or found over.
    var pendingSummary: String?
    /// What was deleted lately and can be put back (`recordAnswerJSON`).
    var lastDeleted = LastDeleted()
    /// Every progress photo without its picture, by id, once the page has asked for them (`photosJSON`). A restore or an erase forgets it.
    var photoList: [UUID: ProgressPhoto]?
    /// A closed session's file that couldn't be removed after its record was saved: tried again on the next call.
    var staleFileRemains = false
    /// Whether the live file has been read: on the first call that has a moment (P62).
    var restored = false

    struct Finished: Equatable {
        var summary: UUID?
    }

    /// The next block's sheet: the plan on it, as it was generated, and whether it's been saved. Kept here, in memory, as iOS's sheet
    /// keeps it: Kotlin holds its id.
    var preview: BlockPreview?
    /// The next block as Program shows it before it's planned (`LiftApp+Program.swift`). Nil until it's asked for.
    var offered: OfferedBlock?
    /// History as its table has it (`LiftApp+HistoryTable.swift`). Nil until it's asked for.
    var historyTable: HistoryTable?
    /// The swaps for the block made lately, which can be put back (`PlanAnswers.swift`).
    var lastSwapped = LastSwapped()

    /// A finish of setup that this handle has begun and not ended: one that failed is made again whole, from what's answered by then.
    private struct Setup {
        /// The measurements there were before its first try. Each try goes over these: what an earlier one gave and this one doesn't
        /// was taken back.
        var measurements: [BodyMeasurements]
        /// The shared profile there was at its first try, or at the first there was one, for each try's answers to go over: by the next the
        /// file has this one's. Nil again when setup is begun again, which goes on from what's in the file then.
        var shared: SharedProfile?
        /// Whether the gym and the settings that mark the person onboarded are saved, and not yet the block: what makes the block
        /// follow, whatever the store says now (the settings are in it).
        var savedSettings = false
    }

    private var setup: Setup?

    /// The shared profile the setup under way began with, whose answers aren't asked again: nil when there was none.
    private var reusedProfile: SharedProfile?

    /// Whether a batch has been saved since the records were read, so the next call reads them again: a retry never
    /// plans from what was there before the write that did land.
    private var stale = false
    /// Whether what was saved had a day's scores in it, or the store has a day this handle hasn't read. Only then are they read again with the
    /// rest: there's a record for every day the app was opened, and five years of them took 22 ms to read on an emulator, optimized, after
    /// every write. Whatever puts records in the store some other way than `write` and `delete` (a backup restored) clears `read`
    /// instead (`forgetRecords`), and everything is read again.
    private var scoreDaysAreStale = false

    /// When each record this handle has was made, by kind and id: as `read` has it, or as this handle has saved it since. What `save`
    /// stamps a change past.
    var copies: [String: [UUID: Date]] = [:]

    /// The days' scores that couldn't be saved, tried again by each call until they are (`keepScores`), or until the day has a newer copy.
    /// Kept here, in memory: one that never gets there is a day the changes aren't measured from, and nothing a person is told of.
    private var unsavedScores: [Day: ScoreDayRecord] = [:]
    /// Whether the log has it that they couldn't be: once, not at every screen until they are.
    private var unsavedScoresLogged = false
    /// The time of the scores kept of today where they stand for now, by a clock that is wrong or was when they were kept
    /// (`ScoreDayRecord.saved(over:)`): from then on today's own are the later ones. Nothing else would have them worked out again that day.
    private var scoresStandUntil: Date?

    /// What was read from Health Connect, and how things stand with it (`LiftApp+Health.swift`).
    var health = Health()

    /// Whether the shared files are to be read again before anything else is done (`refresh`): one was taken, or Kotlin asks for it.
    var sharedIsStale = false

    /// Tests: called at the start of every read of the store; an error it returns fails that read.
    var beforeRead: (() -> LiftCoreError?)?

    /// Tests: called with each kind of record just before it's read, and can fail that read.
    var beforeReadOf: ((any StoredRecord.Type) -> LiftCoreError?)?

    /// Tests: called with the type of each batch of records just before it is saved.
    var beforeSave: ((any StoredRecord.Type) -> Void)?

    /// Opens the store: the SQLite file at `path` (made, with its folder, if it isn't there), or a database that lives
    /// as long as the handle when `inMemory`, which ignores `path`. A file a newer version of the app wrote is
    /// `.newerData` and is left as it was; anything else SQLite or the file system refuses is `.storage`.
    ///
    /// `sharedPath` is the folder of the files shared with Stadig Macro, made on the first write. It's ignored too when `inMemory`: that
    /// handle has a fresh one under the temporary folder, for as long as it lives.
    public init(path: String, sharedPath: String, inMemory: Bool) throws(LiftCoreError) {
        temporaryFolder = inMemory ? Self.temporaryFolder() : nil
        sharedFiles = Self.files(at: temporaryFolder ?? URL(fileURLWithPath: sharedPath, isDirectory: true))
        let folder = inMemory ? nil : URL(fileURLWithPath: path).deletingLastPathComponent()
        liveURL = folder?.appending(path: LiveSessionFile.name)
        waitingURL = folder?.appending(path: HealthWriting.fileName)
        do {
            database = inMemory ? try RecordDatabase.inMemory() : try RecordDatabase(url: URL(fileURLWithPath: path))
        } catch {
            throw LiftCoreError(error)
        }
    }

    deinit {
        if let temporaryFolder { try? FileManager.default.removeItem(at: temporaryFolder) }
    }

    /// Whether the person has set up, as `BridgeJSON` of an `AppStatus`.
    public func statusJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        try refresh(moment)
        return BridgeJSON.string(status(moment))
    }

    /// Today for the moment and zone given, as `BridgeJSON` of a `TodayScreen`: today's date and week, the session the
    /// block plans for it (fitted to `minutes`, none being the block's own length: 0) or the one in progress, the note under
    /// it, and the rows below: the banners, the scores, the assessment, what to do next, later today and outside the gym, and
    /// the week's questions. Before onboarding there's a week and nothing else.
    ///
    /// Asking changes nothing a person made, but it can save. The handle's first call, which this can be, does two things once, and
    /// each moves the revision: a session left open past its window is closed and its record saved (`restoreLive`), and blocks planned
    /// before weeks began on Mondays are moved to a Sunday end (`LiftReading.weekAligned`). And whenever the records are analysed, here or
    /// in any other call, the day's scores are kept (`recordScores`), which moves nothing: no screen is behind for it.
    public func todayJSON(minutes: Int32, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        guard (0...600).contains(minutes) else { throw .invalidRequest("A session isn't that many minutes") }
        try restoreLive(moment)
        let state = try current(moment)
        return BridgeJSON.string(
            TodayScreen(
                state, moment: moment, minutes: minutes == 0 ? nil : Int(minutes), live: live, stepsWaiting: stepsWaiting(state, moment),
                stepsPending: stepsPending(state, moment)))
    }

    /// Onboarding's screen for a request (an `OnboardingRequest`), as `BridgeJSON` of an `OnboardingScreen`. Nothing
    /// is saved.
    public func onboardingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: OnboardingRequest = try Self.decode(requestJSON)
        guard let step = OnboardingStep(rawValue: request.step) else { throw .invalidRequest("Unknown step '\(request.step)'") }
        let locale = Locale(identifier: request.localeID)
        let state = try current(moment)
        var records: OnboardingRecords
        if let answers = request.answers {
            records = try OnboardingRecords(answers, over: reusedProfile, today: moment.today, now: moment.now)
        } else {
            // It begins, and shows what there was now to its end: questions that come and go under somebody are worse than one that's
            // asked twice. What's typed in Stadig Macro meanwhile counts when it ends (`OnboardingRecords.end`).
            reusedProfile = state.reusableProfile
            setup?.shared = nil
            records = OnboardingRecords(reusing: reusedProfile, locale: locale, now: moment.now)
        }
        var typedInvalid = false
        if let typed = request.typed { typedInvalid = try records.apply(typed, today: moment.today) }

        // Stadig Macro's plan is the phase's answer as soon as there is one, as on iOS, or it would be asked and not used.
        let guide = OnboardingGuide(
            reusedProfile: reusedProfile != nil, nutritionPlanned: state.nutrition != nil, healthAvailable: request.healthAvailable)
        var arrived = step
        guard (-1...1).contains(request.move) else { throw .invalidRequest("A move is -1, 0 or 1") }
        // A forward move holds while the step needs an answer; a move past either end stays where it is.
        for _ in 0..<abs(request.move) {
            if request.move > 0 {
                guard OnboardingGuide.canContinue(arrived, goals: records.profile.goals), let next = guide.step(after: arrived) else { break }
                arrived = next
            } else {
                guard let before = guide.step(before: arrived) else { break }
                arrived = before
            }
        }
        return BridgeJSON.string(
            OnboardingScreen(step: arrived, guide: guide, records: records, typedInvalid: typedInvalid, today: moment.today))
    }

    /// Saves what onboarding collected (an `OnboardingAnswers`) and starts the assessment block, in the order the iOS
    /// app does: the profile and the measurements, then the gym and the settings, then the block. Returns the status
    /// after it.
    ///
    /// Finishing again makes no second block, profile, measurement or gym. A finish that failed is made again from the start, over what it
    /// did keep, so an answer put right since is the one that's kept: on this handle wherever it failed, and on the new one of an app that
    /// was closed on it if that was before the settings were saved.
    public func completeOnboarding(answersJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let answers: OnboardingAnswers = try Self.decode(answersJSON)
        var records = try OnboardingRecords(answers, over: reusedProfile, today: moment.today, now: moment.now)
        // A setup that was cut off has left copies this goes over. One that was finished hasn't: this is the same finish arriving again,
        // on a handle that didn't see the first or has made its block, and the profile may have been changed since.
        let before = try current(moment)
        var setup = self.setup ?? Setup(measurements: before.measurements)
        if !setup.savedSettings, LiftReading.onboarded(profile: before.profile, settings: before.settings) {
            return BridgeJSON.string(status(moment))
        }
        setup.shared = setup.shared ?? before.reusableProfile
        self.setup = setup
        records.end(over: setup.shared, begunWith: reusedProfile)
        try save(profile: records.profile, moment)
        try save(measured: records, over: setup.measurements, before, moment)
        try reload(moment)
        takeHeldWorkouts(moment)
        let state = try current(moment)
        var gym = OnboardingCompletion.gym(
            equipment: records.profile.equipment, unit: records.profile.units.weight, rooms: records.rooms, now: moment.now)
        if state.gymIsSaved { gym.id = state.gym.id }
        // The settings an earlier try of this finish saved don't make the person someone who had set up before it.
        let stored = setup.savedSettings ? [] : try all(LiftSettings.self)
        // Nil when the store already says the person is onboarded (a file that was set up before): nothing more to do.
        guard
            let settings = OnboardingCompletion.settings(
                records.settings, gym: gym, stored: stored, mesocycles: state.mesocycles, today: moment.today,
                now: moment.now)
        else { return BridgeJSON.string(status(moment)) }
        try save([gym])
        try save([settings])
        setup.savedSettings = true
        self.setup = setup
        try reload(moment)
        if try current(moment).mesocycles.isEmpty {
            guard let snapshot = try current(moment).snapshot else { throw .storage("No profile to plan from") }
            try startAssessment(snapshot, moment)
        }
        // Over, with a block it made or one that was there: the same finish arriving again leaves what has been changed since. Nothing is
        // read again here. All of it is saved, and a store that can't be read now is the next screen's to say.
        self.setup = nil
        reusedProfile = nil
        return BridgeJSON.string(status(moment))
    }

    /// Today's measurement with what setup was given, over the one there was `earlier`. `before` may have what a try that failed gave: this
    /// goes in its place, under its id, and with nothing given any more the day has what it had, or nothing.
    private func save(measured records: OnboardingRecords, over earlier: [BodyMeasurements], _ before: ReadState, _ moment: Moment)
        throws(LiftCoreError)
    {
        let first = earlier.last { $0.day == moment.today }
        let last = before.measurements.last { $0.day == moment.today }
        let given = OnboardingCompletion.measurements(
            weightKg: records.bodyweightKg, waistCm: records.waistCm, shouldersCm: records.shouldersCm, on: moment.today, over: first)
        if var measurements = given ?? first {
            guard given != nil || first != last else { return }
            if let last { measurements.id = last.id }
            try save([MeasurementRecord(measurements, updatedAt: moment.now)])
        } else if let last {
            try delete(MeasurementRecord.self, ids: [last.id], now: moment.now)
        }
    }

    /// Saves the assessment a person who has just set up begins with, from today. Their setup is whole then: a store this handle finds
    /// without a block later isn't one it's half way through setting up.
    func startAssessment(_ snapshot: LiftSnapshot, _ moment: Moment) throws(LiftCoreError) {
        try save([generated(.assessment, from: moment.today, snapshot, moment)])
        setup = nil
    }

    // MARK: The moment

    /// The moment a call is for and the zone it is in, which is where every day and week is read.
    struct Moment {
        let now: Date
        let zone: TimeZone
        let today: Day

        init(nowMillis: Int64, zoneID: String) throws(LiftCoreError) {
            guard let zone = TimeZone(identifier: zoneID) else { throw .unknownTimeZone(zoneID) }
            now = Date(timeIntervalSince1970: TimeInterval(nowMillis) / 1000)
            self.zone = zone
            today = Day(now, timeZone: zone)
        }

        /// When something ended that a tap at `millis` ended: the tap can be a while ago, where what it did couldn't be saved until now.
        /// Never later than now, nor before `last`, the last that happened ahead of it, whatever was done to the phone's clock meanwhile.
        /// Now, where nothing says when the tap was.
        func end(tapped millis: Int64?, after last: Date) -> Date {
            guard let millis else { return now }
            return min(now, max(last, Date(timeIntervalSince1970: TimeInterval(millis) / 1000)))
        }

        /// When what `request` logs or corrects in `live` was done, however much later it's saved. The session has got as far as that then, and
        /// a set or a Finish sent again behind it can't be from before that.
        func done(_ request: SessionRequest, in live: LiveSession) -> Date { end(tapped: request.tappedMillis, after: live.updatedAt) }
    }

    func status(_ moment: Moment) -> AppStatus {
        // Not while a finish is half done: the settings are saved and the block isn't, and a screen that read "onboarded"
        // now would leave onboarding before its retry. A store set up before this handle (no flag) reads as it is.
        let onboarded =
            read.map {
                LiftReading.onboarded(profile: $0.profile, settings: $0.settings) && !(setup?.savedSettings == true && $0.mesocycles.isEmpty)
            } ?? false
        return AppStatus(onboarded: onboarded, revision: revision, summary: pendingSummary, today: moment.today.iso)
    }

    static func decode<Value: Decodable>(_ json: String) throws(LiftCoreError) -> Value {
        do {
            return try JSONDecoder().decode(Value.self, from: Data(json.utf8))
        } catch {
            throw .invalidRequest(LogWords.of(error))
        }
    }

    // MARK: Reading the store

    /// The records as they were read, and what was made of them.
    struct ReadState {
        var profile: SharedProfile?
        var settings: LiftSettings
        var gym: Gym
        /// Whether `gym` is a stored one: the stand-in for a missing one is never asked about.
        var gymIsSaved: Bool
        var sessions: [SessionRecord]
        var activities: [ActivityLog]
        var measurements: [BodyMeasurements]
        var mobility: [MobilityResult]
        var benchmarks: [BenchmarkResult]
        var mesocycles: [Mesocycle]
        var weeks: [WeekAnswers]
        /// Both apps' that are in force, and all of them, the tombstones of those that were deleted too (`syncLifeModes`).
        var lifeModes: [LifeModePeriod] = []
        var allLifeModes: [LifeModePeriod] = []
        /// What the files shared with Stadig Macro say, and its plan of them while that says something about now, which goes by the day.
        var shared = SharedState()
        var nutrition: NutritionSummary?
        /// The hours Today's word on its fast goes by, as they were when `analysis` was made (`FastingTraining.hoursSaid`).
        var fastHours: Int?
        /// The scores of each day there are any for, as the store has them (`ScoreHistory`).
        var scoreDays: [ScoreDayRecord]
        var analysis: LiftAnalysis?
        var snapshot: LiftSnapshot?
        /// The plan rebuilt for what changed since it was made. Ask `Replan.offered` for the one to show: this doesn't know of a
        /// session running.
        var replanFound: ReplanTarget?
        /// What a session could end with in the gym of the day. Ask `HeatDose.offered` whether one is long enough.
        var heatOffer: HeatDose.Offer?
        /// The six scores and how far each has moved: what Today, Progress and Body show of them, so they agree. Nil without a profile.
        var standings: ScoreStandings?
        /// The day `analysis` is for, and the zone it was made in: an activity's day is the one where the person is.
        var analysedOn: Day
        var analysedIn: TimeZone
    }

    /// What a session done here says it was done on.
    static let deviceName = "Android"

    let catalog = ExerciseCatalog()

    /// The first read, and the analysis again once the zone or the day in it has moved on, a long fast is an hour longer, or the day's scores
    /// can be kept (`scoresStandUntil`). A zone that keeps the day moves the revision, and so does the fast, as nothing else in the status
    /// would say that the screens are out of date. (Read again after a write, they already know.) With nothing to analyse, scores that
    /// couldn't be saved are tried again, alone.
    ///
    /// Shared files that were taken and not read yet are read before anything else is done, whatever the call is for: a change saved over
    /// what was held would be later than Stadig Macro's, and nobody would hear that it took its place.
    func refresh(_ moment: Moment) throws(LiftCoreError) {
        if !stale, sharedIsStale { try readShared(moment) }
        guard let read, !stale else { return try reload(moment) }
        let scoresAreDue = scoresStandUntil.map { moment.now >= $0 } ?? false
        let fastIsLonger = FastingTraining.hoursSaid(read.nutrition?.fast, now: moment.now) != read.fastHours
        guard read.analysedOn != moment.today || read.analysedIn != moment.zone || scoresAreDue || fastIsLonger else {
            guard !unsavedScores.isEmpty else { return }
            var days = read.scoreDays
            keepScores(&days)
            self.read?.scoreDays = days
            return
        }
        // With only the scores due, nothing the offered block is planned from has changed, and no page is told: the slots it shows have to
        // be there to ask about.
        let kept = read.analysedOn == moment.today && read.analysedIn == moment.zone && !fastIsLonger ? offered : nil
        try recompute(moment)
        offered = kept
        if read.analysedIn != moment.zone || fastIsLonger { revision += 1 }
    }

    /// The analysis again, for news that isn't in the store, over the records as they are now.
    func analyseAgain(_ moment: Moment) throws(LiftCoreError) {
        guard read != nil, !stale else { return try reload(moment) }
        try recompute(moment)
    }

    /// What the store held as of the last read, analysed for the moment's day.
    func current(_ moment: Moment) throws(LiftCoreError) -> ReadState {
        try refresh(moment)
        guard let read else { throw .storage("The store was not read") }
        return read
    }

    func all<Record: StoredRecord>(_ type: Record.Type) throws(LiftCoreError) -> [Record] {
        if let failure = beforeReadOf?(type) { throw failure }
        do {
            return try database.all(type)
        } catch {
            throw LiftCoreError(error)
        }
    }

    /// One record, for a kind too big to be read with the others.
    func get<Record: StoredRecord>(_ type: Record.Type, _ id: UUID) throws(LiftCoreError) -> Record? {
        if let failure = beforeReadOf?(type) { throw failure }
        do {
            return try database.get(type, id: id)
        } catch {
            throw LiftCoreError(error)
        }
    }

    /// Reads every record again, then analyses them.
    func reload(_ moment: Moment) throws(LiftCoreError) {
        if let failure = beforeRead?() { throw failure }
        // Kept with the records they're of, once every kind has been read.
        var copies: [String: [UUID: Date]] = [:]
        func noted<Record: StoredRecord>(_ type: Record.Type) throws(LiftCoreError) -> [Record] {
            let records = try all(type)
            copies[Record.kind] = Dictionary(records.map { ($0.id, $0.updatedAt) }, uniquingKeysWith: max)
            return records
        }
        let profile = LiftReading.profile(try noted(ProfileRecord.self))
        let settings = LiftReading.settings(try noted(LiftSettings.self))
        // Blocks planned before weeks began on Mondays are moved to a Sunday end once, before they're read.
        let aligned = LiftReading.weekAligned(LiftReading.mesocycles(try all(Mesocycle.self)), today: moment.today)
        if !aligned.isEmpty { try save(aligned) }
        let scoreDays: [ScoreDayRecord]
        if let read, !scoreDaysAreStale {
            scoreDays = read.scoreDays
            copies[ScoreDayRecord.kind] = self.copies[ScoreDayRecord.kind]
        } else {
            scoreDays = try noted(ScoreDayRecord.self)
        }
        let (gym, gymIsSaved) = LiftReading.gym(
            try noted(Gym.self), settings: settings, profile: profile, units: profile?.units ?? UnitPreference())
        var state = ReadState(
            profile: profile, settings: settings, gym: gym, gymIsSaved: gymIsSaved,
            sessions: LiftReading.sessions(try noted(SessionRecord.self)),
            activities: LiftReading.activities(try noted(ActivityRecord.self)),
            measurements: LiftReading.measurements(try noted(MeasurementRecord.self)),
            mobility: LiftReading.mobility(try noted(MobilityRecord.self)),
            benchmarks: LiftReading.benchmarks(try noted(BenchmarkRecord.self)),
            mesocycles: LiftReading.mesocycles(try noted(Mesocycle.self)), weeks: LiftReading.weeks(try noted(WeekAnswers.self)),
            scoreDays: scoreDays,
            analysedOn: moment.today, analysedIn: moment.zone)
        let ownLifeModes = try noted(LifeModeRecord.self).map(\.period)
        self.copies = copies
        // After the copies are noted, which what comes in is added to.
        merge(shared: ownLifeModes, into: &state, moment)
        read = state
        sharedIsStale = false
        // What waits was made past the copy there was then, so one it isn't past is another device's, and later.
        unsavedScores = unsavedScores.filter { _, record in
            guard let copy = copies[ScoreDayRecord.kind]?[record.id] else { return true }
            return copy.wholeMilliseconds < record.updatedAt.wholeMilliseconds
        }
        stale = false
        scoreDaysAreStale = false
        try recompute(moment)
    }

    /// The records as LiftEngine's analysis and a session's lessons read them, with what Health Connect has beside them.
    func liftState(_ state: ReadState, profile: SharedProfile, _ moment: Moment) -> LiftState {
        LiftState(
            profile: profile, settings: state.settings, gym: state.gym, catalog: catalog, sessions: state.sessions,
            activities: state.activities, measurements: state.measurements, mobility: state.mobility, benchmarks: state.benchmarks,
            mesocycles: state.mesocycles, lifeModes: state.lifeModes, recovery: health.values.recovery(through: moment.today),
            steps: health.steps(on: moment.today), bodyweightKg: health.values.weight?.value, bodyweightDate: health.values.weight?.date,
            // Kept for as long as nothing else is known, so whether it's recent enough is asked each time.
            bodyFatPercent: health.values.bodyFat.flatMap { HealthWindows.bodyFat($0.value, on: $0.date, now: moment.now) },
            vo2Max: health.values.vo2Max, restingHeartRate: health.values.restingHeartRate, nutrition: state.nutrition, weeks: state.weeks,
            today: moment.today, now: moment.now)
    }

    /// Analyses the records for the moment's day, as iOS's `recompute` does. What Stadig Macro reads of it is published on the way
    /// (`publish`).
    func recompute(_ moment: Moment) throws(LiftCoreError) {
        guard var state = read else { throw .storage("The store was not read") }
        state.analysedOn = moment.today
        state.analysedIn = moment.zone
        state.nutrition = state.shared.plan?.inForce(today: moment.today, now: moment.now, timeZone: moment.zone)
        state.fastHours = FastingTraining.hoursSaid(state.nutrition?.fast, now: moment.now)
        defer { read = state }
        // Planned from what's analysed here, and read with its trust.
        offered = nil
        historyTable = nil
        guard let profile = state.profile else {
            state.analysis = nil
            state.snapshot = nil
            state.replanFound = nil
            state.heatOffer = nil
            state.standings = nil
            // Nobody's any more.
            unsavedScores = [:]
            scoresStandUntil = nil
            unsavedScoresLogged = false
            return
        }
        let input = liftState(state, profile: profile, moment)
        let analysis = Analyst.analyse(input)
        state.analysis = analysis
        let snapshot = LiftSnapshot(
            profile: profile, settings: state.settings, gym: state.gym, catalog: catalog, mesocycles: state.mesocycles, nutrition: state.nutrition,
            analysis: analysis, bodyweightKg: input.effectiveBodyweight, today: moment.today)
        state.snapshot = snapshot
        state.replanFound = Replan.target(
            current: analysis.mesocycle, block: analysis.block, upcoming: analysis.upcoming, sessions: state.sessions,
            schedule: profile.schedule, phases: state.nutrition?.plan ?? [], settings: state.settings, today: moment.today)
        state.heatOffer = HeatDose.offer(
            catalog: catalog.all, availability: snapshot.gymForToday.availability, history: analysis.heat,
            fahrenheit: LiveSessionBuilder.fahrenheit(snapshot))
        var summary = Analyst.summary(input, analysis)
        // It's made now, and the board leaves out one a month old by its own stamp, which would be the machine's clock.
        summary.updated = moment.now
        let history = recordScores(summary.stats, &state.scoreDays, moment)
        state.standings = ScoreStandings(
            lines: StatsBoard.lines(
                lift: summary, macro: state.shared.macroSummary, histories: [history] + [state.shared.macroScores].compactMap(\.self),
                today: moment.today, timeZone: moment.zone),
            today: moment.today)
        publish(&state, summary: summary, of: input, calendar: analysis.calendar, scores: history, moment)
    }

    /// Lets go of all this handle has of the records, for a restore or an erase, which puts others in their place: what was deleted,
    /// planned or typed before can't be put back, started or saved over them. It's one write. The session in progress stays.
    func forgetRecords() {
        // With none, the next call reads everything, the days' scores too, whatever was stale, and has other `copies` and analysis of it.
        read = nil
        publishing.scores = nil
        publishing.summary = nil
        publishing.calendar = nil
        publishing.weights = OwnWeights()
        unsavedScores = [:]
        unsavedScoresLogged = false
        setup = nil
        reusedProfile = nil
        preview = nil
        photoList = nil
        lastDeleted = LastDeleted()
        lastSwapped = LastSwapped()
        checkInRefusals = nil
        measurementRefusals = nil
        endings = [:]
        untaught = [:]
        health.forget()
        revision += 1
    }

    // MARK: The scores, day by day

    /// The day's scores into the store and the history all the days make, as iOS's `RecordStore.recordScores`: saved only when they change
    /// the day's record.
    private func recordScores(_ readings: [StatReading], _ days: inout [ScoreDayRecord], _ moment: Moment) -> ScoreHistory {
        // What waits to be saved is a day's last reading all the same: measured from, and not made anew while it still holds.
        let known = days.filter { unsavedScores[$0.day] == nil } + unsavedScores.values
        let (history, record) = ScoreHistory.recorded(readings, days: known, app: .liftTrack, on: moment.today, now: moment.now)
        scoresStandUntil = nil
        if let record {
            if let later = record.saved(over: known) {
                unsavedScores[later.day] = later
            } else {
                scoresStandUntil = known.first { $0.day == record.day }?.updatedAt
            }
        }
        keepScores(&days)
        return history
    }

    /// Saves the scores that wait for it, into the store and `days`. It's part of reading a screen, so it neither counts as a write, which
    /// would have every screen asked for again because it had been asked for, nor fails one: what isn't saved waits for the next call.
    private func keepScores(_ days: inout [ScoreDayRecord]) {
        guard !unsavedScores.isEmpty else { return }
        let records = Array(unsavedScores.values)
        var refusal: String?
        do {
            let outcomes = try database.save(records)
            for record in records {
                switch outcomes[record.id] {
                case .written: copies[ScoreDayRecord.kind, default: [:]][record.id] = record.updatedAt
                // A newer version of the app has kept this day, and its copy stands.
                case .newerSchemaStored: break
                // The store's copy is newer, and not one this handle has read: it's read with the rest the next time they are.
                case let outcome:
                    refusal = String(describing: outcome)
                    scoreDaysAreStale = true
                    continue
                }
                unsavedScores[record.day] = nil
                days.removeAll { $0.day == record.day }
                days.append(record)
            }
        } catch {
            refusal = LogWords.of(error)
        }
        if let refusal, !unsavedScoresLogged {
            Self.log.error("Couldn't save the day's scores, and will try again: \(refusal, privacy: .public)")
        }
        unsavedScoresLogged = refusal != nil
    }

    // MARK: Writing

    /// Saves one batch and counts the write. A failed commit writes none of it, and isn't counted. A batch the store refused (`write`) is a
    /// failed save too, with none of it written: nobody is told a change was kept when it wasn't.
    func save<Record: StoredRecord>(_ records: [Record]) throws(LiftCoreError) {
        if let refusal = try write(records) { throw refusal }
    }

    /// As `save`, but a batch the store refused is answered, not thrown.
    ///
    /// The store ignores a record older than its copy, and the phone's clock can have been set back since that was saved. So a record
    /// this handle has is stamped past the copy it has, and not past whatever the store holds: a copy this handle hasn't read (or a
    /// deletion) is one the change was made without, and it stands. The records are then read again, for the next try to start from it;
    /// the revision moves for that, as what the screens show is behind.
    func write<Record: StoredRecord>(_ records: [Record]) throws(LiftCoreError) -> LiftCoreError? {
        beforeSave?(Record.self)
        let known = copies[Record.kind] ?? [:]
        let stamped = records.map { record in
            known[record.id].map { Self.stamped(record, RecordRules.changeStamp(now: record.updatedAt, after: $0)) } ?? record
        }
        var refusal: LiftCoreError?
        do {
            try database.save(stamped, allOrNone: true)
            copies[Record.kind] = known.merging(stamped.map { ($0.id, $0.updatedAt) }) { $1 }
        } catch {
            guard case .notWritten = error else { throw LiftCoreError(error) }
            refusal = LiftCoreError(error)
        }
        revision += 1
        stale = true
        if Record.kind == ScoreDayRecord.kind { scoreDaysAreStale = true }
        return refusal
    }

    /// Saves what came in from elsewhere, each by the store's own rule for which copy is newer, and counts it as one write where any was
    /// saved. Returns those that weren't, which is no failure: the copy there is newer, and most likely one the person has deleted.
    func take<Record: StoredRecord>(_ records: [Record]) throws(LiftCoreError) -> [UUID] {
        guard !records.isEmpty else { return [] }
        beforeSave?(Record.self)
        let outcomes: [UUID: RecordOutcome]
        do {
            outcomes = try database.save(records)
        } catch {
            throw LiftCoreError(error)
        }
        let written = records.filter { outcomes[$0.id] == .written }
        if !written.isEmpty {
            for record in written { copies[Record.kind, default: [:]][record.id] = record.updatedAt }
            revision += 1
            stale = true
        }
        return records.map(\.id).filter { outcomes[$0] != .written }
    }

    /// `record` as made at `time`. A period and a profile have a time of their own inside the record, which Stadig Macro's copy of them is
    /// merged by: it's the same one.
    private static func stamped<Record: StoredRecord>(_ record: Record, _ time: Date) -> Record {
        var record = record
        record.updatedAt = time
        if var mode = record as? LifeModeRecord {
            mode.period.updatedAt = time
            return mode as? Record ?? record
        }
        if var person = record as? ProfileRecord {
            person.profile.updatedAt = time
            return person as? Record ?? record
        }
        return record
    }

    /// Deletes records and counts the write, as `save` does.
    func delete<Record: StoredRecord>(_ type: Record.Type, ids: [UUID], now: Date) throws(LiftCoreError) {
        do {
            try database.delete(type, ids: ids, now: now)
        } catch {
            throw LiftCoreError(error)
        }
        revision += 1
        stale = true
        if Record.kind == ScoreDayRecord.kind { scoreDaysAreStale = true }
    }

    /// Deletes sessions and activities together, all or none, as one write.
    func delete(_ keys: [RecordKey], now: Date) throws(LiftCoreError) {
        let kinds = Dictionary(grouping: keys, by: \.kind)
        do {
            try database.delete(kinds.map { ($0.key.type, Set($0.value.map(\.id))) }, now: now)
        } catch {
            throw LiftCoreError(error)
        }
        screensAreBehind()
    }

    /// What a screen shows isn't what the store has. The store is read again, and the revision moves so that the screens are too.
    func screensAreBehind() {
        revision += 1
        stale = true
    }

    /// Puts deleted records back as they were stored, all or none, and counts the write. One that's there already isn't written.
    func putBack(_ rows: [RecordVersion], now: Date) throws(LiftCoreError) {
        do {
            guard try database.putBack(rows, now: now) else { return }
        } catch {
            throw LiftCoreError(error)
        }
        revision += 1
        stale = true
    }

    /// The gym as changed, as iOS's `save(gym:)`: the later edit wins in the store, and the settings point at it.
    func save(gym: Gym, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        var gym = gym
        gym.updatedAt = moment.now
        try save([gym])
        if state.settings.gymID != gym.id {
            var settings = state.settings
            settings.gymID = gym.id
            settings.updatedAt = moment.now
            try save([settings])
        }
    }
}

extension LiftCoreError {
    /// A store's error as the bridge reports it: a newer file is the one Kotlin tells apart (`NewerData`), and everything else
    /// is `.storage`, with the store's own words for the log.
    init(_ error: SystemStoreError) {
        switch error {
        case .newerDatabase: self = .newerData
        default: self = .storage(String(describing: error))
        }
    }
}
