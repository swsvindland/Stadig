import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// The debug entry Android's `-gymSauna`, `-startSession` and `-sessionAt` launch arguments use: the same states iOS's debug launch
// reaches, by the same names, so a screen can be looked at without playing a session to it (`SampleLifter` moves it; its rules are
// LiftEngine's). Kotlin calls it in debug builds only (P72); a release build never does.

extension LiftApp {
    /// Moves the app to the states a debug launch asks for (a `DebugSession`), in iOS's order, and returns the status as `BridgeJSON`
    /// of an `AppStatus`:
    /// - `gymSauna`: the gym gets a sauna;
    /// - `startSession`: today's session is started, if none is running;
    /// - `sessionAt`: the running session is moved to that point (`SampleLifter.Point`; one that isn't a point is `set`), or for
    ///   `summary` done as the sample lifter would and finished with `SampleLifter.todaysFeedback`, its summary the status's.
    public func debugSession(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let arguments: DebugSession = try Self.decode(argumentsJSON)
        try restoreLive(moment)
        if arguments.gymSauna { try addSauna(moment) }
        if arguments.startSession, live == nil { try startToday(moment) }
        if let at = arguments.sessionAt, let session = live {
            if at == SampleLifter.Point.summary.rawValue {
                try finishToday(session, moment)
            } else {
                try advance(session, to: SampleLifter.Point(rawValue: at) ?? .set, moment)
            }
        }
        return BridgeJSON.string(status(moment))
    }

    /// `-gymSauna`: the gym as saved, with a sauna.
    private func addSauna(_ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        var gym = state.gym
        guard !gym.apparatus.contains(.sauna) else { return }
        gym.apparatus.insert(.sauna)
        // As iOS's `save(gym:)`: the later edit wins in the store, and the settings point at it.
        gym.updatedAt = moment.now
        try save([gym])
        if state.settings.gymID != gym.id {
            var settings = state.settings
            settings.gymID = gym.id
            settings.updatedAt = moment.now
            try save([settings])
        }
        try reload(moment)
    }

    /// `-startSession`: today's session, as Today's Start does.
    private func startToday(_ moment: Moment) throws(LiftCoreError) {
        guard let plan = try current(moment).snapshot?.plan() else { return }
        try replaceLive(LiveSession(plan: plan, device: "Android", now: moment.now), moment)
    }

    /// `-sessionAt <point>` for every point but summary.
    private func advance(_ session: LiveSession, to point: SampleLifter.Point, _ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        guard let snapshot = state.snapshot, let analysis = state.analysis, let environment = snapshot.environment() else { return }
        let gymToday = snapshot.gymForToday
        var moved = session
        SampleLifter.advance(
            &moved, to: point, environment: environment, catalog: catalog,
            startingLoad: { set, index, item, exercise in
                StartingLoad.forSet(
                    set, at: index, of: item, exercise: exercise, increments: gymToday.increments(for: exercise),
                    lastLoadKg: analysis.history[exercise.id]?.last?.loadKg, bodyweightKg: snapshot.bodyweightKg, profile: snapshot.profile,
                    gymUnit: snapshot.gym.unit)
            }, now: moment.now)
        try replaceLive(moved, moment)
    }

    /// `-sessionAt summary`: done the whole way through as the sample lifter would, then finished, for its summary.
    private func finishToday(_ session: LiveSession, _ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        guard let profile = state.profile, let snapshot = state.snapshot, let analysis = state.analysis, let environment = snapshot.environment()
        else { return }
        let done = SampleLifter.doneToday(
            session, state: liftState(state, profile: profile, moment), analysis: analysis, environment: environment,
            zones: HeartRateZones.estimated(age: profile.age(on: moment.today), resting: nil), sessionsDone: state.sessions.count,
            now: moment.now, timeZone: moment.zone)
        try replaceLive(done, moment)
        if let summary = try finish(done.id, feedback: SampleLifter.todaysFeedback, moment) { pendingSummary = summary.uuidString }
    }

    /// The session as it is now, in the file before it is in memory, with the draft starting again from its prescription.
    private func replaceLive(_ session: LiveSession, _ moment: Moment) throws(LiftCoreError) {
        var work = Working(live: session, draft: SessionDraft(), mobility: mobility, edit: nil, heat: nil)
        work.mobility.note(session)
        prepareDraft(&work, try context(try current(moment)), moment)
        try writeLive(session)
        live = session
        draft = work.draft
        mobility = work.mobility
        edit = nil
        heat = nil
        revision += 1
    }
}
