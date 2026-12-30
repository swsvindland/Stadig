import ExerciseLibrary
import Foundation
import SystemCore

/// The session as a tape, which the scoreboard has beside the set (the iPad's, and a wide Android window's): each exercise with its sets
/// as ticks, when each one still to come should start and a line of what it is, then the rest and when it should all be done.
public struct TapeFacts: Equatable, Sendable {
    /// A set as its tick on the tape.
    public struct Tick: Equatable, Sendable {
        public enum State: Equatable, Sendable {
            case done(SetRating?)
            /// In front of you.
            case now
            /// In front of you once the rest is over.
            case next
            case open
            case skipped
        }

        public var state: State
        /// A fast set, drawn shorter than a work set as it's less of one.
        public var fast: Bool

        public init(_ state: State, fast: Bool = false) {
            self.state = state
            self.fast = fast
        }
    }

    /// What the tape says under an exercise.
    public enum Line: Equatable, Sendable {
        /// "Set 2 of 3 · 60 kg × 8": the set in front of you. `target` is a styled set's first set alone: the board beside the tape has
        /// its parts in full, and the whole line runs past the tape's two lines.
        case set(SetPosition, style: SetStyle?, target: SetLineFacts)
        /// "Rest, then set 2 of 3".
        case restThenSet(SetPosition, style: SetStyle?)
        case mobilityTest
        case restThenMobility
        /// In the engine's words: what a piece asks for (`ConditioningPlan.summary`), or what was done in it (`LiveItem.cardioLine`).
        case cardio(String)
        case restThenCardio
        case done
        case skipped
        /// "3 × 8 · 60 kg": a lift still to do. `styled` is the engine's own words where that isn't all of it, for a styled set and for the
        /// fast ones after the work.
        case sets(count: Int, reps: Int, seconds: Int?, styled: String?, load: LoadReading?)
        /// Anything else still to do, by its block's label.
        case block(SessionBlockKind)
    }

    public struct Row: Equatable, Sendable {
        /// The item's id.
        public var id: UUID
        public var exerciseID: String
        /// When it should start (`SessionTimeline.starts`); nil once it's begun or been skipped, and for the sauna, which comes after the gym.
        public var start: Date?
        /// Whether each warm-up is done or skipped.
        public var warmups: [Bool]
        /// The sets after them.
        public var ticks: [Tick]
        public var line: Line
        /// The exercise in front of you, during the rest before it too.
        public var current: Bool
        /// Nothing left to do in it.
        public var done: Bool
    }

    /// The assessment, a deload or the block's week, from 1; nil for a session outside a block.
    public var stage: HeroFacts.Stage?
    public var checkIn: Bool
    /// One for each exercise, in the session's order.
    public var rows: [Row]
    public var resting: Bool
    /// Seconds: the whole of the rest being taken, or of the one after the set in front of you. Nil when there's none.
    public var restAfter: Int?
    /// When the last set should be done; nil once it is.
    public var doneBy: Date?

    /// `rest` is the one being taken, nil once its time is up (`LiveSession.activeRest`).
    public static func of(
        _ live: LiveSession, rest: RestState?, now: Date, catalog: ExerciseCatalog, unit: WeightUnit, distance: DistanceUnit
    ) -> TapeFacts {
        let timeline = live.timeline(now: now)
        let current = live.current
        let rows = live.items.enumerated().map { index, item in
            let set = current?.item == index ? current?.set : nil
            return Row(
                id: item.id, exerciseID: item.exerciseID, start: timeline.starts[item.id],
                warmups: item.sets.filter { $0.prescription.kind == .warmup }.map { !$0.isOpen },
                ticks: ticks(item, now: set, resting: rest != nil),
                line: line(item, now: set, resting: rest != nil, exercise: catalog.resolve(item.exerciseID), unit: unit, distance: distance),
                current: set != nil, done: item.isDone)
        }
        let seconds = rest.map { Int(whole: $0.endsAt.timeIntervalSince($0.started).rounded()) } ?? live.restAfterCurrentSet
        return TapeFacts(
            stage: live.plan.stage, checkIn: live.plan.checkIn, rows: rows, resting: rest != nil, restAfter: seconds > 0 ? seconds : nil,
            doneBy: live.isComplete ? nil : timeline.doneBy)
    }

    private static func ticks(_ item: LiveItem, now: Int?, resting: Bool) -> [Tick] {
        item.sets.indices.filter { item.sets[$0].prescription.kind != .warmup }.map { index in
            let set = item.sets[index]
            let ahead: Tick.State = now == index ? (resting ? .next : .now) : set.skipped ? .skipped : .open
            return Tick(set.logged.map { .done($0.rating) } ?? ahead, fast: set.prescription.kind == .fast)
        }
    }

    /// `now` is the set in front of you, in the exercise it's in.
    private static func line(
        _ item: LiveItem, now: Int?, resting: Bool, exercise: Exercise, unit: WeightUnit, distance: DistanceUnit
    ) -> Line {
        let work = item.sets.filter(\.prescription.kind.countsAsWork)
        if let now {
            if item.mobilityTest != nil { return resting ? .restThenMobility : .mobilityTest }
            if let conditioning = item.plan.conditioning { return resting ? .restThenCardio : .cardio(conditioning.summary) }
            let prescription = item.sets[now].prescription
            let place = SetPosition(now, in: item.sets)
            return resting
                ? .restThenSet(place, style: prescription.style)
                : .set(place, style: prescription.style, target: SetLineFacts.firstSet(prescription, exercise: exercise, unit: unit))
        }
        // A cardio piece says what was done: its sets say nothing.
        if item.isDone { return item.skipped ? .skipped : item.cardioLine(distance).map(Line.cardio) ?? .done }
        if let conditioning = item.plan.conditioning { return .cardio(conditioning.summary) }
        guard item.plan.isStrength, let first = work.first?.prescription else { return .block(item.plan.block) }
        // "3 × 8 · 60 kg", as a program lists it; "2 × 12, then a drop set · 45 kg", as Today does.
        let fast = item.plan.fastSets.count
        let styled =
            work.compactMap(\.prescription.style).first.map {
                SetStyles.summary(sets: work.reduce(0) { $0 + $1.prescription.volumeSets }, reps: "\(first.targetReps)", style: $0)
            } ?? (fast > 0 ? FastSets.summary("\(work.count) × \(first.seconds.map(DurationWords.of) ?? "\(first.targetReps)")", fast: fast) : nil)
        let load = first.loadKg.flatMap { $0 > 0 && exercise.loadBasis != .none ? LoadReading(kg: $0, unit: unit, basis: exercise.loadBasis) : nil }
        return .sets(count: work.count, reps: first.targetReps, seconds: first.seconds, styled: styled, load: load)
    }
}
