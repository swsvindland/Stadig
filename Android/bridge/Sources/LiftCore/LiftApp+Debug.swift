import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// The debug entry Android's `-seedSampleData`, `-outOfStep`, `-strengthBlock`, `-forgotClass`, `-gymSauna`, `-askRecovery`,
// `-startSession`, `-sessionAt`, `-macro` and `-sharedProfile` launch arguments use, so a screen can be looked at without living three
// weeks or playing a session to it (`SampleLifter` does both; its rules are LiftEngine's), or having Stadig Macro on the phone. The
// states iOS's debug launch reaches have its names for them; the last two are Android's own. Kotlin calls it in debug builds only (P72);
// a release build never does.

extension LiftApp {
    /// Moves the app to the states a debug launch asks for (a `DebugSession`), in iOS's order, and returns the status as `BridgeJSON`
    /// of an `AppStatus`:
    /// - `sharedProfile`: Stadig Macro has set the profile up already, where nobody is set up here;
    /// - `seedSampleData`: the sample lifter's three weeks (`SampleLifter.life`), in a store with nobody in it;
    /// - `outOfStep`: a training block in the assessment's place from today, then a schedule of a day a week more, so Plan and Today say
    ///   it's out of step;
    /// - `strengthBlock`: a block for strength alone in the assessment's place from today, for its effort and its fast sets;
    /// - `forgotClass`: the Thursday class of the week Today asks about is unlogged, and setup dated three weeks back so it's asked about;
    /// - `gymSauna`: the gym gets a sauna;
    /// - `askRecovery`: the gym is one from before setup asked about a sauna, with neither room, so Today asks;
    /// - `macro`: what Stadig Macro has shared (`MacroSeed`);
    /// - `startSession`: today's session is started, if none is running;
    /// - `sessionAt`: the running session is moved to that point (`SampleLifter.Point`; one that isn't a point is `set`), or for
    ///   `summary` done as the sample lifter would and finished with `SampleLifter.todaysFeedback`, its summary the status's.
    public func debugSession(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let arguments: DebugSession = try Self.decode(argumentsJSON)
        try restoreLive(moment)
        if arguments.sharedProfile { try seedSharedProfile(moment) }
        if arguments.seedSampleData { try seedSampleLifter(moment) }
        if arguments.outOfStep { try fallOutOfStep(moment) }
        if arguments.strengthBlock { try startStrengthBlock(moment) }
        if arguments.forgotClass { try forgetClass(moment) }
        if arguments.gymSauna { try addSauna(moment) }
        if arguments.askRecovery { try unanswerRecovery(moment) }
        if let seed = arguments.macro.flatMap(MacroSeed.init) { try seedMacro(seed, moment) }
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

    /// `-seedSampleData`: the sample lifter, up to yesterday, as iOS's `SampleData.seedIfEmpty` saves it. The steps are at every launch that
    /// asks for it, seeded or not, until Health Connect has some: they're in no record.
    private func seedSampleLifter(_ moment: Moment) throws(LiftCoreError) {
        if !health.hasSampleSteps {
            health.hasSampleSteps = true
            screensAreBehind()
        }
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

    /// What Stadig Macro can have shared, for `-macro`.
    enum MacroSeed: String, CaseIterable {
        /// Three weeks into a cut of eleven.
        case cut
        /// A cut that ends in the third week of the block there is, or of one from today, and then maintenance.
        case plan
        /// Set up, and with no phase yet.
        case learning
        /// Thirty hours into a fast of forty-eight.
        case fast
        /// Its scores, with six weeks behind them, and `cut`.
        case scores
        /// `cut`, last touched twenty-nine days ago.
        case old
        /// Half a file.
        case damaged
        /// One from a version after this.
        case newer
    }

    /// `-macro`: its files in the folder this launch has of its own, as they'd be once handed over. Never in the real one, where a made-up
    /// plan would be Stadig Macro's until it next publishes.
    private func seedMacro(_ seed: MacroSeed, _ moment: Moment) throws(LiftCoreError) {
        guard temporaryFolder != nil else { return Self.log.error("-macro needs a store in memory: the real files are left alone") }
        let today = moment.today
        func phase(_ kind: PhaseKind, from start: Day, weeks: Int) -> NutritionPhase {
            NutritionPhase(kind: kind, plannedWeeks: weeks, start: start, source: .macroTrack)
        }
        func publish(_ now: NutritionPhase?, then upcoming: [NutritionPhase] = [], fast: PublishedFast? = nil, daysAgo: Int = 0) throws {
            let updated = daysAgo == 0 ? moment.now : today.adding(days: -daysAgo).date(timeZone: moment.zone)
            let summary = NutritionSummary(phase: now, upcoming: upcoming, maintenanceKcal: 2_600, days: [], fast: fast, updated: updated)
            try sharedFiles.write(summary, to: .nutrition, by: .macroTrack, now: updated, pastTheCopy: true)
        }
        let cut = phase(.cut, from: today.adding(weeks: -3), weeks: 11)
        do {
            switch seed {
            case .cut: try publish(cut)
            case .plan:
                let block = try current(moment).analysis?.block?.start ?? today
                let upTo = block.adding(weeks: 3)
                try publish(phase(.cut, from: upTo.adding(weeks: -8), weeks: 8), then: [phase(.maintenance, from: upTo, weeks: 6)])
            case .learning: try publish(nil)
            case .fast: try publish(nil, fast: PublishedFast(start: moment.now.addingTimeInterval(-30 * 3600), goalHours: 48))
            case .scores:
                try publish(cut)
                try seedMacrosScores(moment)
            case .old: try publish(cut, daysAgo: StatsBoard.staleDays + 1)
            case .damaged, .newer:
                try publish(cut)
                let url = sharedFiles.directory.appending(path: SharedKey.nutrition.path)
                let file = try Data(contentsOf: url)
                let newer = String(decoding: file, as: UTF8.self)
                    .replacing("\"schemaVersion\":\(NutritionSummary.schemaVersion)", with: "\"schemaVersion\":99")
                try (seed == .newer ? Data(newer.utf8) : file.prefix(file.count / 2)).write(to: url)
            }
        } catch let error as LiftCoreError {
            throw error
        } catch {
            throw .storage("Couldn't seed Stadig Macro's files: \(LogWords.of(error))")
        }
        try reload(moment)
    }

    private func seedMacrosScores(_ moment: Moment) throws {
        let now: [(stat: StatKind, score: Double, label: String)] = [(.vitality, 71, "Steady"), (.discipline, 64, "Most days")]
        let stats = now.map { StatReading(stat: $0.stat, score: $0.score, label: $0.label, trend: .onPace, updated: moment.now) }
        // A tenth of a point a day, up to today's.
        var history: [StatKind: [ScorePoint]] = [:]
        for one in now {
            history[one.stat] = (0...42).reversed().map { ScorePoint(day: moment.today.adding(days: -$0), score: one.score - Double($0) / 10) }
        }
        try sharedFiles.write(
            AppSummary(app: .macroTrack, updated: moment.now, stats: stats), to: .summary(.macroTrack), by: .macroTrack, now: moment.now,
            pastTheCopy: true)
        try sharedFiles.write(
            ScoreHistory(app: .macroTrack, stats: history), to: .scores(.macroTrack), by: .macroTrack, now: moment.now, pastTheCopy: true)
    }

    /// `-sharedProfile`: somebody who set up Stadig Macro a month ago, for a setup here to go on from. Nothing where somebody is set up.
    private func seedSharedProfile(_ moment: Moment) throws(LiftCoreError) {
        guard temporaryFolder != nil else { return Self.log.error("-sharedProfile needs a store in memory: the real files are left alone") }
        guard try current(moment).profile == nil else { return }
        let made = moment.today.adding(days: -30).date(timeZone: moment.zone)
        let profile = SharedProfile(
            goals: [.leaner, .stronger], schedule: TrainingSchedule(daysPerWeek: 3, minutesPerSession: 60), experience: .intermediate,
            sex: .female, birthYear: moment.today.year - 34, heightCm: 168, units: UnitPreference(weight: .kg, length: .cm),
            createdBy: .macroTrack, createdAt: made, updatedAt: made)
        do {
            try sharedFiles.write(profile, to: .profile, by: .macroTrack, now: made, pastTheCopy: true)
        } catch {
            throw .storage("Couldn't seed the shared profile: \(LogWords.of(error))")
        }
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
            zones: zones(state, moment), sessionsDone: state.sessions.count,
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
