import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// The debug entry Android's `-seedSampleData`, `-outOfStep`, `-strengthBlock`, `-forgotClass`, `-gymSauna`, `-askRecovery`,
// `-startSession` and `-sessionAt` launch arguments use: the same states iOS's debug launch reaches, by the same names, so a screen can
// be looked at without living three weeks or playing a session to it (`SampleLifter` does both; its rules are LiftEngine's). Kotlin
// calls it in debug builds only (P72); a release build never does.

extension LiftApp {
    /// Moves the app to the states a debug launch asks for (a `DebugSession`), in iOS's order, and returns the status as `BridgeJSON`
    /// of an `AppStatus`:
    /// - `seedSampleData`: the sample lifter's three weeks (`SampleLifter.life`), in a store with nobody in it;
    /// - `outOfStep`: a training block in the assessment's place from today, then a schedule of a day a week more, so Plan and Today say
    ///   it's out of step;
    /// - `strengthBlock`: a block for strength alone in the assessment's place from today, for its effort and its fast sets;
    /// - `forgotClass`: the Thursday class of the week Today asks about is unlogged, and setup dated three weeks back so it's asked about;
    /// - `gymSauna`: the gym gets a sauna;
    /// - `askRecovery`: the gym is one from before setup asked about a sauna, with neither room, so Today asks;
    /// - `startSession`: today's session is started, if none is running;
    /// - `sessionAt`: the running session is moved to that point (`SampleLifter.Point`; one that isn't a point is `set`), or for
    ///   `summary` done as the sample lifter would and finished with `SampleLifter.todaysFeedback`, its summary the status's.
    public func debugSession(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let arguments: DebugSession = try Self.decode(argumentsJSON)
        try restoreLive(moment)
        if arguments.seedSampleData { try seedSampleLifter(moment) }
        if arguments.outOfStep { try fallOutOfStep(moment) }
        if arguments.strengthBlock { try startStrengthBlock(moment) }
        if arguments.forgotClass { try forgetClass(moment) }
        if arguments.gymSauna { try addSauna(moment) }
        if arguments.askRecovery { try unanswerRecovery(moment) }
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

    /// `-seedSampleData`: the sample lifter, up to yesterday, as iOS's `SampleData.seedIfEmpty` saves it. No steps, which Android doesn't
    /// read.
    private func seedSampleLifter(_ moment: Moment) throws(LiftCoreError) {
        guard try current(moment).profile == nil else { return }
        let life = SampleLifter.life(
            today: moment.today, timeZone: moment.zone, device: Self.deviceName, catalog: catalog, nutrition: nil, zones: nil)
        try save([ProfileRecord(life.profile)])
        try save(life.measurements.map { MeasurementRecord($0, updatedAt: moment.now) })
        try save([life.gym])
        try save([life.settings])
        try save([life.block])
        try save(life.sessions)
        try save(life.activities.map { ActivityRecord(log: $0, updatedAt: moment.now) })
        try save(life.mobility.map { MobilityRecord($0, updatedAt: moment.now) })
        try save([BenchmarkRecord(life.benchmark, updatedAt: moment.now)])
        try reload(moment)
        // The scores day by day since they began, arriving at today's.
        guard let lines = read?.standings?.lines else { return }
        try save(SampleLifter.scores(arrivingAt: lines, since: life.start, today: moment.today, timeZone: moment.zone))
        try reload(moment)
    }

    /// `-outOfStep`: the block first, planned for the days there were.
    private func fallOutOfStep(_ moment: Moment) throws(LiftCoreError) {
        guard try inAssessment(moment) else { return }
        try replaceAssessment(moment)
        try editProfile(moment) { $0.schedule.daysPerWeek = min(7, $0.schedule.daysPerWeek + 1) }
    }

    /// `-strengthBlock`: the goal first, for the block to be planned for it.
    private func startStrengthBlock(_ moment: Moment) throws(LiftCoreError) {
        guard try inAssessment(moment) else { return }
        try editProfile(moment) { $0.goals = [.stronger] }
        try replaceAssessment(moment)
    }

    private func inAssessment(_ moment: Moment) throws(LiftCoreError) -> Bool {
        try current(moment).analysis?.mesocycle?.block.kind == .assessment
    }

    /// A training block from today, as iOS's launch accepts one: for the phase the analysis has, not the one the sheet would ask about.
    private func replaceAssessment(_ moment: Moment) throws(LiftCoreError) {
        guard let snapshot = try current(moment).snapshot else { return }
        try accept(next: generated(.standard, from: moment.today, snapshot, moment), moment)
        try reload(moment)
    }

    private func editProfile(_ moment: Moment, _ change: (inout SharedProfile) -> Void) throws(LiftCoreError) {
        guard var profile = try current(moment).profile else { return }
        change(&profile)
        profile.updatedAt = moment.now
        try save([ProfileRecord(profile)])
        try reload(moment)
    }

    /// `-forgotClass`: nothing where nobody is set up, whose settings would then say they were.
    private func forgetClass(_ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        guard state.profile != nil else { return }
        let thursday = WeekReview.weekAsked(on: moment.today).adding(days: 3)
        let classes = state.activities.filter {
            $0.type == .bjj && abs(Day($0.start, timeZone: moment.zone).days(until: thursday)) <= 1
        }
        if !classes.isEmpty { try delete(ActivityRecord.self, ids: classes.map(\.id), now: moment.now) }
        var settings = state.settings
        settings.onboardedAt = moment.today.adding(days: -21).date(timeZone: moment.zone)
        settings.updatedAt = moment.now
        try save([settings])
        try reload(moment)
    }

    /// `-gymSauna`: the gym as saved, with a sauna.
    private func addSauna(_ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        var gym = state.gym
        guard !gym.apparatus.contains(.sauna) else { return }
        gym.apparatus.insert(.sauna)
        try save(gym: gym, state, moment)
        try reload(moment)
    }

    /// `-askRecovery`: the gym as saved, never asked about a sauna or steam room, and with neither.
    private func unanswerRecovery(_ moment: Moment) throws(LiftCoreError) {
        let state = try current(moment)
        var gym = state.gym
        gym.apparatus.subtract(Apparatus.allCases.filter(\.isRecovery))
        gym.recoveryAnswered = false
        guard gym != state.gym || !state.gymIsSaved else { return }
        try save(gym: gym, state, moment)
        try reload(moment)
    }

    /// `-startSession`: today's session, as Today's Start does.
    private func startToday(_ moment: Moment) throws(LiftCoreError) {
        guard let plan = try current(moment).snapshot?.plan() else { return }
        try replaceLive(LiveSession(plan: plan, device: Self.deviceName, now: moment.now), moment)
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
        if point == .cardio { aimCardio(&moved) }
        try replaceLive(moved, moment)
    }

    /// `cardio` shows a piece with its target, and a store with no cardio in it has none to show: there it's the piece after a
    /// first time on that machine (`cardioBaseline` is the first time itself). With `-seedSampleData` there are weeks behind it, as on iOS.
    private func aimCardio(_ live: inout LiveSession) {
        guard let index = live.items.firstIndex(where: { $0.plan.conditioning != nil }),
            let asked = live.items[index].plan.conditioning?.target, asked.kind == .baseline
        else { return }
        let exercise = catalog.resolve(live.items[index].exerciseID)
        // As short as the day takes, so there's room above it and the target asks for more at the same setting.
        guard let last = SampleData.firstTime(on: exercise, minutes: asked.window.lowerBound) else { return }
        live.items[index].plan.conditioning = CardioProgression.plan(
            for: exercise, slice: asked.slice, window: asked.window, easy: false, logs: [last], distance: asked.distance)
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
        test = work.test
        dockState = DockState()
        revision += 1
    }
}
