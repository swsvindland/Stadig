import ExerciseLibrary
import Foundation
import SystemCore

/// The sample lifter: a consistent, honest lifter the debug builds (`-seedSampleData`, `-sessionAt`)
/// use to fill history and to move a session to a point. Only debug builds call it, but it is
/// compiled everywhere so the Android debug build reaches the same states by the same names.
public enum SampleLifter {
    /// The lifter's one-rep maxes, fresh, on the first day of the sample: what each set is worked
    /// out from (`perform`).
    public static let truth: [String: Double] = [
        "barbell-back-squat": 140, "conventional-deadlift": 165, "barbell-bench-press": 92,
        "barbell-incline-bench-press": 78, "barbell-overhead-press": 55, "pull-up": 108, "barbell-row": 80,
    ]

    /// What the lifter manages in each mobility test, every time: the hips are the weak area.
    public static let mobility: [MobilityTest: Double] = [
        .hip9090: 1, .deepSquatHold: 35, .kneeToWallFist: 3, .toeTouch: 2, .overheadReach: 2, .openBook: 2,
    ]

    /// How much stronger than on the first day the lifter is after so many sessions.
    public static func growth(after sessions: Int) -> Double { 1 + 0.004 * Double(sessions) }

    /// `-sessionAt summary`: today's session, begun by `-startSession`, done the whole way through as
    /// the sample lifter would, each set after its rest, with a Watch on (its heart rate ending the
    /// rests it guides once recovered), begun so it ends at `now`. Today is a good day on the main
    /// lifts, as a session that ends on a new best is, each one's last set taken a few reps past what
    /// was asked: the smallest good day, from 2% over the lifter's trend, on which the session moves
    /// Strength a whole point, so the summary has Strength's gain whichever day of the week the sample
    /// lands on. Its days are read in `timeZone`, never the process's.
    public static func doneToday(
        _ started: LiveSession, state: LiftState, analysis: LiftAnalysis, environment: SessionEnvironment, zones: HeartRateZones,
        sessionsDone: Int, now: Date, timeZone: TimeZone
    ) -> LiveSession {
        let trend = growth(after: sessionsDone)
        // Everything in a session is timed from its start, so a session done from the same start is
        // the same session wherever it's begun.
        func run(onAGoodDay boost: Double) -> (session: LiveSession, end: Date) {
            var session = started
            let end = perform(
                &session, growth: trend, mainLifts: boost, environment: environment, begin: started.startedAt, timed: true, heartRate: zones)
            return (session, end)
        }
        func strength(with session: LiveSession, end: Date) -> Int? {
            var after = state
            after.sessions.append(trialRecord(session, end: end, timeZone: timeZone))
            return Analyst.analyse(after).strength.overall.map { Int($0.rounded()) }
        }
        let before = analysis.strength.overall.map { Int($0.rounded()) }
        let boost =
            stride(from: 1.02, through: 1.12, by: 0.01).first { boost in
                let trial = run(onAGoodDay: boost)
                guard let before, let after = strength(with: trial.session, end: trial.end) else { return false }
                return after > before
            } ?? 1.03
        // Begun as long ago as it takes, so it ends now.
        let length = run(onAGoodDay: boost).end.timeIntervalSince(started.startedAt)
        var live = started
        live.startedAt = now.addingTimeInterval(-length)
        perform(&live, growth: trend, mainLifts: boost, environment: environment, begin: live.startedAt, timed: true, heartRate: zones)
        return live
    }

    /// The session as it would be saved if it ended at `end`, its days read in `timeZone`: what a good day is tried against.
    static func trialRecord(_ session: LiveSession, end: Date, timeZone: TimeZone) -> SessionRecord {
        session.record(feedback: nil, now: end, timeZone: timeZone)
    }

    /// What `-sessionAt summary` answers when it finishes: soreness 1, no joints, energy 4.
    public static let todaysFeedback = SessionFeedback(soreness: 1, jointPain: [], energy: 4)

