import ExerciseLibrary
import Foundation
import SystemCore

/// A cardio piece while it's done and entered: its clock, the numbers read off the machine, and how it went. The same on
/// every device, so a screen only draws it. The numbers begin at the target's, since most pieces are done as asked; the
/// first time on a machine they begin blank.
public struct CardioDraft: Hashable, Sendable {
    public enum Field: String, Codable, CaseIterable, Sendable { case intensity, amount, setting, minutes }

    public enum Stage: String, Codable, Sendable {
        case ready, running
        /// Done: the numbers to put right, and how it went.
        case confirming
        /// Rated "Didn't finish" with the amount still at the target: how much of it there was.
        case howFar
    }

    /// The set it's the entry for.
    public let setID: UUID
    /// What the piece asks for: a baseline for a plan from before there were targets, nil when it's only for a time.
    public let target: CardioTarget?
    public private(set) var started: Date?
    public private(set) var finished: Date?
    /// How the piece being corrected was rated; nil while one is entered for the first time.
    public private(set) var rated: SetRating?

    private let spec: CardioSpec?
    private let distance: DistanceUnit
    /// The minutes it takes when no clock says: the plan's, or a logged piece's own.
    private var plannedMinutes: Int
    /// The time the clock measured, in seconds.
    private var clock: Int?
    /// The minutes the person gave in place of the clock's.
    private var corrected: Int?
    /// The intensity, the amount and the setting, in stored units; a blank one has none.
    private var values: [Field: Double] = [:]
    /// The amount as it was when "Didn't finish" was tapped, while it asks how far.
    private var beforeHowFar: Double?
    private var correcting = false

    /// A plan with no target (a session from before this version, or an older iPhone's) is asked as a baseline.
    public init(setID: UUID, plan: ConditioningPlan, exercise: Exercise, distance: DistanceUnit) {
        self.setID = setID
        self.distance = distance
        plannedMinutes = max(1, plan.minutes)
        spec = plan.spec(for: exercise)
        target =
            plan.target
            ?? spec.map { spec in
                CardioTarget(
                    kind: .baseline, spec: spec, distance: distance, amount: plan.rounds, slice: plan.minutes, window: plan.minutes...plan.minutes)
            }
        values[.intensity] = target?.intensity
        values[.amount] = target?.amount
        if spec?.setting != nil { values[.setting] = target?.setting }
    }

    public var stage: Stage {
        if beforeHowFar != nil { return .howFar }
        if finished != nil { return .confirming }
        return started == nil ? .ready : .running
    }

    /// What there is to enter, in order: only the time for a piece with nothing to measure.
    public var fields: [Field] { Field.allCases.filter { scale($0) != nil } }

    /// The intensity or the amount is still blank. The piece can be logged without, and then teaches nothing about the next.
    public var needsNumbers: Bool { spec != nil && numbers == nil }

    private var numbers: CardioNumbers? {
        guard let intensity = values[.intensity], let amount = values[.amount] else { return nil }
        return CardioNumbers(intensity: intensity, amount: amount)
    }

    // MARK: The clock

    /// Starts the clock, once.
    public mutating func start(now: Date) {
        guard started == nil, finished == nil else { return }
        started = now
    }

    /// Done. Without Start the plan's minutes stand in for the clock's.
    public mutating func finish(now: Date) {
        guard finished == nil else { return }
        finished = now
        // Start and Done together, or the phone's own time set back, is no measure of the piece.
        if let started, now.timeIntervalSince(started) >= 60 { clock = Int(now.timeIntervalSince(started)) }
    }

    private var minutes: Int { corrected ?? clock.map { $0 / 60 } ?? plannedMinutes }

    /// The time it took, when something or someone says: nil when only the plan does, so its numbers aren't held to a time
    /// nobody measured.
    private var seconds: Int? { corrected.map { $0 * 60 } ?? clock }

    // MARK: The numbers

    /// In stored units; nil when it's blank.
    public func value(_ field: Field) -> Double? { field == .minutes ? Double(minutes) : values[field] }

    /// "Level", "Floors", "Incline", "Easy pace", "Time"; empty for a field the piece doesn't have.
    public func label(_ field: Field) -> String {
        guard let scale = scale(field) else { return "" }
        return field == .setting && spec?.setting == .easyInterval ? "Easy \(scale.measure.label.lowercased())" : scale.measure.label
    }

    /// As it's shown, "–" when it's blank.
    public func number(_ field: Field) -> String {
        guard let scale = scale(field), let value = value(field) else { return "–" }
        return isIncline(field) ? value.formatted(.number.precision(.fractionLength(0...1))) : scale.number(value)
    }

    /// "floors", "/500 m", "%", "min"; nil for a level, whose label says it.
    public func symbol(_ field: Field) -> String? {
        if field == .minutes { return "min" }
        return isIncline(field) ? "%" : scale(field)?.symbol
    }

    /// How the number is typed, for the keypad and a word on it.
    public func typing(_ field: Field) -> CardioTyping { isIncline(field) ? .decimal : scale(field)?.typing ?? .whole }

    /// What typing a new number starts from; empty when it's blank.
    public func typedText(_ field: Field) -> String {
        guard let value = value(field) else { return "" }
        return isIncline(field) ? number(field) : scale(field)?.number(value, grouping: .never) ?? ""
    }

    /// The number shown goes up or down. A blank one begins where its measure does, whichever way it's stepped. The minutes
    /// stay as they are until the piece is done: they'd stand in for the clock's.
    public mutating func step(_ field: Field, by steps: Int) {
        guard let scale = scale(field), takes(field) else { return }
        // In miles the measure's start is the nearest round number to it.
        set(field, to: value(field).map { scale.stepped($0, by: steps) } ?? scale.rounded(scale.measure.start))
    }

