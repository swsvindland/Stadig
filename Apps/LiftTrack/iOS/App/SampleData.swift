#if DEBUG
import Foundation
import ExerciseLibrary
import LiftEngine
import SystemCore
import SystemStore

/// `-seedSampleData`: the sample lifter (`SampleLifter.life`), three weeks into the assessment, with the
/// steps and the scores the phone would have by now.
@MainActor
enum SampleData {
    static func seedIfEmpty(_ model: AppModel) {
        guard model.profile == nil else { return }
        let life = SampleLifter.life(
            today: .today, timeZone: .current, device: "iPhone", catalog: model.catalog, nutrition: model.nutrition, zones: nil)
        let store = model.store
        store.save(ProfileRecord(life.profile))
        store.save(life.measurements.map { MeasurementRecord($0) })
        store.save(life.gym)
        store.save(life.settings)
        store.save(life.block)
        store.save(life.sessions)
        store.save(life.activities.map { ActivityRecord(log: $0) })
        store.save(life.mobility.map { MobilityRecord($0) })
        store.save(BenchmarkRecord(life.benchmark))
        model.steps = steps()
        model.reload()
        // The scores day by day since they began, arriving at today's.
        store.save(SampleLifter.scores(arrivingAt: model.stats, since: life.start, today: model.today, timeZone: .current))
        model.recompute()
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
