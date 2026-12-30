import BridgeSupport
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
// returns (P59), and holds the session alone: the draft starts again from the prescription when a handle opens it (P60). A cardio
// piece's clock is the session's, so it goes on with the app closed, and the draft begins again from it.

extension LiftApp {
    /// The session after a request (a `SessionRequest`), as `BridgeJSON` of a `LiveSessionScreen`. Every change is in the live
    /// file before this returns; a request about a set that isn't in front changes nothing (P63).
    public func sessionJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: SessionRequest = try Self.decode(requestJSON)
        guard let action = SessionAction(rawValue: request.action) else {
            throw .invalidRequest("Unknown session action '\(request.action)'")
        }
        let ended = try restoreLive(moment, tapped: request.tappedMillis)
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
        try restoreLive(moment, tapped: request.tappedMillis)
        let summary = try finish(
            id, feedback: SessionFeedback(soreness: request.soreness, jointPain: joints, energy: request.energy), tapped: request.tappedMillis,
            moment)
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
        learn(id, state, moment)
        let screen = try SummaryScreen(
            record: record, baseline: endings[id], earlier: state.sessions, analysis: analysis, unit: state.gym.unit, catalog: catalog)
        if pendingSummary == id.uuidString { pendingSummary = nil }
        return BridgeJSON.string(screen)
    }

    // MARK: Requests

    /// What a request is asked to do.
    enum SessionAction: String {
        case show, look, start, load, reps, typeLoad, typeReps, startTimer, log, logTimed, undo, restLess, restMore, restSkip
        case mobilityDo, mobilitySkip, discard
        case partReps, partLoad, typePartReps, typePartLoad, addBurst, removeBurst
        case editOpen, editRating, editSave, editCancel
        case missedClose
        case skipItem, doNow, addSet, split, straighten, swap
        case conditioningStart, conditioningDone, cardioKeepGoing, cardioStep, cardioType, cardioRate, cardioBack, cardioLog
        case heatCooler, heatHotter, heatType, heatStart, heatDone, heatRate
        case testRate, testHurt, testStart, testStop, testSave, retakeTest
    }

    /// A correction that is open: the numbers for a logged set as they stand, or a finished cardio piece's (`draft.cardio`), and its
    /// rating. In memory only, like the dock's draft.
    struct EditState {
        var itemID: UUID
        var setID: UUID
        var draft: SessionDraft
        var rating: SetRating?
        var refusals = Refusals()
    }

    /// The session, draft and mobility question as a request works on them, and what it did.
    struct Working {
        var live: LiveSession?
        var draft: SessionDraft
        var mobility: MobilityQuestion
        var edit: EditState?
        var heat: HeatDraft?
        var test: MobilityTestDraft?
        var dockState = DockState()
        var lastLogged: UUID?
        var look = SessionLook()
        /// The session changed: it is written to the file and moves the revision.
        var changed = false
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

    func context(_ state: ReadState) throws(LiftCoreError) -> Context {
        guard let snapshot = state.snapshot, let analysis = state.analysis, let environment = snapshot.environment() else {
            throw .storage("No profile to run a session from")
        }
        return Context(snapshot: snapshot, analysis: analysis, environment: environment, gymToday: snapshot.gymForToday)
    }

    private func perform(_ action: SessionAction, _ request: SessionRequest, ended: UUID?, _ moment: Moment) throws(LiftCoreError)
        -> LiveSessionScreen
    {
        let state = try current(moment)
        var ended = ended
        // A session that was opened again doesn't say which set was logged last, but for the one Undo takes back.
        var work = Working(
            live: live, draft: draft, mobility: mobility, edit: edit, heat: heat, test: test, dockState: dockState,
            lastLogged: lastLogged ?? live?.undoableSetID, look: Self.look(request.look, opening: action == .look, held: look, in: live))
        // Nothing to run a session from until a person has set up: the screen says there is no session.
        let context = work.live == nil && action != .start ? nil : try self.context(state)
        let front = work.live.flatMap { live in live.current.map { live.items[$0.item].sets[$0.set].id } }
        let correcting = work.edit

        switch action {
        case .show, .look:
            break
        case .start:
            guard work.live == nil else { break }
            let context = try self.context(state)
            if let minutes = request.minutes, !(1...600).contains(minutes) { throw .invalidRequest("A session isn't that many minutes") }
            guard let plan = context.snapshot.plan(minutes: request.minutes) else { break }
            work.live = LiveSession(plan: plan, device: Self.deviceName, now: moment.now)
            work.draft = SessionDraft()
            work.edit = nil
            work.heat = nil
            work.test = nil
            work.changed = true
        case .discard:
            let id = try Self.id(request.sessionID, "session")
            // Sent again late, it can find another session running, which isn't the one they threw away. That one is over, as a finish has it.
            guard work.live?.id == id else {
                ended = try summary(ofEnded: id, moment) ?? ended
                break
            }
            work.discarded = id
            work.live = nil
            work.edit = nil
            work.heat = nil
            work.test = nil
            work.changed = true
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
        case .load, .reps, .typeLoad, .typeReps, .partReps, .partLoad, .typePartReps, .typePartLoad, .addBurst, .removeBurst:
            // The numbers for the set in front, or for the correction that is open.
            switch try Self.draftNamed(request) {
            case .dock: try edit(action, request, &work, context, moment)
            case .edit: try correctDraft(action, request, &work, context, moment)
            }
        case .startTimer, .log, .logTimed, .missedClose:
            try edit(action, request, &work, context, moment)
        case .cardioStep, .cardioType:
            switch try Self.draftNamed(request) {
            case .dock: try cardioChange(action, request, &work, context, moment)
            case .edit: try Self.correctCardio(action, request, &work, moment)
            }
        case .conditioningStart, .conditioningDone, .cardioKeepGoing, .cardioRate, .cardioBack, .cardioLog:
            try cardioChange(action, request, &work, context, moment)
        case .editOpen, .editRating, .editSave, .editCancel:
            try correct(action, request, &work, context, moment)
        case .skipItem, .doNow, .addSet, .split, .straighten, .swap, .retakeTest:
            try changeItem(action, request, &work, context, moment)
        case .heatCooler, .heatHotter, .heatType, .heatStart, .heatDone, .heatRate:
            try heatChange(action, request, &work, context, moment)
        case .testRate, .testHurt, .testStart, .testStop, .testSave:
            try testChange(action, request, &work, moment)
        }

        // Whatever logged it, a set that was in front and is logged now is the one last logged.
        if let front, Self.isLogged(front, in: work.live) { work.lastLogged = front }
        if work.changed { work.mobility.note(work.live) }
        if let context { prepareDraft(&work, context, moment) }
        Self.dropWhatNoLongerApplies(&work)
        let saved = Self.saved(action, request, correcting: correcting, work)

        // The screen first, then the file, then what this handle holds: a screen that can't be built or a file that can't be
        // written leaves it all as it was.
        var view: LiveView?
        var editView: EditView?
        if let live = work.live, let context {
            let builder = LiveSessionBuilder(
                live: live, draft: work.draft, mobility: work.mobility, heat: work.heat, test: work.test, dockState: work.dockState,
                lastLogged: work.lastLogged, look: work.look,
                snapshot: context.snapshot, analysis: context.analysis, moment: moment)
            view = try builder.view()
            if let edit = work.edit { editView = try builder.editView(edit) }
        }
        if work.changed { try writeLive(work.live) }
        live = work.live
        draft = work.draft
        mobility = work.mobility
        edit = work.edit
        heat = work.heat
        test = work.test
        dockState = work.dockState
        lastLogged = work.lastLogged
        look = work.look
        if let discarded = work.discarded { finished[discarded] = Finished(summary: nil) }
        if work.changed { revision += 1 }
        return LiveSessionScreen(status: status(moment), live: view, ended: ended?.uuidString, edit: editView, saved: saved)
    }

    /// Whether the set the request logs is logged now, by this tap or one before it, or the correction it saves was: that one was open
    /// (`correcting`) and has closed. Nil for a request that does neither.
    private static func saved(_ action: SessionAction, _ request: SessionRequest, correcting: EditState?, _ work: Working) -> Bool? {
        switch action {
        case .log, .logTimed, .cardioRate, .cardioLog, .heatRate, .testSave:
            request.setID.flatMap(UUID.init).map { isLogged($0, in: work.live) } ?? false
        case .editSave:
            correcting.map { names(request, $0) && work.edit == nil } ?? false
        default:
            nil
        }
    }

    /// A correction whose set is no longer logged (Undo took it back) or a sauna reading for an exercise that is no longer in front
    /// goes away with it. So does what the dock keeps for a set that isn't the draft's any more, and the set last logged once it isn't.
    static func dropWhatNoLongerApplies(_ work: inout Working) {
        if let set = work.lastLogged, !isLogged(set, in: work.live) { work.lastLogged = nil }
        if work.dockState.setID != work.draft.setID { work.dockState = DockState(setID: work.draft.setID) }
        work.dockState.refusals.forgetParts(from: work.draft.parts?.parts.count ?? 0)
        guard let live = work.live else {
            work.edit = nil
            work.heat = nil
            return
        }
        if let edit = work.edit,
            !(live.item(edit.itemID).map { live.items[$0].sets.contains { $0.id == edit.setID && $0.logged != nil } } ?? false)
        {
            work.edit = nil
        }
        if let heat = work.heat, !(live.current.map { live.items[$0.item].id == heat.itemID } ?? false) { work.heat = nil }
    }

    private static func isLogged(_ set: UUID, in live: LiveSession?) -> Bool {
        live?.items.contains { $0.sets.contains { $0.id == set && $0.logged != nil } } ?? false
    }

    enum DraftNamed { case dock, edit }

    /// Which numbers a request is about: the dock's (none named, or "dock") or the open correction's ("edit").
    static func draftNamed(_ request: SessionRequest) throws(LiftCoreError) -> DraftNamed {
        switch request.draft {
        case nil, "dock": .dock
        case "edit": .edit
        case let other?: throw .invalidRequest("Unknown draft '\(other)'")
        }
    }

    /// The set in front, when the request is about it and its dock is the logger: a set that isn't in front, or a dock showing the
    /// rest or the mobility question, changes nothing.
    func setInFront(_ request: SessionRequest, _ work: Working, _ moment: Moment) -> (item: Int, set: Int)? {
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
        var refused = false
        switch action {
        case .load, .typeLoad:
            guard controls == .strength, exercise.loadBasis.showsLoad else { return }
            if action == .load {
                work.draft.setLoad(increments.step(work.draft.loadKg, direction: try Self.direction(request.step)))
            } else if let typed = request.text.flatMap({ TypedNumber.decimal($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                let kg = SessionEntry.load(typed, unit: unit)
            {
                work.draft.setLoad(kg)
            } else {
                refused = true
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
                refused = true
            }
        case .partReps, .partLoad, .typePartReps, .typePartLoad, .addBurst, .removeBurst:
            // The parts belong to the set the draft was prepared for, which is the one in front.
            guard controls == .strength, work.draft.setID == set.id else { return }
            try Self.changeParts(
                action, request, &work.draft, firstSetReps: set.prescription.targetReps, increments: increments, unit: unit, refused: &refused)
        case .startTimer:
            // Started once: a second start doesn't set it back.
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
                guard let reps = SessionEntry.reps(picked) else { throw .invalidRequest("A set isn't that many reps") }
                draft.reps = reps
            }
            guard !work.dockState.refusals.hold(now: moment.now) else {
                work.dockState.asksMissed = false
                return
            }
            // Missed, tapped: with the reps at the target or over it, how many they got is still to say. Asked only once nothing holds the
            // tap, since the question covers the dock and the reason in it.
            if rating == .red, request.reps == nil, draft.missedOpensSheet(target: set.prescription.targetReps) {
                work.dockState.asksMissed = true
                return
            }
            // The parts filled in for the set in front belong to it; another set logs as planned.
            let (reps, load, parts) = draft.logArguments(for: set, basis: exercise.loadBasis)
            live.log(
                item: position.item, set: position.set, reps: reps, loadKg: load, rating: rating, parts: parts,
                environment: context.environment, now: moment.done(request, in: live))
            work.draft = draft
            work.dockState = DockState()
            work.live = live
            work.changed = true
        case .logTimed:
            guard controls == .timed else { return }
            let end = moment.end(tapped: request.tappedMillis, after: max(live.updatedAt, work.draft.timerStart ?? live.updatedAt))
            let seconds = work.draft.timedSeconds(set.prescription, now: end)
            live.log(
                item: position.item, set: position.set, reps: set.prescription.targetReps, loadKg: nil, rating: nil, seconds: seconds,
                environment: context.environment, now: end)
            work.draft.timerStart = nil
            work.live = live
            work.changed = true
        case .missedClose:
            work.dockState.asksMissed = false
        default:
            return
        }
        if let number = RefusedNumber(of: action, part: request.part) { work.dockState.refusals.changed(number, refused: refused, now: moment.now) }
    }

    static func direction(_ step: Int?) throws(LiftCoreError) -> Int {
        guard let step else { throw .invalidRequest("A step is missing") }
        guard step == -1 || step == 1 else { throw .invalidRequest("A step is -1 or 1") }
        return step
    }

    // MARK: Cardio

    /// The cardio piece in front: its clock, the numbers put right after it, how it went, and logging it. Every rule is
    /// `CardioDraft`'s and the session's. The clock is the session's alone, so the draft only goes by it (`prepareDraft`), and
    /// until it's rated only the clock is in the file.
    private func cardioChange(
        _ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ context: Context?, _ moment: Moment
    ) throws(LiftCoreError) {
        guard let position = setInFront(request, work, moment), let before = work.live, var cardio = work.draft.cardio,
            cardio.setID == before.items[position.item].sets[position.set].id
        else { return }
        var live = before
        var logged: CardioDraft.Logged?
        switch action {
        case .conditioningStart:
            live.startConditioning(item: position.item, now: moment.now)
        case .conditioningDone:
            live.endConditioning(item: position.item, now: moment.now)
        case .cardioKeepGoing:
            guard live.offersKeepGoing(cardio, item: position.item), cardio.keepGoing(now: moment.now) else { return }
            live.keepConditioningGoing(item: position.item, now: moment.now)
            // The time is the clock's again.
            work.dockState.refusals.changed(RefusedNumber(.minutes), refused: false, now: moment.now)
        case .cardioStep, .cardioType:
            let field = try Self.cardioField(request)
            var refused = false
            if action == .cardioStep {
                cardio.step(field, by: try Self.direction(request.step))
            } else {
                refused = !cardio.type(Self.typedNumber(request), field)
            }
            work.dockState.refusals.changed(RefusedNumber(field), refused: refused, now: moment.now)
        case .cardioRate:
            guard let raw = request.rating else { throw .invalidRequest("How it went names a rating") }
            guard let rating = SetRating(rawValue: raw) else { throw .unknownRating(raw) }
            guard !work.dockState.refusals.hold(now: moment.now, cardio: cardio) else { return }
            logged = cardio.rate(rating, now: moment.now)
        case .cardioBack:
            guard cardio.stage == .howFar else { return }
            cardio.back(now: moment.now)
            // The amount is the one there was before the question.
            work.dockState.refusals.changed(RefusedNumber(.amount), refused: false, now: moment.now)
        case .cardioLog:
            guard !work.dockState.refusals.hold(now: moment.now, cardio: cardio) else { return }
            logged = cardio.logHowFar(now: moment.now)
        default:
            return
        }
        if let logged {
            // As of when Done was tapped, however long the numbers took; nothing measures heart rate on Android (P57).
            live.logConditioning(
                item: position.item, minutes: logged.minutes, averageHeartRate: nil, zoneMinutes: [:], result: logged.result, doneAt: logged.to,
                now: moment.done(request, in: live))
            work.dockState = DockState()
        }
        work.draft.cardio = cardio
        work.live = live
        work.changed = live != before
    }

    static func cardioField(_ request: SessionRequest) throws(LiftCoreError) -> CardioDraft.Field {
        guard let field = request.field.flatMap(CardioDraft.Field.init) else {
            throw .invalidRequest("Unknown cardio number '\(request.field ?? "missing")'")
        }
        return field
    }

    /// A cardio number as it was typed, for `CardioDraft.type` to read: any keyboard's digits and decimal mark.
    static func typedNumber(_ request: SessionRequest) -> String {
        TypedNumber.plain(request.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Styled sets' parts

    /// A rest-pause or drop set's parts, as the dock and a correction both change them (iOS's `SetPartsRow`): a part's reps stepped or
    /// typed, a drop's weight stepped through the gym's steps or typed, and a burst added or taken off the end. A part that isn't
    /// there (the parts changed under the request) changes nothing.
    static func changeParts(
        _ action: SessionAction, _ request: SessionRequest, _ draft: inout SessionDraft, firstSetReps: Int, increments: GymIncrements,
        unit: WeightUnit, refused: inout Bool
    ) throws(LiftCoreError) {
        guard var parts = draft.parts else { return }
        switch action {
        case .addBurst:
            parts.addBurst(loadKg: draft.loadKg, firstSetReps: firstSetReps)
        case .removeBurst:
            parts.removeLastBurst()
        case .partReps, .typePartReps, .partLoad, .typePartLoad:
            guard let index = request.part else { throw .invalidRequest("A part action names its part") }
            guard parts.parts.indices.contains(index) else { return }
            let part = parts.parts[index]
            switch action {
            case .partReps:
                parts.set(reps: part.reps + (try direction(request.step)), of: index)
            case .typePartReps:
                if let typed = request.text.flatMap({ TypedNumber.whole($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                    let reps = SessionEntry.reps(typed)
                {
                    parts.set(reps: reps, of: index)
                } else {
                    refused = true
                }
            case .partLoad:
                // A burst is at the first set's weight, whatever it's changed to: only a drop has a weight of its own.
                guard parts.style == .dropSet else { return }
                parts.set(loadKg: increments.step(part.loadKg, direction: try direction(request.step)), of: index)
            default:
                guard parts.style == .dropSet else { return }
                if let typed = request.text.flatMap({ TypedNumber.decimal($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                    let kg = SessionEntry.load(typed, unit: unit)
                {
                    parts.set(loadKg: kg, of: index)
                } else {
                    refused = true
                }
            }
        default:
            return
        }
        draft.parts = parts
    }

    // MARK: The correction

    /// Whether a request is about the correction that is open: it names its set, and its exercise when it names one.
    static func names(_ request: SessionRequest, _ edit: EditState) -> Bool {
        request.setID == edit.setID.uuidString && request.itemID.map { $0 == edit.itemID.uuidString } ?? true
    }

    /// Opens, rates, saves or cancels a correction. One about a set that isn't the one open, or isn't logged, changes nothing.
    private func correct(
        _ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ context: Context?, _ moment: Moment
    ) throws(LiftCoreError) {
        guard let context, var live = work.live else { return }
        if action == .editOpen {
            guard let itemID = request.itemID, let index = live.items.firstIndex(where: { $0.id.uuidString == itemID }) else { return }
            if let correction = Self.cardioCorrection(of: index, in: live, context) {
                // A finished cardio piece, named by itself. A second tap keeps what's been changed, as a set's does.
                if work.edit?.setID != correction.setID { work.edit = correction }
                return
            }
            // A logged set of strength, which is what its row opens for.
            guard let setID = request.setID,
                let setIndex = live.items[index].sets.firstIndex(where: { $0.id.uuidString == setID }),
                live.items[index].canCorrect(live.items[index].sets[setIndex]),
                let logged = live.items[index].sets[setIndex].logged
            else { return }
            let set = live.items[index].sets[setIndex]
            // A second tap on the same set keeps the numbers already changed.
            if work.edit?.setID == set.id { return }
            // The exercise the set was done on, which a swap since may have replaced: its loads and steps.
            let increments = context.increments(for: context.snapshot.catalog.resolve(logged.exerciseID))
            work.edit = EditState(
                itemID: live.items[index].id, setID: set.id, draft: SessionDraft.correcting(set, logged: logged, increments: increments),
                rating: logged.rating)
            return
        }
        guard var edit = work.edit, Self.names(request, edit), let index = live.item(edit.itemID),
            let setIndex = live.items[index].sets.firstIndex(where: { $0.id == edit.setID }),
            let logged = live.items[index].sets[setIndex].logged
        else { return }
        switch action {
        case .editRating:
            // Only a rated set has a rating to correct, and a cardio piece.
            guard edit.draft.cardio != nil || logged.kind.isRated else { return }
            guard let raw = request.rating else { throw .invalidRequest("A rating names it") }
            guard let rating = SetRating(rawValue: raw) else { throw .unknownRating(raw) }
            edit.rating = rating
            work.edit = edit
        case .editCancel:
            work.edit = nil
        case .editSave where edit.refusals.hold(now: moment.now, cardio: edit.draft.cardio):
            work.edit = edit
        case .editSave where edit.draft.cardio != nil:
            Self.saveCardioCorrection(edit, request, &work, moment)
        case .editSave:
            let exercise = context.snapshot.catalog.resolve(logged.exerciseID)
            let saved = edit.draft.correctionArguments(basis: exercise.loadBasis)
            live.edit(
                item: index, set: setIndex, reps: saved.reps, loadKg: saved.loadKg, rating: edit.rating, parts: saved.parts,
                environment: context.environment, now: moment.done(request, in: live))
            work.live = live
            work.edit = nil
            work.changed = true
        default:
            return
        }
    }

    /// The open correction's weight, reps and parts, changed as the dock's are.
    private func correctDraft(
        _ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ context: Context?, _ moment: Moment
    ) throws(LiftCoreError) {
        guard let context, let live = work.live, var edit = work.edit, Self.names(request, edit), edit.draft.cardio == nil,
            let index = live.item(edit.itemID),
            let logged = live.items[index].sets.first(where: { $0.id == edit.setID })?.logged
        else { return }
        let exercise = context.snapshot.catalog.resolve(logged.exerciseID)
        let increments = context.increments(for: exercise)
        let unit = context.snapshot.gym.unit
        var refused = false
        switch action {
        case .load, .typeLoad:
            guard exercise.loadBasis.showsLoad else { return }
            if action == .load {
                edit.draft.correctedLoad(increments.step(edit.draft.loadKg, direction: try Self.direction(request.step)))
            } else if let typed = request.text.flatMap({ TypedNumber.decimal($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                let kg = SessionEntry.load(typed, unit: unit)
            {
                edit.draft.correctedLoad(kg)
            } else {
                refused = true
            }
        case .reps, .typeReps:
            if action == .reps {
                edit.draft.stepReps(by: try Self.direction(request.step))
            } else if let typed = request.text.flatMap({ TypedNumber.whole($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
                let reps = SessionEntry.reps(typed)
            {
                edit.draft.reps = reps
            } else {
                refused = true
            }
        default:
            try Self.changeParts(
                action, request, &edit.draft, firstSetReps: logged.targetReps ?? logged.reps, increments: increments, unit: unit,
                refused: &refused)
        }
        if let number = RefusedNumber(of: action, part: request.part) { edit.refusals.changed(number, refused: refused, now: moment.now) }
        edit.refusals.forgetParts(from: edit.draft.parts?.parts.count ?? 0)
        work.edit = edit
    }

    // MARK: An exercise's menu

    /// Skip, do now, add a set, do a superset separately, straight sets instead, swap, or take a test again, for the exercise a request
    /// names, when its menu or its page offers it (`ItemOptions`); one that isn't offered, or names an exercise that isn't in the
    /// session, changes nothing.
    private func changeItem(
        _ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ context: Context?, _ moment: Moment
    ) throws(LiftCoreError) {
        guard let context, let before = work.live else { return }
        var live = before
        guard let itemID = request.itemID else { throw .invalidRequest("An action on an exercise names it") }
        guard let index = live.items.firstIndex(where: { $0.id.uuidString == itemID }) else { return }
        let options = ItemOptions.of(index, in: live, current: live.current?.item == index, catalog: context.snapshot.catalog)
        switch action {
        case .skipItem:
            guard options.skip else { return }
            live.skip(item: index, now: moment.now)
        case .doNow:
            guard options.doNow else { return }
            live.doNext(item: index, now: moment.now)
        case .addSet:
            guard options.addSet else { return }
            live.addSet(item: index, now: moment.now)
        case .split:
            guard options.split else { return }
            live.splitSuperset(item: index, now: moment.now)
        case .straighten:
            guard options.straighten else { return }
            live.straightSets(item: index, now: moment.now)
        case .swap:
            guard options.swap else { return }
            guard let id = request.exerciseID else { throw .invalidRequest("A swap names the exercise to swap to") }
            guard let exercise = context.snapshot.catalog[id] else { throw .invalidRequest("Unknown exercise '\(id)'") }
            guard id != live.items[index].exerciseID else { return }
            live.swap(item: index, to: exercise, environment: context.environment, now: moment.now)
        case .retakeTest:
            // Not in the menu: it's on the finished test's page.
            guard live.canRetakeMobility(item: index) else { return }
            live.retakeMobility(item: index, now: moment.now)
        default:
            return
        }
        work.live = live
        // The session refuses some swaps its menu can't rule out: a lift in a cardio machine's place.
        work.changed = live != before
    }

    // MARK: The sauna

    /// The thermometer and the timer of the sauna or steam room in front, and logging it. Every step, minute and word is
    /// `HeatEntry`'s and `HeatDose`'s; this keeps the reading, the start and the end between requests (`HeatDraft`).
    private func heatChange(
        _ action: SessionAction, _ request: SessionRequest, _ work: inout Working, _ context: Context?, _ moment: Moment
    ) throws(LiftCoreError) {
        guard let context, var live = work.live, let position = setInFront(request, work, moment) else { return }
        let item = live.items[position.item]
        guard LiveSessionBuilder.controls(of: item, exercise: context.snapshot.catalog.resolve(item.exerciseID)) == .heat else { return }
        let fahrenheit = LiveSessionBuilder.fahrenheit(context.snapshot)
        let plan = LiveSessionBuilder.heatPlan(context.analysis, room: item.exerciseID, fahrenheit: fahrenheit)
        var heat = work.heat.flatMap { $0.itemID == item.id ? $0 : nil } ?? HeatDraft(itemID: item.id)
        // The thermometer as it shows, read or not.
        let reading = heat.temperatureC ?? plan.temperatureC
        switch action {
        case .heatCooler, .heatHotter:
            guard heat.finished == nil else { return }
            heat.temperatureC = HeatEntry.step(reading, fahrenheit: fahrenheit, by: action == .heatHotter ? 1 : -1)
            work.dockState.refusals.changed(.temperature, refused: false, now: moment.now)
        case .heatType:
            guard heat.finished == nil else { return }
            let typed = request.text.flatMap { TypedNumber.decimal($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            work.dockState.refusals.changed(.temperature, refused: typed == nil, now: moment.now)
            guard let typed else { return }
            heat.temperatureC = SessionEntry.temperature(typed, fahrenheit: fahrenheit)
        case .heatStart:
            guard heat.started == nil, heat.finished == nil else { return }
            heat.started = moment.now
        case .heatDone:
            // Done comes up under the finger that tapped Start.
            guard heat.started != nil, heat.finished == nil, !Self.isDoubleTap(of: heat.started, moment.now) else { return }
            // The thermometer goes with it, so it's this that waits over a refused reading. The time in the heat ended all the same.
            let done = heat.doneAt ?? moment.now
            heat.doneAt = done
            if !work.dockState.refusals.hold(now: moment.now) { heat.finished = done }
        case .heatRate:
            guard let raw = request.rating else { throw .invalidRequest("How it felt names a rating") }
            guard let rating = SetRating(rawValue: raw) else { throw .unknownRating(raw) }
            guard !work.dockState.refusals.hold(now: moment.now) else { return }
            // Logged as of when Done was tapped; without the timer, as of the rating, with the minutes it aimed for.
            let end = heat.finished ?? moment.done(request, in: live)
            let spent = HeatEntry.minutesSpent(started: heat.started, ended: end, aimed: plan.minutes(at: reading, room: item.exerciseID))
            live.logHeat(item: position.item, minutes: spent, temperatureC: reading, rating: rating, now: end)
            work.live = live
            work.heat = nil
            work.dockState = DockState()
            work.changed = true
            return
        default:
            return
        }
        work.heat = heat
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
    /// appears, after a rest and not during it, since ending a rest early works the next set's reps out again. A cardio piece's
    /// begins as far as the session's clock has got, and goes by that clock from then on. A mobility test's starts with nothing picked,
    /// and is kept while its set is the draft's, so Undo finds what was saved.
    func prepareDraft(_ work: inout Working, _ context: Context, _ moment: Moment) {
        guard let live = work.live, let position = live.current, live.activeRest(now: moment.now) == nil, !work.mobility.asks(live) else {
            return
        }
        let item = live.items[position.item]
        let set = item.sets[position.set]
        // The second half is a test undone on a handle that never took it: its draft is another's, or none.
        if let test = item.mobilityTest, work.draft.setID != set.id || work.test?.test != test { work.test = MobilityTestDraft(test) }
        let exercise = context.snapshot.catalog.resolve(item.exerciseID)
        let increments = context.increments(for: exercise)
        let startingLoad = StartingLoad.forSet(
            set, at: position.set, of: item, exercise: exercise, increments: increments,
            lastLoadKg: context.analysis.history[exercise.id]?.last?.loadKg, bodyweightKg: context.snapshot.bodyweightKg,
            profile: context.snapshot.profile, gymUnit: context.snapshot.gym.unit)
        work.draft.prepare(
            set, startingLoad: startingLoad, increments: increments,
            cardio: CardioDraft(resuming: item, exercise: exercise, distance: context.snapshot.profile.units.distance))
        work.draft.cardio?.follow(item)
    }

    // MARK: The file

    /// Writes the session, or removes the file for none. A failure is `.storage`, and what this handle holds is as it was.
    func writeLive(_ session: LiveSession?) throws(LiftCoreError) {
        guard let liveURL else { return }
        do {
            try LiveSessionFile.write(session, to: liveURL)
            staleFileRemains = false
        } catch {
            Self.log.error("Couldn't save the session in progress: \(LogWords.of(error), privacy: .public)")
            throw .storage("Couldn't save the session in progress: \(error.localizedDescription)")
        }
    }

    /// Removes the live file of a session that is over. A failure is logged and tried again on the next call: by now the record
    /// is saved, and throwing would keep the app from opening, or say that a finish wasn't kept.
    private func removeStaleFile() {
        do {
            try writeLive(nil)
        } catch {
            staleFileRemains = true
            // Why is on the line before (`writeLive`).
            Self.log.error("Couldn't remove the closed session's file, and will try again")
        }
    }

    static let log = StadigLogger(subsystem: "dev.svindland.stadig.lift", category: "bridge")

    /// Picks up the session left open when the app was closed, on the first call that has a moment (P62). One left past the window
    /// was over: what was logged is kept, ending at the last thing done, and its id is `AppStatus.summary`. So is the id of one that was
    /// over already, whose file stayed (`over`). One that can't be read was set aside (never deleted). Returns the id of a kept session
    /// this call closed or found over.
    ///
    /// Android can keep the process for days, so a session this handle has held since is closed at the window's end just the same, by the
    /// first call after it. A set or a Finish that's sent again was `tapped` earlier, and goes by that: from inside the window it belongs to
    /// the session, which is still there for it and for any sent again behind it.
    @discardableResult
    func restoreLive(_ moment: Moment, tapped: Int64? = nil) throws(LiftCoreError) -> UUID? {
        takeUpWaiting()
        guard !restored else {
            guard let live else {
                // Only while no session is running: a new one has written its own file over the stale one.
                if staleFileRemains { removeStaleFile() }
                return nil
            }
            return live.isLeft(now: moment.end(tapped: tapped, after: live.updatedAt)) ? try close(live, moment) : nil
        }
        guard let liveURL else {
            restored = true
            return nil
        }
        var closed: UUID?
        let found = LiveSessionFile.read(liveURL, now: moment.now)
        switch found {
        case .nothing:
            // Unless a call before this one closed a session and then failed (`close`): this one answers for it.
            closed = pendingSummary.flatMap(UUID.init)
        case .unreadable(let reason, let setAside):
            // The system's own sentence, which can hold a file's name and more: private.
            Self.log.error("Couldn't read the session left open: \(reason)")
            if !setAside { Self.log.error("Couldn't move the unreadable session aside") }
        case .open(let session), .left(let session):
            if let over = try over(session.id, moment) {
                // Only its file is left, however long ago that was written. Its summary is the one thing that may still be to come: the
                // app was most likely closed before the finish was answered. What it's set against (`keep`) was in memory, so it's read
                // from the record alone, as after any relaunch. A finish that asks for it again is answered from the store (`finish`).
                removeStaleFile()
                pendingSummary = over.summary?.uuidString
                closed = over.summary
            } else if case .left = found {
                closed = try close(session, moment)
            } else {
                live = session
                mobility.note(live)
            }
        }
        restored = true
        return closed
    }

    /// How a session the store already has ended, nil for one it hasn't. Its record is saved once, as it ends, and its file goes after
    /// that, so a file can stay behind a session that's over: the app was closed between the two, or the file wouldn't go. The record then
    /// stands. It has the answers and the end the file never had, and one made from the file would be stamped past it (`write`). A record
    /// deleted since stays deleted.
    private func over(_ id: UUID, _ moment: Moment) throws(LiftCoreError) -> Finished? {
        if try current(moment).sessions.contains(where: { $0.id == id }) { return Finished(summary: id) }
        do {
            return try database.deletedIDs(SessionRecord.self).contains(id) ? Finished(summary: nil) : nil
        } catch {
            throw LiftCoreError(error)
        }
    }

    /// Closes a session left past the window, which isn't over in the store (`over`). Returns its id when it's kept. One that this handle
    /// holds stays as it was where the store won't have it.
    private func close(_ session: LiveSession, _ moment: Moment) throws(LiftCoreError) -> UUID? {
        let state = try current(moment)
        let ending = SessionEnding.closing(
            session, timeZone: moment.zone, zones: zones(state, moment), strength: state.analysis?.strength.overall)
        // The record first, then the file, the other way round from iOS (which removes the file first): the record is the one thing that
        // can't be lost, and file-first would lose the session if the save then failed. If the app is closed between the two, the next
        // launch finds the record and only removes the file.
        if ending.keeps, let refusal = try write([ending.record]) {
            // Not a deletion, which `over` has seen, whatever the store calls it: it says "not newer" of a newer app version's copy too. So
            // the file may be the only copy that can be read. It stays for the next launch to try again, and the app opens. A session
            // started before then is written over it. One in memory is tried again at the next call.
            Self.log.error("The session left open isn't kept, and its file stays: \(String(describing: refusal), privacy: .public)")
            return nil
        }
        removeStaleFile()
        letGoOfLive()
        revision += 1
        finished[session.id] = Finished(summary: ending.keeps ? session.id : nil)
        guard ending.keeps else { return nil }
        saveToHealth(ending.record, moment)
        keepWaiting()
        // Before the store is read again, which can fail: the file has gone, so nothing else would tell the next call that there's a summary.
        pendingSummary = session.id.uuidString
        try keep(ending, moment)
        return session.id
    }

    // MARK: Finishing

    /// The summary of a session that isn't running, nil when it kept nothing.
    private func summary(ofEnded id: UUID, _ moment: Moment) throws(LiftCoreError) -> UUID? {
        if let done = finished[id] { return done.summary }
        return try current(moment).sessions.contains { $0.id == id } ? id : nil
    }

    /// Finishes the live session `id`: the record when it keeps, then the file. Finishing a session this handle finished, or one
    /// the store already has, saves nothing more. It ended when Finish was tapped (`tapped`), which can be a while ago when it's sent
    /// again. Returns the summary's id, nil when nothing was in it.
    func finish(_ id: UUID, feedback: SessionFeedback, tapped: Int64? = nil, _ moment: Moment) throws(LiftCoreError) -> UUID? {
        guard let session = live, session.id == id else { return try summary(ofEnded: id, moment) }
        let state = try current(moment)
        let ending = SessionEnding.finish(
            session, feedback: feedback, now: moment.end(tapped: tapped, after: session.updatedAt), timeZone: moment.zone,
            zones: zones(state, moment),
            strength: state.analysis?.strength.overall)
        if ending.keeps {
            try save([ending.record])
            // Over from here, whether or not the file goes: one that stays is never opened or saved again (`over`), so what was logged after
            // a finish that failed for the file's sake would be lost.
            removeStaleFile()
        } else {
            // The store has nothing to say this one is over, so its file has to go, as for a discard: one that stayed would be opened again.
            try writeLive(nil)
        }
        letGoOfLive()
        revision += 1
        finished[id] = Finished(summary: ending.keeps ? id : nil)
        guard ending.keeps else { return nil }
        saveToHealth(ending.record, moment)
        keepWaiting()
        try keep(ending, moment)
        return id
    }

    /// The session in progress is over, and what was typed in it.
    private func letGoOfLive() {
        live = nil
        draft = SessionDraft()
        edit = nil
        heat = nil
        test = nil
        dockState = DockState()
        mobility.note(nil)
    }

    /// Lets go of the session in progress, its file and what's known of those before it, for an erase (after `forgetRecords`).
    func forgetSession() {
        letGoOfLive()
        lastLogged = nil
        look = SessionLook()
        finished = [:]
        pendingSummary = nil
        removeStaleFile()
    }

    /// The person's heart-rate zones, by their age and the resting rate Health Connect has, if it does.
    func zones(_ state: ReadState, _ moment: Moment) -> HeartRateZones {
        .estimated(age: state.profile?.age(on: moment.today), resting: health.values.restingHeartRate)
    }

    /// What the ending is set against, and with the record saved, what it taught.
    private func keep(_ ending: SessionEnding, _ moment: Moment) throws(LiftCoreError) {
        endings[ending.session.id] = ending.baseline
        untaught[ending.session.id] = ending
        try reload(moment)
    }

    /// What the session taught, for its summary: the first to ask has its record among those that are read, and it's kept from then.
    private func learn(_ id: UUID, _ state: ReadState, _ moment: Moment) {
        guard let ending = untaught.removeValue(forKey: id) else { return }
        endings[id]?.lessons = ending.lessons(
            state: state.profile.map { liftState(state, profile: $0, moment) }, analysis: state.analysis,
            zones: zones(state, moment), catalog: catalog, unit: state.gym.unit)
    }
}