    /// Takes what was typed. One that isn't a number, or that the piece can't be done at, is refused and changes nothing, and
    /// so are minutes before the piece is done.
    public mutating func type(_ text: String, _ field: Field) -> Bool {
        guard takes(field), let value = scale(field)?.typed(text, decimals: isIncline(field)) else { return false }
        set(field, to: value)
        return true
    }

    private func takes(_ field: Field) -> Bool { field != .minutes || finished != nil }

    private mutating func set(_ field: Field, to value: Double) {
        guard field == .minutes else {
            values[field] = value
            return
        }
        // Back at the minutes the clock measured, its time is the better one: it has the seconds.
        let whole = Int(value.rounded())
        corrected = whole == clock.map { $0 / 60 } ? nil : whole
    }

    private static let incline = CardioMeasure(unit: .level, step: 1, range: 0...30, start: 5, label: "Incline")
    /// No day is longer.
    private static let time = CardioMeasure(unit: .level, step: 1, range: 1...(24 * 60), start: 15, label: "Time")

    private func isIncline(_ field: Field) -> Bool { field == .setting && spec?.setting == .incline }

    /// Nil for a field the piece doesn't have.
    private func scale(_ field: Field) -> CardioScale? {
        let measure: CardioMeasure? =
            switch field {
            case .intensity: spec?.intensity
            case .amount: spec?.amount
            case .setting: spec?.setting.flatMap { $0 == .incline ? Self.incline : spec?.intensity }
            case .minutes: Self.time
            }
        return measure.map { CardioScale($0, distance: distance) }
    }

    // MARK: How it went

    /// What's logged: `LiveSession.logConditioning`'s minutes and result, and the times its heart rate is read between.
    public struct Logged: Hashable, Sendable {
        public var minutes: Int
        public var result: CardioResult
        /// The clock's Start and Done, whatever the minutes were corrected to and however long the numbers took to confirm.
        public var from: Date
        public var to: Date
    }

    /// What a rating does: logs the piece, or, for "Didn't finish" with the amount still at the target or over it, asks how
    /// far (`howFar`) and returns nil, so a miss never reads as the target done. With the intensity blank there's nowhere to
    /// keep the answer, so it logs like any other rating with a blank. Nothing before `confirming`.
    public mutating func rate(_ rating: SetRating) -> Logged? {
        guard stage == .confirming else { return nil }
        if rating == .red, !correcting, let amount = scale(.amount), let asked = target?.amount, let done = numbers?.amount,
            !amount.isHarder(asked, than: done)
        {
            // The clock's share of it, short of the whole and more than nothing.
            let share = Double(seconds ?? plannedMinutes * 60) / Double(plannedMinutes * 60)
            values[.amount] = min(amount.stepped(asked, by: -1), amount.rounded(asked * share))
            beforeHowFar = done
            return nil
        }
        return logged(rating)
    }

    /// Leaves `howFar` for `confirming`, with the amount as it was before the tap. Nothing at any other stage.
    public mutating func back() {
        guard let before = beforeHowFar else { return }
        values[.amount] = before
        beforeHowFar = nil
    }

    /// After `howFar`: logs as "Didn't finish" with the amount as it stands. Nil at any other stage.
    public func logHowFar() -> Logged? { stage == .howFar ? logged(.red) : nil }

    private func logged(_ rating: SetRating) -> Logged {
        // Only a finished piece is ever logged; the stages see to it.
        let to = finished ?? .distantPast
        let from = to.addingTimeInterval(-Double(clock ?? plannedMinutes * 60))
        return Logged(
            minutes: minutes, result: CardioResult(numbers: numbers, setting: values[.setting], rating: rating, seconds: seconds),
            from: clock == nil ? from : started ?? from, to: to)
    }

    // MARK: Putting one right

    /// The same entry over a piece already logged: its numbers, setting and minutes filled in, its rating kept in `rated`,
    /// at the confirming stage. Rating it again never asks how far, as the numbers are on the screen to correct. Nil when
    /// there's nothing to correct (`LiveSession.canCorrectConditioning`).
    public static func correcting(_ item: LiveItem, exercise: Exercise, distance: DistanceUnit) -> CardioDraft? {
        guard !item.skipped, exercise.conditioning?.progression != nil, let plan = item.plan.conditioning, let log = item.conditioning,
            let set = item.sets.last(where: { $0.logged != nil }), let done = set.logged
        else { return nil }
        var draft = CardioDraft(setID: set.id, plan: plan, exercise: exercise, distance: distance)
        draft.correcting = true
        draft.rated = log.rating
        draft.finished = done.date
        draft.plannedMinutes = max(1, log.minutes)
        draft.clock = log.seconds.flatMap { $0 / 60 == log.minutes ? $0 : nil }
        draft.values = [:]
        if draft.spec != nil {
            draft.values[.intensity] = log.numbers?.intensity
            draft.values[.amount] = log.numbers?.amount
            draft.values[.setting] = log.setting
        }
        return draft
    }
}

extension ConditioningPlan {
    /// What the piece's numbers are in; nil when it has none to give. A plan done another way than its exercise (an easy
    /// week's intervals at an even pace) gives none: they'd be read as the exercise's own, and an easy week would move it.
    func spec(for exercise: Exercise) -> CardioSpec? {
        if let target { return target.spec }
        guard let own = exercise.conditioning, own.style == style else { return nil }
        return own.progression
    }

    /// The whole rounds its minutes hold, at least one; nil for a steady piece.
    fileprivate var rounds: Double? {
        guard style == .intervals, let workSeconds, let restSeconds, workSeconds + restSeconds > 0 else { return nil }
        return Double(max(1, minutes * 60 / (workSeconds + restSeconds)))
    }
}
