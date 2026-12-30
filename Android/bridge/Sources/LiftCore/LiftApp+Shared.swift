import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import Synchronization
import SystemCore
import SystemRecords

#if canImport(Android)
import Android
#endif

// The files Stadig Lift and Stadig Macro share. There's no App Group on Android, so each app has a folder of its own with a copy of every
// file, and takes what the other writes over its copy (`SharedExchange`). Kotlin carries the bytes and knows nothing of what's in them.
//
// Read and published as iOS's `readShared` and `publish` do, with two differences. A file that can't be written holds up none of the
// others and is tried again at the next analysis, where iOS gives up at the first. And none of it is a write of the person's: it's part
// of reading a screen, so it doesn't move the revision, and a file or a store that refuses it fails no screen.

extension LiftApp {
    /// What Stadig Macro has a hand in, as the files have it, whatever their age. Nil for one that's missing, damaged or from a newer app.
    struct SharedState: Equatable {
        var plan: NutritionSummary?
        var profile: SharedProfile?
        var macroSummary: AppSummary?
        var macroScores: ScoreHistory?
    }

    /// What this handle has put in the files, and how that went.
    struct Publishing {
        /// As last written, without the summary's and the calendar's own dates: only what changes is written again. Nil until it has been.
        var scores: ScoreHistory?
        var summary: AppSummary?
        var calendar: SystemCalendar?
        /// How many of its own writes Stadig Macro hasn't had from this handle (`sharedWrites`).
        var writes: Int64 = 0
        /// What the log has already heard couldn't be kept or written, by path: once, not at every screen until it can.
        var refused: Set<String> = []
        /// The sessions as they may be published.
        var weights = OwnWeights()
    }

    /// The sessions with no body weight in them that was read. A set keeps the one there was when it was logged: what the person had typed,
    /// LiftEngine's guess where they had typed none, or what the phone's health data had. Nothing says which it was. So any number that's
    /// neither of the first two is taken to be read, an iPhone's from a backup too, and gives way to what they had typed by that day.
    ///
    /// It's only for a lift that has the body in its load, since nothing goes by it in any other. What's stored stays as it is.
    struct OwnWeights {
        private struct Typed: Equatable {
            var day: Day
            var kg: Double
        }

        /// What it was last asked for and what came of it: every write asks, and few have changed a set or a weight.
        private var last: (sessions: [SessionRecord], typed: [Typed], sex: BiologicalSex, own: [SessionRecord])?

        mutating func sessions(of input: LiftState, catalog: ExerciseCatalog) -> [SessionRecord] {
            let typed = input.measurements.compactMap { one in one.weightKg.map { Typed(day: one.day, kg: $0) } }.sorted { $0.day < $1.day }
            if let last, last.typed == typed, last.sex == input.profile.sex, last.sessions == input.sessions { return last.own }
            func guess(_ sex: BiologicalSex) -> Double {
                var nobody = input
                (nobody.measurements, nobody.bodyweightKg, nobody.profile.sex) = ([], nil, sex)
                return nobody.effectiveBodyweight
            }
            // Each sex's guess: they may have changed that since.
            let own = Set(typed.map(\.kg) + BiologicalSex.allCases.map(guess))
            var hasBody: [String: Bool] = [:]
            func isRead(_ set: LoggedSet) -> Bool {
                guard let kg = set.bodyweightKg, !own.contains(kg) else { return false }
                if let known = hasBody[set.exerciseID] { return known }
                let has = [.bodyweightPlus, .assisted].contains(catalog.resolve(set.exerciseID).loadBasis)
                hasBody[set.exerciseID] = has
                return has
            }
            var sessions = input.sessions
            for index in sessions.indices where sessions[index].exercises.contains(where: { $0.sets.contains(where: isRead) }) {
                let day = sessions[index].day
                let kg = typed.last { $0.day <= day }?.kg ?? guess(input.profile.sex)
                for log in sessions[index].exercises.indices {
                    for set in sessions[index].exercises[log].sets.indices where isRead(sessions[index].exercises[log].sets[set]) {
                        sessions[index].exercises[log].sets[set].bodyweightKg = kg
                    }
                }
            }
            last = (input.sessions, typed, input.profile.sex, sessions)
            return sessions
        }
    }