    /// The points `-sessionAt` moves a session to.
    public enum Point: String, CaseIterable, Sendable {
        case lift, set, rest, fast, mobility, heat, summary
        case restPause = "rest-pause"
        case dropSet = "drop-set"
        case mobilityTest = "mobility-test"
        case mobilityHold = "mobility-hold"
        case cardio, cardioBaseline
    }

    /// `-sessionAt <point>` for every point but summary (`doneToday`, which needs the whole state):
    /// moves a session begun by `-startSession` on to that point. A point that has nothing to move
    /// to (summary here, a session with no lift to put a style on, or one with no mobility test or cardio)
    /// leaves it as it was.
    ///
    /// - lift: the first main lift (main comes first, so there's nothing to skip);
    /// - set: past its warm-ups to the first work set;
    /// - rest: into the rest after that set;
    /// - fast: past its work sets, each rated Easy, to a strength block's first fast set (the first work set on a lift without any);
    /// - heat: everything before the sauna skipped, for its thermometer;
    /// - mobility: everything before the mobility block skipped, the clock 55 minutes back so the prompt shows;
    /// - mobility-test, mobility-hold: the session's mobility test, made the 90/90 switches (rated) or the deep squat
    ///   (a hold) whatever the day's is, and everything before it skipped;
    /// - cardio, cardioBaseline: everything before the session's cardio skipped, with its target or as the first time on that machine;
    /// - rest-pause, drop-set: the last accessory ending in that style whatever the week (swapped first for a lift
    ///   that takes it when it doesn't), and everything before that set skipped, so the logger opens on it.
    public static func advance(
        _ live: inout LiveSession, to point: Point, environment: SessionEnvironment, catalog: ExerciseCatalog,
        startingLoad: (LiveSet, Int, LiveItem, Exercise) -> Double, now: Date
    ) {
        switch point {
        case .summary:
            return
        case .cardio, .cardioBaseline:
            guard let index = live.items.firstIndex(where: { $0.plan.conditioning != nil }) else { return }
            if point == .cardioBaseline, let asked = live.items[index].plan.conditioning?.target {
                live.items[index].plan.conditioning = CardioProgression.plan(
                    for: catalog.resolve(live.items[index].exerciseID), slice: asked.slice, window: asked.window, easy: false, logs: [],
                    distance: asked.distance)
            }
            for earlier in live.items.indices where earlier < index && !live.items[earlier].isDone { live.skip(item: earlier, now: now) }
            live.endRest(now: now)
        case .restPause, .dropSet:
            let style: SetStyle = point == .restPause ? .restPause : .dropSet
            guard
                let index = live.items.indices.last(where: { live.items[$0].plan.block == .accessory && live.items[$0].plan.isStrength })
                    ?? live.items.indices.last(where: { live.items[$0].plan.isStrength && live.items[$0].plan.block != .main })
            else { return }
            let standIn = catalog.resolve(style == .restPause ? "lat-pulldown" : "seated-leg-curl")
            if SetStyles.style(for: catalog.resolve(live.items[index].exerciseID)) != style {
                live.swap(item: index, to: standIn, environment: environment, now: now)
            }
            var item = live.items[index]
            let exercise = catalog.resolve(item.exerciseID)
            // Two straight work sets at a weight, a stand-in never done before included, to make one of.
            var work = SetStyles.straight(item.sets.filter(\.prescription.kind.countsAsWork).map(\.prescription))
            while work.count < 2, let last = work.last { work.append(last) }
            for i in work.indices {
                work[i].kind = .working
                if work[i].loadKg == nil {
                    work[i].loadKg = startingLoad(LiveSet(prescription: work[i]), 0, item, exercise)
                }
            }
            let styled = SetStyles.styled(work, style: style, increments: environment.increments(for: exercise))
            item.sets = item.sets.filter { $0.prescription.kind == .warmup } + styled.map { LiveSet(prescription: $0) }
            let target = item.sets.lastIndex { $0.prescription.style != nil } ?? item.sets.count - 1
            live.items[index] = item
            if let group = item.plan.supersetGroup, live.items.contains(where: { $0.id != item.id && $0.plan.supersetGroup == group }) {
                live.splitSuperset(item: index, now: now)
            }
            for earlier in live.items.indices where earlier != index && !live.items[earlier].isDone && earlier < index {
                live.skip(item: earlier, now: now)
            }
            for set in 0..<target { live.skipSet(item: index, set: set, now: now) }
            live.endRest(now: now)
        case .mobilityTest, .mobilityHold:
            guard let index = live.items.firstIndex(where: { $0.mobilityTest != nil }) else { return }
            live.items[index].take(point == .mobilityHold ? .deepSquatHold : .hip9090)
            for earlier in live.items.indices where earlier < index && !live.items[earlier].isDone { live.skip(item: earlier, now: now) }
            live.endRest(now: now)
        case .heat:
            while let current = live.current, live.items[current.item].plan.block != .recovery { live.skip(item: current.item, now: now) }
        case .mobility:
            while let current = live.current, live.items[current.item].plan.block != .cooldown { live.skip(item: current.item, now: now) }
            live.startedAt = now.addingTimeInterval(-55 * 60)
        case .lift, .set, .rest, .fast:
            // Each set logged a moment after the one before, as `Date()` was: the last one logged is found by its date.
            var clock = now
            while let current = live.current, live.items[current.item].plan.block != .main { live.skip(item: current.item, now: now) }
            guard point != .lift else { return }
            // A set with no weight yet (a fresh assessment's) takes the starting load, as the person's first log of it would; logged
            // with none it reads 0.
            func load(_ current: (item: Int, set: Int)) -> Double? {
                let item = live.items[current.item]
                let set = item.sets[current.set]
                return set.prescription.loadKg ?? startingLoad(set, current.set, item, catalog.resolve(item.exerciseID))
            }
            while let current = live.current, live.items[current.item].sets[current.set].prescription.kind == .warmup {
                let set = live.items[current.item].sets[current.set].prescription
                _ = live.log(
                    item: current.item, set: current.set, reps: set.targetReps, loadKg: load(current), rating: nil, environment: environment,
                    now: clock)
                clock.addTimeInterval(0.001)
            }
            if point == .fast, let first = live.current, let fast = live.items[first.item].sets.firstIndex(where: { $0.prescription.kind == .fast }) {
                for set in first.set..<fast {
                    _ = live.log(
                        item: first.item, set: set, reps: live.items[first.item].sets[set].prescription.targetReps,
                        loadKg: load((first.item, set)), rating: .green, environment: environment, now: clock)
                    clock.addTimeInterval(0.001)
                }
            }
            if point == .rest, let current = live.current {
                let set = live.items[current.item].sets[current.set].prescription
                _ = live.log(
                    item: current.item, set: current.set, reps: set.targetReps, loadKg: load(current), rating: .orange, environment: environment,
                    now: clock)
            } else {
                live.endRest(now: now)
            }
        }
    }

