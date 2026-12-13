import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// The live session on Android: `LiftApp` holds it, its draft and its file, and answers every request with the whole session
// screen. The rules are LiftEngine's (`LiveSession`, `SessionDraft`, `SessionEntry`, `MobilityQuestion`, `StartingLoad`,
// `SessionEnding`, `LiveSessionFile`), moved out of iOS's app model in Tasks 1 to 4; what is here is the order they are called in.
//
// A request works on copies: the session, the draft and the mobility question are values, so a request that fails (the screen
// can't be built, the file can't be written) leaves what this handle holds as it was. The file is written before the call
// returns (P59), and holds the session alone: the draft starts again from the prescription when a handle opens it (P60).

extension LiftApp {
    /// The session after a request (a `SessionRequest`), as `BridgeJSON` of a `LiveSessionScreen`. Every change is in the live
    /// file before this returns; a request about a set that isn't in front changes nothing (P63).
    public func sessionJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: SessionRequest = try Self.decode(requestJSON)
        guard let action = SessionAction(rawValue: request.action) else {
            throw .invalidRequest("Unknown session action '\(request.action)'")
        }
        let ended = try restoreLive(moment)
        return BridgeJSON.string(try perform(action, request, ended: ended, moment))
    }

    /// Finishes the session the request names (a `FinishRequest`), as `BridgeJSON` of a `FinishResult`. Saves the record when it
    /// keeps (`SessionEnding.keeps`), then removes the file. A second finish of the same session saves nothing more and answers
    /// the first's summary id, whatever its time.
    public func finishSession(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: FinishRequest = try Self.decode(requestJSON)
        guard let id = UUID(uuidString: request.sessionID) else { throw .invalidRequest("Not an id: '\(request.sessionID)'") }
        var joints: [Joint] = []
        for raw in request.joints {
            guard let joint = Joint(rawValue: raw) else { throw .invalidRequest("Unknown joint '\(raw)'") }
            joints.append(joint)
        }
        try restoreLive(moment)
        let summary = try finish(
            id, feedback: SessionFeedback(soreness: request.soreness, jointPain: joints, energy: request.energy), moment)
        return BridgeJSON.string(FinishResult(status: status(moment), summaryID: summary?.uuidString))
    }

    /// A finished session's summary, as `BridgeJSON` of a `SummaryScreen`: with this handle's baseline and lessons when it has
    /// them, else what the stored record says (P75). Clears `AppStatus.summary` for that id.
    public func summaryJSON(sessionID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        guard let id = UUID(uuidString: sessionID) else { throw .invalidRequest("Not an id: '\(sessionID)'") }
        try restoreLive(moment)
        let state = try current(moment)
        guard let record = state.sessions.first(where: { $0.id == id }) else { throw .invalidRequest("No finished session \(sessionID)") }
        guard let analysis = state.analysis else { throw .storage("No analysis to read a summary from") }
        let screen = try SummaryScreen(
            record: record, baseline: endings[id], earlier: state.sessions, analysis: analysis, unit: state.gym.unit, catalog: catalog)
        if pendingSummary == id.uuidString { pendingSummary = nil }
        return BridgeJSON.string(screen)
    }

    // MARK: Requests

    /// What a request is asked to do.
    enum SessionAction: String {
        case show, start, load, reps, typeLoad, typeReps, startTimer, log, logTimed, undo, restLess, restMore, restSkip
        case mobilityDo, mobilitySkip, discard
    }

    /// The session, draft and mobility question as a request works on them, and what it did.
    struct Working {
        var live: LiveSession?
        var draft: SessionDraft
        var mobility: MobilityQuestion
        /// The session changed: it is written to the file and moves the revision.
        var changed = false
        var typedInvalid = false
        /// The session this request discarded.
        var discarded: UUID?
    }

    /// What a request is worked out against: the snapshot, its analysis and what a set is logged against.
    struct Context {
        let snapshot: LiftSnapshot
        let analysis: LiftAnalysis
        let environment: SessionEnvironment
        let gymToday: Gym

        func increments(for exercise: Exercise) -> GymIncrements { gymToday.increments(for: exercise) }
    }

    private func context(_ state: ReadState) throws(LiftCoreError) -> Context {
        guard let snapshot = state.snapshot, let analysis = state.analysis, let environment = snapshot.environment() else {
            throw .storage("No profile to run a session from")
        }
        return Context(snapshot: snapshot, analysis: analysis, environment: environment, gymToday: snapshot.gymForToday)
    }

    private func perform(_ action: SessionAction, _ request: SessionRequest, ended: UUID?, _ moment: Moment) throws(LiftCoreError)
        -> LiveSessionScreen
    {
        let state = try current(moment)
        var work = Working(live: live, draft: draft, mobility: mobility)
        // Nothing to run a session from until a person has set up: the screen says there is no session.
        let context = work.live == nil && action != .start ? nil : try self.context(state)

        switch action {
        case .show:
            break
        case .start:
            guard work.live == nil else { break }
            let context = try self.context(state)
            if let minutes = request.minutes, !(1...600).contains(minutes) { throw .invalidRequest("\(minutes) minutes isn't a session") }
            guard let plan = context.snapshot.plan(minutes: request.minutes) else { break }
            work.live = LiveSession(plan: plan, device: "Android", now: moment.now)
            work.draft = SessionDraft()
            work.changed = true
        case .discard:
            work.discarded = work.live?.id
            work.live = nil
            work.changed = work.discarded != nil
        case .restLess, .restMore, .restSkip:
            guard var live = work.live, live.activeRest(now: moment.now) != nil else { break }
            switch action {
            // No clamp: a rest with under fifteen seconds left ends, as on iOS.
            case .restLess: live.extendRest(by: -15, now: moment.now)
            case .restMore: live.extendRest(by: 15, now: moment.now)
            default: live.endRest(now: moment.now)
            }
            work.live = live
            work.changed = true
        case .mobilityDo:
            guard work.mobility.asks(work.live) else { break }
            work.mobility.accept(work.live)
        case .mobilitySkip:
            guard work.mobility.asks(work.live), var live = work.live else { break }
            live.skipMobility(now: moment.now)
            work.live = live
            work.changed = true
        case .undo:
            try undo(request, &work, context, moment)
        case .load, .reps, .typeLoad, .typeReps, .startTimer, .log, .logTimed:
            try edit(action, request, &work, context, moment)
        }

        if work.changed { work.mobility.note(work.live) }
        if let context { prepareDraft(&work, context, moment) }

        // The screen first, then the file, then what this handle holds: a screen that can't be built or a file that can't be
        // written leaves it all as it was.
        var view: LiveView?
        if let live = work.live, let context {
            view = try LiveSessionBuilder(
                live: live, draft: work.draft, mobility: work.mobility, snapshot: context.snapshot, analysis: context.analysis, moment: moment
            ).view()
        }
        if work.changed { try writeLive(work.live) }
        live = work.live
        draft = work.draft
        mobility = work.mobility
        if let discarded = work.discarded { finished[discarded] = Finished(summary: nil) }
        if work.changed { revision += 1 }
        return LiveSessionScreen(status: status(moment), live: view, ended: ended?.uuidString, typedInvalid: work.typedInvalid)
    }

    /// The set in front, when the request is about it and its dock is the logger: a set that isn't in front, or a dock showing the
    /// rest or the mobility question, changes nothing.
    private func setInFront(_ request: SessionRequest, _ work: Working, _ moment: Moment) -> (item: Int, set: Int)? {
        guard let live = work.live, let position = live.current, let setID = request.setID,
            live.items[position.item].sets[position.set].id.uuidString == setID,
            request.itemID.map({ $0 == live.items[position.item].id.uuidString }) ?? true,
            live.activeRest(now: moment.now) == nil, !work.mobility.asks(live)
        else { return nil }
        return position
    }

    /// The draft's changes and the logging of the set in front.
    private func edit(
        _ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ context: Context?, _ moment: Moment
    ) throws(LiftCoreError) {
        guard let context, let position = setInFront(request, work, moment), var live = work.live else { return }
        let item = live.items[position.item]
        let set = item.sets[position.set]
        let exercise = context.snapshot.catalog.resolve(item.exerciseID)
        let controls = LiveSessionBuilder.controls(of: item, exercise: exercise)
        let increments = context.increments(for: exercise)
        let unit = context.snapshot.gym.unit
        switch action {
        case .load, .typeLoad:
            guard controls == .strength, exercise.loadBasis != .none else { return }
            if action == .load {
                work.draft.setLoad(increments.step(work.draft.loadKg, direction: try Self.direction(request.step)))
            } else if let typed = request.text.flatMap({ TypedNumber.decimal($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                let kg = SessionEntry.load(typed, unit: unit)
            {
                work.draft.setLoad(kg)
            } else {
                work.typedInvalid = true
            }
        case .reps, .typeReps:
            guard controls == .strength else { return }
            if action == .reps {
                work.draft.stepReps(by: try Self.direction(request.step))
            } else if let typed = request.text.flatMap({ TypedNumber.whole($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                let reps = SessionEntry.reps(typed)
            {
                work.draft.reps = reps
            } else {
                work.typedInvalid = true
            }
        case .startTimer:
            guard controls == .timed, work.draft.timerStart == nil else { return }
            work.draft.timerStart = moment.now
        case .log:
            guard controls == .strength else { return }
            var rating: SetRating?
            if set.prescription.kind.isRated {
                guard let raw = request.rating else { throw .invalidRequest("A set that is rated needs a rating") }
                guard let named = SetRating(rawValue: raw) else { throw .unknownRating(raw) }
                rating = named
            }
            var draft = work.draft
            if let picked = request.reps {
                guard let reps = SessionEntry.reps(picked) else { throw .invalidRequest("\(picked) reps isn't a count") }
                draft.reps = reps
            }
            // The parts filled in for the set in front belong to it; another set logs as planned.
            let (reps, load, parts) = draft.logArguments(for: set, basis: exercise.loadBasis)
            live.log(
                item: position.item, set: position.set, reps: reps, loadKg: load, rating: rating, parts: parts,
                environment: context.environment, now: moment.now)
            work.draft = draft
            work.live = live
            work.changed = true
        case .logTimed:
            guard controls == .timed else { return }
            let seconds = work.draft.timedSeconds(set.prescription, now: moment.now)
            live.log(
                item: position.item, set: position.set, reps: set.prescription.targetReps, loadKg: nil, rating: nil, seconds: seconds,
                environment: context.environment, now: moment.now)
            work.draft.timerStart = nil
            work.live = live
            work.changed = true
        default:
            return
        }
    }

    private static func direction(_ step: Int?) throws(LiftCoreError) -> Int {
        guard let step, step == -1 || step == 1 else { throw .invalidRequest("A step is -1 or 1, not \(step.map(String.init) ?? "missing")") }
        return step
    }

    /// Takes back the set just logged, with its numbers in the draft so logging it again is one tap.
    private func undo(_ request: SessionRequest, _ work: inout Working, _ context: Context?, _ moment: Moment) throws(LiftCoreError) {
        guard let context, var live = work.live, let undoable = live.undoableSet else { return }
        let before = live.items[undoable.item].sets[undoable.set]
        if let setID = request.setID, setID != before.id.uuidString { return }
        guard live.undoLastSet(now: moment.now) else { return }
        let exercise = context.snapshot.catalog.resolve(live.items[undoable.item].exerciseID)
        work.draft.undone(
            set: before, logged: undoable.logged, prescription: live.items[undoable.item].sets[undoable.set].prescription,
            increments: context.increments(for: exercise))
        work.live = live
        work.changed = true
    }

    /// Fills the draft for the set the logger shows, from its prescription and where its load starts: iOS does it as the logger
    /// appears, after a rest and not during it, since ending a rest early works the next set's reps out again.
    private func prepareDraft(_ work: inout Working, _ context: Context, _ moment: Moment) {
        guard let live = work.live, let position = live.current, live.activeRest(now: moment.now) == nil, !work.mobility.asks(live) else {
            return
        }
        let item = live.items[position.item]
        let set = item.sets[position.set]
        let exercise = context.snapshot.catalog.resolve(item.exerciseID)
        let increments = context.increments(for: exercise)
        let startingLoad = StartingLoad.forSet(
            set, at: position.set, of: item, exercise: exercise, increments: increments,
            lastLoadKg: context.analysis.history[exercise.id]?.last?.loadKg, bodyweightKg: context.snapshot.bodyweightKg,
            profile: context.snapshot.profile, gymUnit: context.snapshot.gym.unit)
        work.draft.prepare(set, startingLoad: startingLoad, increments: increments)
    }

    // MARK: The file

    /// Writes the session, or removes the file for none. A failure is `.storage`, and what this handle holds is as it was.
    func writeLive(_ session: LiveSession?) throws(LiftCoreError) {
        guard let liveURL else { return }
        do {
            try LiveSessionFile.write(session, to: liveURL)
            staleFileRemains = false
        } catch {
            Self.log.error("Couldn't save the session in progress: \(error.localizedDescription)")
            throw .storage("Couldn't save the session in progress: \(error.localizedDescription)")
        }
    }

    /// Removes the live file of a session that is over. A failure is logged and tried again on the next call: by now the record
    /// is saved, and throwing would keep the app from opening.
    private func removeStaleFile() {
        do {
            try writeLive(nil)
        } catch {
            staleFileRemains = true
            Self.log.error("Couldn't remove the closed session's file: \(error)")
        }
    }

    static let log = StadigLogger(subsystem: "dev.svindland.stadig.lift", category: "bridge")

    /// Picks up the session left open when the app was closed, on the first call that has a moment (P62). One left past the window
    /// was over: what was logged is kept, ending at the last thing done, and its id is `AppStatus.summary`. One that can't be read
    /// was set aside (never deleted). Returns the id of a kept session this call closed.
    @discardableResult
    func restoreLive(_ moment: Moment) throws(LiftCoreError) -> UUID? {
        guard !restored else {
            // Only while no session is running: a new one has written its own file over the stale one.
            if staleFileRemains, live == nil { removeStaleFile() }
            return nil
        }
        guard let liveURL else {
            restored = true
            return nil
        }
        var closed: UUID?
        switch LiveSessionFile.read(liveURL, now: moment.now) {
        case .nothing:
            break
        case .unreadable(let reason, let setAside):
            Self.log.error("Couldn't read the session left open: \(reason)")
            if !setAside { Self.log.error("Couldn't move the unreadable session aside") }
        case .open(let session):
            live = session
            mobility.note(live)
        case .left(let session):
            let ending = SessionEnding.closing(
                session, timeZone: moment.zone, strength: try current(moment).analysis?.strength.overall)
            // The record first, then the file, the other way round from iOS (which removes the file first). Here the record is the
            // one thing that can't be lost: it upserts by id and `SessionEnding.closing` gives the same record again, so a crash
            // between the two steps saves the same row on the next launch, where file-first would lose the session if the save
            // then failed. Once the record is kept a file that won't go is logged, not thrown, so the app still opens.
            if ending.keeps { try save([ending.record]) }
            removeStaleFile()
            revision += 1
            finished[session.id] = Finished(summary: ending.keeps ? session.id : nil)
            if ending.keeps {
                try keep(ending, moment)
                pendingSummary = session.id.uuidString
                closed = session.id
            }
        }
        restored = true
        return closed
    }

    // MARK: Finishing

    /// Finishes the live session `id`: the record when it keeps, then the file. Finishing a session this handle finished, or one
    /// the store already has, saves nothing more. Returns the summary's id, nil when nothing was in it.
    private func finish(_ id: UUID, feedback: SessionFeedback, _ moment: Moment) throws(LiftCoreError) -> UUID? {
        guard let session = live, session.id == id else {
            if let done = finished[id] { return done.summary }
            return try current(moment).sessions.contains { $0.id == id } ? id : nil
        }
        let ending = SessionEnding.finish(
            session, feedback: feedback, now: moment.now, timeZone: moment.zone,
            strength: try current(moment).analysis?.strength.overall)
        if ending.keeps { try save([ending.record]) }
        try writeLive(nil)
        live = nil
        draft = SessionDraft()
        mobility.note(nil)
        revision += 1
        finished[id] = Finished(summary: ending.keeps ? id : nil)
        if ending.keeps { try keep(ending, moment) }
        return ending.keeps ? id : nil
    }

    /// What the ending is set against, and with the record saved, what it taught.
    private func keep(_ ending: SessionEnding, _ moment: Moment) throws(LiftCoreError) {
        endings[ending.session.id] = ending.baseline
        try reload(moment)
        let state = try current(moment)
        let zones = HeartRateZones.estimated(age: state.profile?.age(on: moment.today), resting: nil)
        endings[ending.session.id]?.lessons = ending.lessons(
            state: state.profile.map { liftState(state, profile: $0, moment) }, analysis: state.analysis, zones: zones, catalog: catalog,
            unit: state.gym.unit)
    }
}