    // MARK: Between the apps

    /// One file as Stadig Macro serves it, into this app's folder by `SharedExchange.take`. Whether anything on disk changed. What isn't
    /// taken is no error: false, and a line in the log where it's one this app can't read. `.storage` when the disk refuses.
    ///
    /// Nothing is read of it yet: `readSharedJSON` does that, once every file is in, or whatever call comes before it (`refresh`).
    public func takeShared(path: String, file: [UInt8], nowMillis: Int64) throws(LiftCoreError) -> Bool {
        let now = Date(timeIntervalSince1970: TimeInterval(nowMillis) / 1000)
        let taken: SharedExchange.Taken
        do {
            taken = try SharedExchange.take(Data(file), at: path, from: .macroTrack, into: sharedFiles, by: .liftTrack, now: now)
        } catch {
            throw .storage("Couldn't take a shared file: \(LogWords.of(error))")
        }
        switch taken {
        case .written:
            sharedIsStale = true
            return true
        case .merged:
            sharedIsStale = true
            // The list of them all is this app's own writing, which Stadig Macro hasn't seen.
            publishing.writes += 1
            return true
        case .same, .older: return false
        case .newerSchema:
            Self.log.notice("Left \(path, privacy: .public) with Stadig Macro, which is newer than this app")
            return false
        case .refused:
            Self.log.error("Stadig Macro's \(path, privacy: .public) wasn't taken: not one it hands over, too large or damaged")
            return false
        }
    }

