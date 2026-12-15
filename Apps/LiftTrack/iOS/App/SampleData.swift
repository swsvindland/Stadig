#if DEBUG
import Foundation
import ExerciseLibrary
import LiftEngine
import SystemCore
import SystemStore

/// `-seedSampleData`: a lifter three weeks into the assessment, every session run through the
/// real engine (plan, live session, autoregulation), so the screens show realistic data.
@MainActor
enum SampleData {
    static func seedIfEmpty(_ model: AppModel) {
        guard model.profile == nil else { return }
        let start = Day.today.adding(days: -20)
        let profile = SharedProfile(
            goals: [.biggerAndStronger, .leaner], schedule: TrainingSchedule(daysPerWeek: 4, minutesPerSession: 60),
            equipment: .fullGym, experience: .intermediate,
            recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 75, intensity: 7)],
            sex: .male, birthYear: 1991, heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .liftTrack)
        var settings = LiftSettings(selfReportedPhase: .maintaining, saveToHealth: false)
        // Set up as setup does now, which asks about a sauna: neither, unless -gymSauna adds one.
        let gym = Gym.preset(.fullGym, unit: .kg).answeringRecovery([])
        settings.gymID = gym.id
        // Two full check-ins, the left arm a little behind both times.
        model.completeOnboarding(
            profile: profile, settings: settings, gym: gym,
            measurements: BodyMeasurements(
                day: start, weightKg: 82, neckCm: 39, shouldersCm: 116, chestCm: 104, waistCm: 86,
                naturalWaistCm: 82, hipsCm: 94, glutesCm: 100, armLeftCm: 35.2, armRightCm: 37,
                thighLeftCm: 58, thighRightCm: 58.5, calfLeftCm: 38, calfRightCm: 38.2))
        model.save(
            measurements: BodyMeasurements(
                day: .today.adding(days: -2), neckCm: 39, shouldersCm: 116.5, chestCm: 104.5, waistCm: 85,
                naturalWaistCm: 81, hipsCm: 93.5, glutesCm: 100, armLeftCm: 35.6, armRightCm: 37.4,
                thighLeftCm: 58.5, thighRightCm: 58.6, calfLeftCm: 38.1, calfRightCm: 38.2))
        // Move the assessment back three weeks.
        if var assessment = model.mesocycles.last {
            assessment.block.start = start
            model.save(assessment)
            var s = model.settings
            s.assessmentStart = start
            model.save(settings: s)
        }
        var day = start
        var sessionsDone = 0
        while day < .today {
            if profile.schedule.trainingDays.contains(day.weekday), let analysis = model.analysis, let next = analysis.next,
                let mesocycle = analysis.mesocycle
            {
                var context = PlanningContext(
                    catalog: model.catalog, gym: gym, profile: profile, settings: model.settings, trust: analysis.trust,
                    phase: analysis.phase, life: analysis.life, history: analysis.history, bodyweightKg: 82,
                    enduranceScore: analysis.endurance.score, sessionIndexInWeek: next.doneThisWeek)
                // The mobility a session that day would have had, its test included.
                context.mobility = analysis.mobilityHistory
                // And cardio that asks for more than the last time.
                context.cardio = analysis.cardio
                let plan = SessionPlanner.plan(next.day, of: mesocycle, on: day, context: context)
                let begin = day.date().addingTimeInterval(17.5 * 3600)
                var live = LiveSession(plan: plan, device: "iPhone", now: begin)
                let environment = SessionEnvironment(
                    catalog: model.catalog, gym: gym, trust: analysis.trust, phase: analysis.phase.effects,
                    bodyweightKg: 82, history: analysis.history, enduranceScore: nil, heartRateGuidedRest: false)
                SampleLifter.perform(&live, growth: SampleLifter.growth(after: sessionsDone), environment: environment, begin: begin)
                model.keep(
                    SessionEnding.finish(
                        live, feedback: SessionFeedback(soreness: sessionsDone % 3 == 0 ? 2 : 1, energy: 3 + sessionsDone % 2),
                        now: begin.addingTimeInterval(62 * 60), timeZone: .current, zones: model.heartRateZones, strength: nil
                    ).record)
                sessionsDone += 1
            }
            if [.tuesday, .thursday].contains(day.weekday), day < .today {
                model.save(
                    activity: ActivityLog(
                        type: .bjj, start: day.date().addingTimeInterval(19 * 3600), minutes: 75, intensity: 7,
                        martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 5, roundsBeforeGassed: 4)))
            }
            day = day.adding(days: 1)
        }
        // Every test on the first Thursday, at the check-in; the sessions took the weak area's again since.
        model.save(
            mobility: MobilityTest.current.compactMap { test in
                SampleLifter.mobility[test].map { MobilityResult(test: test, day: start.adding(days: 3), value: $0) }
            })
        model.save(benchmark: BenchmarkResult(benchmark: .stairs10min, day: start.adding(days: 4), value: 52))
        model.steps = steps()
        model.recompute()
        // The scores day by day since they began, arriving at today's.
        model.store.save(scores(arrivingAt: model.stats, since: start, today: model.today))
        model.recompute()
    }

    /// The scores each day from `start` to yesterday, as the lifter's store would have recorded them,
    /// arriving at today's: Strength climbing as the assessment found working weights, Discipline
    /// settling in, Endurance a little up, Agility steady, and Physique up a point at the second
    /// check-in, two days ago. The same path every launch.
    static func scores(arrivingAt lines: [StatLine], since start: Day, today: Day) -> [ScoreDayRecord] {
        let rise: [StatKind: Double] = [.strength: 5.2, .endurance: 1.4, .agility: 0.4, .discipline: 4.3]
        let now = lines.compactMap { line in line.sources.first { $0.app == .liftTrack }?.exact.map { (stat: line.stat, score: $0) } }
        let span = Double(max(1, start.days(until: today)))
        return stride(from: start.days(until: today), to: 0, by: -1).map { back in
            let day = today.adding(days: -back)
            var scores: [StatKind: Double] = [:]
            for (stat, score) in now {
                let wobble = 0.3 * sin(Double(day.ordinal + 7 * stat.rawValue.count))
                let then = stat == .physique ? (back > 2 ? score - 1.2 : score) : score - (rise[stat] ?? 0) * Double(back) / span + wobble
                scores[stat] = (then * 10).rounded() / 10
            }
            return ScoreDayRecord(day: day, scores: scores, updatedAt: day.at(hour: 21, minute: 0))
        }
    }

    /// Steps when Health has none (the simulator): about 5,700 a day for ten weeks, busier at
    /// weekends, and this morning's so far.
    static func steps(today: Day = .today) -> [StepDay] {
        (0...70).reversed().map { back in
            let day = today.adding(days: -back)
            let wobble = (day.ordinal * 7_919) % 2_400 - 1_200
            let weekend = day.weekday == .saturday || day.weekday == .sunday ? 1_800 : 0
            return StepDay(day: day, steps: back == 0 ? 3_150 : 5_200 + weekend + wobble)
        }
    }

    /// `-sessionAt summary`: today's session, begun by `-startSession`, done the whole way through as
    /// the sample lifter would (`SampleLifter.doneToday`), then finished, for its summary.
    static func finishToday(_ model: AppModel, now: Date = Date()) {
        guard let started = model.live, let environment = model.environment, let state = model.state, let analysis = model.analysis else { return }
        let done = SampleLifter.doneToday(
            started, state: state, analysis: analysis, environment: environment, zones: model.heartRateZones,
            sessionsDone: model.sessions.count, now: now, timeZone: .current)
        model.update { $0 = done }
        model.finish(feedback: SampleLifter.todaysFeedback)
    }

    /// `-sessionAt rest-pause|drop-set`: today's session, begun by `-startSession`, with its last
    /// accessory ending in that style (`SampleLifter.advance`).
    static func styledSet(_ model: AppModel, style: SetStyle) {
        advance(model, to: style == .restPause ? .restPause : .dropSet)
    }

    /// `-drill <id>` (with `-startSession`): today's session skipped on to its mobility block, without
    /// moving the clock (so no prompt covers the screen), and the block's first drill swapped for that
    /// one, to see each drill with its steps in a session. An unknown id, or a session with no
    /// mobility block, does nothing.
    static func showDrill(_ model: AppModel, id: String, now: Date = Date()) {
        guard let environment = model.environment, ExerciseLibrary.byID[id] != nil,
            let first = model.live?.items.firstIndex(where: { $0.plan.block == .cooldown })
        else { return }
        let drill = model.catalog.resolve(id)
        model.update { live in
            while let current = live.current, live.items[current.item].plan.block != .cooldown { live.skip(item: current.item, now: now) }
            live.swap(item: first, to: drill, environment: environment, now: now)
        }
    }

    /// `-sessionAt <point>` for every point but summary.
    static func advance(_ model: AppModel, to point: SampleLifter.Point, now: Date = Date()) {
        guard let environment = model.environment else { return }
        model.update { live in
            SampleLifter.advance(
                &live, to: point, environment: environment, catalog: model.catalog,
                startingLoad: { set, index, item, exercise in model.startingLoad(for: set, at: index, of: item, exercise: exercise) }, now: now)
        }
    }
}
#endif