    /// Performs a session the way a consistent, honest lifter would, and returns when it ended:
    /// `growth` over the first day's strength, and the main lifts `mainLifts` over that, a good day,
    /// when their last sets go past the reps asked for. The history's sessions are a set every 100
    /// seconds; a `timed` one waits out each rest and takes as long as each set would, and with
    /// `heartRate` sends readings as a Watch would, which end the rests heart rate guides once it's
    /// back down.
    @discardableResult
    public static func perform(
        _ live: inout LiveSession, growth: Double, mainLifts: Double = 1, environment: SessionEnvironment, begin: Date, timed: Bool = false,
        heartRate zones: HeartRateZones? = nil
    ) -> Date {
        var clock = begin
        var guardCount = 0
        var begun: Set<Int> = []
        var pulse = Pulse(at: begin)
        while let (i, s) = live.current, guardCount < 300 {
            guardCount += 1
            // A rest heart rate ends works the set's reps out again for the rest taken: read it after.
            if timed, let zones { clock = pulse.rest(&live, from: clock, zones: zones) }
            let item = live.items[i]
            let prescription = item.sets[s].prescription
            let set = item.plan.isStrength ? attempt(item, s, growth: growth, mainLifts: mainLifts, environment: environment) : nil
            if timed {
                let end = done(
                    item, prescription, reps: set?.reps ?? prescription.targetReps, after: clock, rest: live.rest,
                    settingUp: item.plan.isStrength && !begun.contains(i))
                if let zones {
                    pulse.work(&live, until: end, item: item, prescription: prescription, reps: set?.reps ?? prescription.targetReps, zones: zones)
                }
                clock = end
            } else {
                clock = clock.addingTimeInterval(100)
            }
            begun.insert(i)
            if item.plan.role == .conditioning {
                live.logConditioning(
                    item: i, minutes: item.plan.conditioning?.minutes ?? 10, averageHeartRate: 128, zoneMinutes: [2: 10],
                    result: cardio(item, environment: environment), now: clock)
                continue
            }
            if let test = item.mobilityTest {
                live.logMobility(item: i, value: mobility[test] ?? 0, painful: false, now: clock)
                continue
            }
            guard let set else {
                live.log(
                    item: i, set: s, reps: prescription.targetReps, loadKg: nil, rating: nil, seconds: prescription.seconds,
                    environment: environment, now: clock)
                continue
            }
            live.log(
                item: i, set: s, reps: set.reps, loadKg: set.load, rating: set.rating, parts: prescription.parts, environment: environment,
                now: clock)
        }
        return clock
    }

