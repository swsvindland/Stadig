import ExerciseLibrary
import Foundation
import SystemCore

// The scoreboard's left two thirds, before any words: what shows there, and what it says about the set in front of you.

/// What fills the scoreboard beside the tape.
public enum BoardPane: Equatable, Sendable {
    /// Another exercise, opened from the tape.
    case exercise(Int)
    case rest(RestState)
    /// The question before mobility.
    case mobility
    /// The set in front of you, at the scoreboard's size.
    case set(item: Int, set: Int, FloorSet)
    /// What the board has no size of its own for, so the session's usual logger: a conditioning piece, the sauna, a mobility test, and
    /// a session with every set done. The exercise it's of, but for that last.
    case logger(Int?)

    /// `rest` is the one being taken, nil once its time is up (`LiveSession.activeRest`).
    public static func of(_ live: LiveSession, look: SessionLook, rest: RestState?, asksMobility: Bool, catalog: ExerciseCatalog) -> BoardPane {
        if let index = look.away(in: live) { return .exercise(index) }
        if let rest { return .rest(rest) }
        if asksMobility { return .mobility }
        guard let (item, set) = live.current, let kind = FloorSet(current: live, catalog: catalog) else { return .logger(live.current?.item) }
        return .set(item: item, set: set, kind)
    }
}

/// What goes on the bar for a set: one side's plates, heaviest first, and the empty bar, in the gym's unit.
public struct PlateLoad: Equatable, Sendable {
    public var perSide: [Double]
    public var unit: WeightUnit
    public var bar: Double

    /// The plates one side carries together.
    public var side: Double { perSide.reduce(0, +) }
    /// Each plate in kilograms, which the drawing sizes it by.
    public var kilograms: [Double] { perSide.map(unit.toKilograms) }

    /// Nil with nothing to put on, and for a load the gym's plates don't make.
    public init?(_ perSide: [Double]?, unit: WeightUnit, bar: Double) {
        guard let perSide, !perSide.isEmpty else { return nil }
        self.perSide = perSide
        self.unit = unit
        self.bar = bar
    }

    /// A set's, when its exercise is a lift loaded with plates.
    public static func of(_ item: LiveItem, exercise: Exercise, loadKg: Double, increments: GymIncrements) -> PlateLoad? {
        guard item.plan.isStrength, exercise.equipment.platePaired else { return nil }
        let unit = increments.gym.unit
        return PlateLoad(increments.platesPerSide(loadKg), unit: unit, bar: unit.fromKilograms(increments.barKg))
    }
}

/// The set in front of you, as the scoreboard says it.
public struct BoardFacts: Equatable, Sendable {
    /// What the eyebrow begins with.
    public enum Lead: Equatable, Sendable {
        /// A styled set still to do, which says more about the set in front of you than that it's paired.
        case style(SetStyle)
        case superset
        case block(SessionBlockKind)
    }

    /// What the board asks for, which is also what its buttons do.
    public enum Prompt: Equatable, Sendable {
        case rate
        case warmup
        case fast
        /// As many as they can: until their form slips, or without that.
        case stopAtFormBreakdown
        case asManyAsYouCan
        case hold(seconds: Int)
        case holding
        case logWhenDone
    }

    /// A set in the strip beside "Set 2 of 3".
    public enum Segment: Equatable, Sendable { case done, now, open }

    public var lead: Lead
    /// The first primary muscle's label, for strength.
    public var muscle: String?
    /// "Exercise 1 of 6".
    public var exercise: Int
    public var exercises: Int
    public var place: SetPosition
    /// Said in place of "Set 1 of 1": a drill done once is its block, not a set.
    public var block: SessionBlockKind?
    /// The sets counted with this one; none for a set by itself.
    public var strip: [Segment]
    /// Of a work set of a lift.
    public var lastTime: LoggedSet?
    /// How a pair goes while it warms up, in the engine's words, which stands where the last time does.
    public var supersetLine: String?
    public var prompt: Prompt
    public var plates: PlateLoad?

    /// `loadKg` and `timing` are the draft's: the weight as it's set now, and whether the clock of a hold runs. `lastTime` is asked for a
    /// set by its number.
    public static func of(
        _ live: LiveSession, item index: Int, set setIndex: Int, kind: FloorSet, exercise: Exercise, loadKg: Double, timing: Bool,
        increments: GymIncrements, lastTime: (_ setNumber: Int) -> LoggedSet?
    ) -> BoardFacts {
        let item = live.items[index]
        let set = item.sets[setIndex]
        let place = SetPosition(setIndex, in: item.sets)
        let group = SetPosition.group(of: setIndex, in: item.sets)
        return BoardFacts(
            lead: item.openStyle.map(Lead.style) ?? (item.plan.supersetGroup != nil ? .superset : .block(item.plan.block)),
            muscle: exercise.kind == .strength ? exercise.primaryMuscles.first?.label : nil,
            exercise: index + 1, exercises: live.items.count, place: place,
            block: place.count <= 1 && !item.plan.isStrength ? item.plan.block : nil,
            strip: group.count > 1 ? group.map { $0 == setIndex ? .now : item.sets[$0].isOpen ? .open : .done } : [],
            lastTime: set.prescription.kind.countsAsWork && item.plan.isStrength ? lastTime(place.number) : nil,
            supersetLine: live.supersetWarmupLine(item: index), prompt: prompt(kind, set: set.prescription, timing: timing),
            plates: PlateLoad.of(item, exercise: exercise, loadKg: loadKg, increments: increments))
    }

    private static func prompt(_ kind: FloorSet, set: SetPrescription, timing: Bool) -> Prompt {
        switch kind {
        case .rated: .rate
        case .warmup: .warmup
        case .fast: .fast
        case .repOut: set.stopAtFormBreakdown ? .stopAtFormBreakdown : .asManyAsYouCan
        case .timed(let seconds): timing ? .holding : .hold(seconds: seconds)
        case .done: .logWhenDone
        }
    }
}