    /// What Stadig Macro shares, read again after `takeShared`, as `BridgeJSON` of an `AppStatus`: its revision is one on if anything the
    /// screens show has changed, and the same when nothing has.
    public func readSharedJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        sharedIsStale = true
        try refresh(moment)
        // Read with something missing, they aren't done with: Kotlin is to hand them over again.
        guard !sharedIsStale else { throw .storage("Couldn't read this app's own life modes") }
        return BridgeJSON.string(status(moment))
    }

    /// How many shared files this handle has written that Stadig Macro hasn't had from it, from 0. What came from Stadig Macro as it is
    /// doesn't count, nor does a file only it writes that a backup brought back.
    public func sharedWrites() -> Int64 { publishing.writes }

    /// The files Stadig Macro takes from this app, as they are now.
    func servedFiles() -> [String: Data] { sharedFiles.allFiles().filter { SharedExchange.served(by: .liftTrack).contains($0.key) } }

    /// What was taken and not read yet, into the store: an illness, or an edit of the profile. Until then it's in the files alone, and a
    /// backup's can take their place. What's held stays as it was, so that the next reading finds it new all the same.
    func keepTaken(_ moment: Moment) throws(LiftCoreError) {
        guard var state = read else { return try reload(moment) }
        merge(shared: try all(LifeModeRecord.self).map(\.period), into: &state, moment)
    }

    // MARK: Reading

    /// The files over what's held of them, and the analysis again, with the revision one on, if any of it is something the screens show.
    ///
    /// A store that can't give its life modes doesn't fail the call this comes before, which may be a save: the ones held stand for them,
    /// and the files stay to be read again. The profile's a save goes over is in what was read all the same.
    func readShared(_ moment: Moment) throws(LiftCoreError) {
        guard var state = read else { return }
        let before = state
        var own: [LifeModePeriod]?
        var refusal: String?
        do {
            own = try all(LifeModeRecord.self).map(\.period)
        } catch {
            refusal = String(describing: error)
        }
        told("own \(LifeModeRecord.kind)", refusal, "read this app's own life modes")
        merge(shared: own ?? state.allLifeModes, into: &state, moment)
        read = state
        sharedIsStale = own == nil
        guard state.shared != before.shared || state.lifeModes != before.lifeModes || state.profile != before.profile else { return }
        try recompute(moment)
        revision += 1
    }

    /// What the files say, put into `state` beside the store's records, `own` among them: this app's copies of the life modes.
    func merge(shared own: [LifeModePeriod], into state: inout ReadState, _ moment: Moment) {
        state.shared = SharedState(
            plan: sharedFiles.read(.nutrition), profile: sharedProfile(over: state.profile, moment),
            macroSummary: sharedFiles.read(.summary(.macroTrack)), macroScores: sharedFiles.read(.scores(.macroTrack)))
        state.allLifeModes = syncLifeModes(own, moment)
        state.lifeModes = LiftReading.lifeModesInForce(state.allLifeModes)
        adoptProfile(in: &state)
    }

    /// Life modes from both apps: the shared file and this app's `own` copies as one, tombstones too, the newest edit or delete of each
    /// (`LifeModePeriod.synced`). What came from elsewhere is kept in the store, in one transaction, so that an injury never goes with a
    /// file, and the list goes back to the file when that's behind. Cut off between the two, or refused by either, the rest is done by the
    /// next read. The periods count all the same: they're in what was read.
    private func syncLifeModes(_ own: [LifeModePeriod], _ moment: Moment) -> [LifeModePeriod] {
        let sync = LifeModePeriod.synced(file: sharedFiles.read(.lifeModes) ?? [], own: own)
        keep(sync.arrived.map(LifeModeRecord.init))
        if sync.fileIsBehind {
            publish(.lifeModes) { files, key throws in
                try files.write(sync.merged, to: key, by: .liftTrack, now: moment.now, pastTheCopy: true)
                return true
            }
        }
        return sync.merged
    }

    /// The shared profile, with this app's `own` number where the file has one nobody could have (a height of 1.8, a year not here yet):
    /// it's no news of the person, and what was right before it stays, here and in the file when this app next writes it. A number that's
    /// missing is one somebody took out.
    private func sharedProfile(over own: SharedProfile?, _ moment: Moment) -> SharedProfile? {
        guard var profile = sharedFiles.read(.profile) else { return nil }
        // Read, a profile has none in place of a height that can't be, so what was written is asked for beside it.
        let key = SharedKey<WrittenHeight>(path: SharedKey.profile.path, schemaVersion: SharedProfile.schemaVersion)
        if profile.heightCm == nil, sharedFiles.read(key)?.heightCm != nil { profile.heightCm = own?.heightCm }
        if let year = profile.birthYear, !SharedProfile.plausibleBirthYears(on: moment.today).contains(year) { profile.birthYear = own?.birthYear }
        return profile
    }

    /// The height as a profile's file has it, whatever it is.
    private struct WrittenHeight: Codable {
        var heightCm: Double?
    }

    /// The profile as Stadig Macro last changed it, taken up in place of this app's own once the person is set up, as Stadig Macro takes up
    /// Stadig Lift's. It isn't an edit: who made it and its dates stay as they came, and nothing of it goes back. The training days and the
    /// classes stay this app's: it alone edits them, and a copy with others in it was made without them (`SharedProfile.sharing`, which
    /// puts them back in the file). But they come along in one that Stadig Lift wrote itself: it's an edit from before the app was installed
    /// again, that Stadig Macro kept, and later than the backup this app's own came from.
    private func adoptProfile(in state: inout ReadState) {
        let onboarded = LiftReading.onboarded(profile: state.profile, settings: state.settings)
        guard let own = state.profile, var theirs = state.shared.profile?.adopted(over: own, onboarded: onboarded) else { return }
        if sharedFiles.envelope(.profile)?.writtenBy != .liftTrack {
            theirs.schedule = own.schedule
            theirs.recurring = own.recurring
        }
        var known = own
        known.updatedAt = theirs.updatedAt
        // The file is later than the store when this app has put its days back in it, and says nothing new.
        guard theirs != known else { return }
        state.profile = theirs
        keep([ProfileRecord(theirs)])
    }

    /// Saves the profile as changed here, stamped past the shared copy as well as this app's own: with the phone's clock set back since,
    /// one that wasn't would give way to the copy it was made from.
    func save(profile: SharedProfile, _ moment: Moment) throws(LiftCoreError) {
        var profile = profile
        let copies = [read?.profile?.updatedAt, read?.shared.profile?.updatedAt].compactMap(\.self).map(\.asStamp)
        profile.updatedAt = RecordRules.changeStamp(now: moment.now, after: copies.max())
        try save([ProfileRecord(profile)])
    }

    /// Saves what came from the other app. It isn't a write of this handle's, and it isn't lost if it fails: the files have it. A life mode
    /// is tried again at the next read, and the profile when the store is next read whole: until then what was read has it.
    private func keep<Record: StoredRecord>(_ arrived: [Record]) {
        guard !arrived.isEmpty else { return }
        var refusal: String?
        do {
            let outcomes = try database.save(arrived)
            for record in arrived {
                switch outcomes[record.id] {
                case .written: copies[Record.kind, default: [:]][record.id] = record.updatedAt
                case let outcome: refusal = outcome.map { "\($0)" } ?? "no answer"
                }
            }
        } catch {
            refusal = LogWords.of(error)
        }
        told(Record.kind, refusal, "keep what came in")
    }

    // MARK: Publishing

    /// `summary` as it would be of the same person with nothing read from the phone's health data: neither the values nor other apps'
    /// workouts, nor what's counted or worded from them. Only the scores stay as they are, which are this app's own work. It takes an
    /// analysis without them, since they're in more than their own fields: the strength has the body weight it goes by, the tiredness has
    /// the nights, and a workout can be a class or keep a quest away. A workout that an iPhone's backup brought is left out too; nothing says
    /// which phone it's from. `sessions` are the person's with their own weights in them (`OwnWeights`), which may be all there is to change:
    /// a read one stays in the sets when Health Connect is disconnected.
    static func withoutHealth(_ summary: AppSummary, of input: LiftState, sessions: [SessionRecord]) -> AppSummary {
        var own = input
        own.sessions = sessions
        own.activities.removeAll { HealthWorkouts.healthID($0) != nil }
        guard
            own.sessions != input.sessions || own.activities.count != input.activities.count || !input.recovery.isEmpty || !input.steps.isEmpty
                || input.bodyweightKg != nil || input.bodyFatPercent != nil || input.vo2Max != nil || input.restingHeartRate != nil
        else { return summary }
        (own.recovery, own.steps) = ([], [])
        (own.bodyweightKg, own.bodyweightDate, own.bodyFatPercent, own.vo2Max, own.restingHeartRate) = (nil, nil, nil, nil, nil)
        var published = Analyst.summary(own, Analyst.analyse(own))
        published.updated = summary.updated
        published.stats = summary.stats
        return published
    }

    /// What Stadig Macro reads of this app, after an analysis of `input`: the scores day by day, the summary, the calendar and the profile,
    /// each written only when it changes and each by itself.
    func publish(
        _ state: inout ReadState, summary: AppSummary, of input: LiftState, calendar: SystemCalendar, scores: ScoreHistory, _ moment: Moment
    ) {
        // Nothing that was read from Health Connect goes along. There each app is allowed kinds of its own, so one doesn't hand the other what
        // that one wasn't allowed. On iOS it does (agent-docs/decisions.md); to do as iOS, publish `summary` as it came.
        let sessions = publishing.weights.sessions(of: input, catalog: catalog)
        var (summary, calendar) = (Self.withoutHealth(summary, of: input, sessions: sessions), calendar)
        // Without their dates: compared with what was last written here, then with the files (after a launch), so that "updated" moves only
        // when something did.
        summary.updated = .distantPast
        calendar.updated = .distantPast
        if !scores.isEmpty, scores != publishing.scores {
            let done = publish(.scores(.liftTrack)) { files, key throws in
                if files.read(key) == scores { return false }
                try files.write(scores, to: key, by: .liftTrack, now: moment.now, pastTheCopy: true)
                return true
            }
            if done { publishing.scores = scores }
        }
        if summary != publishing.summary {
            let done = publish(.summary(.liftTrack)) { files, key throws in
                try files.writeIfChanged(summary, to: key, by: .liftTrack, stamp: \.updated, now: moment.now, pastTheCopy: true)
            }
            if done { publishing.summary = summary }
        }
        if calendar != publishing.calendar {
            let done = publish(.calendar) { files, key throws in
                try files.writeIfChanged(calendar, to: key, by: .liftTrack, stamp: \.updated, now: moment.now, pastTheCopy: true)
            }
            if done { publishing.calendar = calendar }
        }
        if let profile = shareable(state, moment) {
            let done = publish(.profile) { files, key throws in
                try files.write(profile, to: key, by: .liftTrack, now: moment.now, pastTheCopy: true)
                return true
            }
            if done { state.shared.profile = profile }
        }
    }

    /// The profile the file should have: this app's own where it's the later, which is an edit made here (iOS writes the file as it saves
    /// one), and otherwise the file's with this app's days and classes put back (`SharedProfile.sharing`). Nil when the file is right.
    private func shareable(_ state: ReadState, _ moment: Moment) -> SharedProfile? {
        guard let own = state.profile else { return nil }
        if let file = state.shared.profile, own.updatedAt.asStamp > file.updatedAt.asStamp { return own }
        let stamp = RecordRules.changeStamp(now: moment.now, after: state.shared.profile?.updatedAt)
        return own.sharing(over: state.shared.profile, writtenBy: sharedFiles.envelope(.profile)?.writtenBy, now: stamp)
    }

    /// Writes one file, or finds that it needn't be: whether it's as it should be. A failure is the log's, once, and the next analysis
    /// tries again.
    @discardableResult
    private func publish<T>(_ key: SharedKey<T>, _ write: (SharedFiles, SharedKey<T>) throws -> Bool) -> Bool {
        var refusal: String?
        do {
            if try write(sharedFiles, key) { publishing.writes += 1 }
        } catch {
            refusal = LogWords.of(error)
        }
        told(key.path, refusal, "write \(key.path)")
        return refusal == nil
    }

    /// Tells the log once of what couldn't be done, until it could. What it's told is an app's own file names and kinds of record, and
    /// `LogWords`' account of the refusal.
    private func told(_ name: String, _ refusal: String?, _ what: String) {
        guard let refusal else {
            publishing.refused.remove(name)
            return
        }
        guard publishing.refused.insert(name).inserted else { return }
        Self.log.error("Couldn't \(what, privacy: .public), and will try again: \(refusal, privacy: .public)")
    }

    // MARK: The folder

    /// The files at `folder`, where only this app writes. What can't be read of them is in the log, by its path and the kind of trouble,
    /// and once: every analysis reads them, and finds the same.
    static func files(at folder: URL, tell: @escaping @Sendable (SharedFileProblem) -> Void = tellLog) -> SharedFiles {
        let told = Told()
        return SharedFiles(directory: folder, access: .direct) { problem in
            if told.isNew(problem) { tell(problem) }
        }
    }

    private static let tellLog: @Sendable (SharedFileProblem) -> Void = { problem in
        switch problem {
        case .unreadable(let path, let kind): log.error("Couldn't read the shared \(path, privacy: .public): \(kind, privacy: .public)")
        case .newerSchema(let path, let onDisk, let known):
            log.notice("The shared \(path, privacy: .public) is in schema \(onDisk), and this app knows \(known)")
        }
    }

    /// What the log has been told of the files. Behind a lock, since `SharedFiles` may be used from any thread.
    private final class Told: Sendable {
        private let problems = Mutex<Set<SharedFileProblem>>([])

        func isNew(_ problem: SharedFileProblem) -> Bool { problems.withLock { $0.insert(problem).inserted } }
    }

    /// Where a launch that keeps nothing has its files: a folder of its own under the temporary one, named for this process. Those that
    /// earlier launches left go first.
    static func temporaryFolder() -> URL {
        let manager = FileManager.default
        let all = manager.temporaryDirectory.appending(path: "stadig-lift-shared", directoryHint: .isDirectory)
        for name in (try? manager.contentsOfDirectory(atPath: all.path(percentEncoded: false))) ?? [] {
            // One that runs still has its own: two test runs on one Mac share the temporary folder.
            guard let process = Int32(name.prefix { $0 != "-" }), kill(process, 0) != 0, errno == ESRCH else { continue }
            try? manager.removeItem(at: all.appending(path: name))
        }
        return all.appending(path: "\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)", directoryHint: .isDirectory)
    }
}

extension LiftApp.ReadState {
    /// The shared profile, for a setup to go on from. Not one that a setup here left in the file as it was cut off, whose answers are asked
    /// again; one of Stadig Lift's from before it was installed again is.
    var reusableProfile: SharedProfile? { shared.profile.flatMap { profile == nil || $0.createdBy != .liftTrack ? $0 : nil } }
}