    /// What the lifter does on a cardio piece: what it asks, just right. The first time on a machine that's where its control
    /// starts, and where no amount is asked, what the minutes hold there.
    private static func cardio(_ item: LiveItem, environment: SessionEnvironment) -> CardioResult? {
        let exercise = environment.catalog.resolve(item.exerciseID)
        guard let plan = item.plan.conditioning else { return nil }
        var result = CardioResult(setting: plan.target?.setting, rating: .orange, seconds: plan.minutes * 60)
        guard let spec = plan.spec(for: exercise) else { return result }
        let start = CardioNumbers(intensity: plan.target?.intensity ?? spec.intensity.start, amount: spec.amount.start)
        let takes = CardioProgression.minutes(start, of: exercise, logs: environment.cardio[exercise.id] ?? [])
        let amount = CardioScale(spec.amount, distance: plan.target?.distance ?? .km)
        let held = takes > 0 ? amount.rounded(start.amount * Double(plan.minutes) / takes) : start.amount
        result.numbers = CardioNumbers(intensity: start.intensity, amount: plan.target?.amount ?? held)
        return result
    }

    /// What the lifter does with a lifting set: its reps, at what weight, and how it felt. A warm-up
    /// as asked; a rep-out all there is; a work set as asked when it's in them (rated Easy with three
    /// or more left), else what's there, missed. On a good day a main lift's last set goes on while
    /// there are two reps in it, a few at most.
    private static func attempt(
        _ item: LiveItem, _ s: Int, growth: Double, mainLifts: Double, environment: SessionEnvironment
    ) -> (reps: Int, load: Double, rating: SetRating?) {
        let prescription = item.sets[s].prescription
        let exercise = environment.catalog.resolve(item.exerciseID)
        let fresh = (truth[exercise.id] ?? defaultTruth(exercise)) * growth * (item.plan.block == .main ? mainLifts : 1)
        let e1rm = fresh * (1 - 0.02 * Double(item.loggedSets.filter { $0.kind.countsAsWork }.count))
        let guess = OneRepMax.loggedLoad(forEffective: OneRepMax.load(e1rm: fresh, reps: 10, rir: 3), basis: exercise.loadBasis, bodyweightKg: 82)
        let load = prescription.loadKg ?? environment.increments(for: exercise).round(max(0, guess), down: true)
        let effective = OneRepMax.effectiveLoad(load, basis: exercise.loadBasis, bodyweightKg: 82)
        let capacity = effective > 0 ? Int(OneRepMax.repsToFailure(e1rm: e1rm, at: effective)) : 15
        switch prescription.kind {
        case .warmup, .fast: return (prescription.targetReps, load, nil)
        case .repOut: return (capacity, load, nil)
        default:
            if capacity < prescription.targetReps { return (capacity, load, .red) }
            var reps = prescription.targetReps
            let last = !item.sets.indices.contains { $0 > s && item.sets[$0].isOpen && item.sets[$0].prescription.kind.countsAsWork }
            if mainLifts > 1, item.plan.block == .main, last { reps = max(reps, min(capacity - 2, reps + 3)) }
            return (reps, load, capacity - reps >= 3 ? .green : .orange)
        }
    }

    /// When a set is done, from the last thing done, at the pace the plan's length assumes
    /// (`SessionPlan.estimatedMinutes`): the rest running out, getting set up for a lift, then the
    /// set itself, three seconds a rep done and a few to start, or its time, or the conditioning's minutes.
    private static func done(
        _ item: LiveItem, _ prescription: SetPrescription, reps: Int, after clock: Date, rest: RestState?, settingUp: Bool
    ) -> Date {
        let waiting = rest.map { max(0, $0.endsAt.timeIntervalSince(clock)) } ?? 0
        let work: TimeInterval =
            if item.plan.role == .conditioning {
                TimeInterval((item.plan.conditioning?.minutes ?? 10) * 60)
            } else if let seconds = prescription.seconds {
                TimeInterval(seconds)
            } else {
                15 + 3 * TimeInterval(reps)
            }
        return clock.addingTimeInterval(waiting + (settingUp ? 45 : 0) + work)
    }

    /// The sample lifter's heart rate, read every five seconds as the Watch sends it: climbing
    /// through a set toward its peak (higher for a main lift than an accessory, low for a warm-up or
    /// a drill, Zone 2 for the conditioning), and falling back toward 100 through the rest after it.
    private struct Pulse {
        var bpm = 95.0
        var peak = 95.0
        var settled: Date

        init(at start: Date) { settled = start }

        /// Through the rest running from `clock`: readings until heart rate ends it (`LiveSession.record`
        /// says it's recovered while it runs) or its time is up. Returns when the rest ended.
        mutating func rest(_ live: inout LiveSession, from clock: Date, zones: HeartRateZones) -> Date {
            guard let rest = live.rest, rest.endsAt > clock else { return clock }
            var time = clock.addingTimeInterval(5)
            while time < rest.endsAt {
                bpm = 100 + (peak - 100) * exp(-time.timeIntervalSince(settled) / 40)
                if live.record(heartRate: bpm.rounded(), zones: zones, now: time) {
                    live.endRest(now: time)
                    return time
                }
                time.addTimeInterval(5)
            }
            return clock
        }

        /// Through a set ending at `end`: from where heart rate was, up to the set's peak.
        mutating func work(
            _ live: inout LiveSession, until end: Date, item: LiveItem, prescription: SetPrescription, reps: Int, zones: HeartRateZones
        ) {
            let seconds = Double(prescription.seconds ?? (15 + 3 * reps))
            let top: Double =
                if item.plan.role == .conditioning {
                    128
                } else if !item.plan.isStrength {
                    105
                } else if !prescription.kind.countsAsWork {
                    115
                } else {
                    item.plan.block == .main ? 150 : 140
                }
            let from = bpm
            var time = end.addingTimeInterval(-seconds)
            while time <= end {
                bpm = from + (top - from) * min(1, 1 - end.timeIntervalSince(time) / seconds)
                live.record(heartRate: bpm.rounded(), zones: zones, now: time)
                time.addTimeInterval(5)
            }
            peak = max(bpm, top)
            settled = end
        }
    }

    private static func defaultTruth(_ exercise: Exercise) -> Double {
        switch exercise.loadBasis {
        case .perHand: 32
        case .bodyweightPlus: 100
        case .assisted: 90
        default: exercise.isCompound ? 110 : 60
        }
    }
}
