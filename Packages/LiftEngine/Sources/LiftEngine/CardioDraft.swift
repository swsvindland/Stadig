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
    /// When a tap brought up the buttons there are now; nil in a correction, which is opened to be rated.
    private var askedAt: Date?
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
        fillIn()
    }

    /// The numbers it begins with: the target's, or blank.
    private mutating func fillIn() {
        values[.intensity] = target?.intensity
        values[.amount] = target?.amount
        values[.setting] = spec?.setting == nil ? nil : target?.setting
    }

    /// The entry for a session's cardio piece, as far as its clock has got (`LiveItem.cardioStarted` and `cardioEnded`): one
    /// the app was closed on goes on from there, with only what had been typed gone. Nil when there's none to do.
    public init?(resuming item: LiveItem, exercise: Exercise, distance: DistanceUnit) {
        guard let plan = item.plan.conditioning, let next = item.nextSet else { return nil }
        self.init(setID: item.sets[next].id, plan: plan, exercise: exercise, distance: distance)
        setClock(from: item.cardioStarted, to: item.cardioEnded)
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

    // MARK: What it says

    /// Before and during a first time on a machine, what to read off it before getting off: "Note your level and floors at
    /// the end: next time builds on them." Only the numbers it'll ask for; an interval's rounds are the plan's. Nil with a
    /// target, whose numbers are there to begin with.
    public var noteForTheEnd: String? {
        guard target?.kind == .baseline, let blank = blanks else { return nil }
        return "Note your \(blank.names.joined(separator: " and ")) at the end: next time builds on \(blank.them)."
    }

    /// After it, what's still blank: "Fill in the floors: next time builds on them." A held or easy piece moves nothing, so
    /// there it doesn't say it will. Nil with nothing missing.
    public var missingNumbers: String? {
        guard let blank = blanks else { return nil }
        let line = "Fill in \(blank.names.map { "the \($0)" }.joined(separator: " and "))"
        return target?.counts == true ? "\(line): next time builds on \(blank.them)." : "\(line)."
    }

    /// "level" and "floors", as many as are blank, and the word that stands for them after.
    private var blanks: (names: [String], them: String)? {
        let blank = [Field.intensity, .amount].filter { scale($0) != nil && values[$0] == nil }
        guard let first = blank.first.flatMap(scale) else { return nil }
        return (blank.map { label($0).lowercased() }, blank.count > 1 || first.isPlural ? "them" : "it")
    }

    private var numbers: CardioNumbers? {
        guard let intensity = values[.intensity], let amount = values[.amount] else { return nil }
        return CardioNumbers(intensity: intensity, amount: amount)
    }

    // MARK: The clock

    /// Starts the clock, once.
    public mutating func start(now: Date) {
        guard started == nil, finished == nil else { return }
        setClock(from: now, to: nil)
    }

    /// Done. Without Start the plan's minutes stand in for the clock's. In the first half second it's Start tapped twice, as
    /// Done comes up in its place; `LiveSession.endConditioning` goes by the same.
    public mutating func finish(now: Date) {
        guard finished == nil, started.map({ Self.isMeant(now, since: $0) }) ?? true else { return }
        setClock(from: started, to: now)
    }

    /// Whether Done can be taken back: there was a clock to go back to, and all of it is still to confirm.
    public var canKeepGoing: Bool { stage == .confirming && started != nil }

    /// A Done pressed by mistake taken back: the clock hadn't stopped, so the time since counts with the rest. The numbers stay
    /// as they were put right, but for the time, which is the clock's again. False, changing nothing, when it can't be, or in the
    /// stage's first half second.
    public mutating func keepGoing(now: Date) -> Bool {
        guard canKeepGoing, isMeant(now) else { return false }
        setClock(from: started, to: nil)
        return true
    }

    /// Goes by the session's clock, which can be stopped or put away from elsewhere: a set of another exercise logged, or the
    /// other device. What was put right stays while it's the same start; with another, or none, it begins again.
    public mutating func follow(_ item: LiveItem) {
        guard item.sets.contains(where: { $0.id == setID }), started != item.cardioStarted || finished != item.cardioEnded else { return }
        let goesOn = started != nil && started == item.cardioStarted
        setClock(from: item.cardioStarted, to: item.cardioEnded)
        if !goesOn { fillIn() }
    }

    /// The clock as it is now. It doesn't judge the tap: one the session has kept was judged when it was made, and the file's
    /// milliseconds can bring half a second back a hair short.
    mutating func setClock(from start: Date?, to end: Date?) {
        if let beforeHowFar { values[.amount] = beforeHowFar }
        beforeHowFar = nil
        (started, finished, askedAt) = (start, end, end)
        (corrected, clock) = (nil, nil)
        // Start and Done together, or the phone's own time set back, is no measure of the piece.
        if let start, let end, end.timeIntervalSince(start) >= 60 { clock = LiveSession.seconds(from: start, to: end) }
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
        guard let value = typed(text, field) else { return false }
        set(field, to: value)
        return true
    }

    /// Whether `type` would take it: what it refuses is answered with `accepts`.
    public func takes(_ text: String, _ field: Field) -> Bool { typed(text, field) != nil }

    /// What can be typed, in the person's units: "Between 2 and 9 km/h.", and how a pace is typed, as the keypad has no
    /// colon. The numbers are as they'd be typed too, without a comma in the thousands.
    public func accepts(_ field: Field) -> String {
        guard let scale = scale(field) else { return "" }
        let (low, high) = scale.ends
        let range = "Between \(low) and \(high)"
        if isIncline(field) { return "\(range)%." }
        if typing(field) == .minutesAndSeconds {
            let example = scale.number(scale.rounded(scale.measure.start))
            let per = symbol(field).map { " per \($0.drop { $0 == "/" })" } ?? ""
            return "Minutes and seconds, like \(example.filter { $0 != ":" }) for \(example). \(range)\(per)."
        }
        return "\(range)\(symbol(field).map { " \($0)" } ?? "")."
    }

    private func typed(_ text: String, _ field: Field) -> Double? {
        takes(field) ? scale(field)?.typed(text, decimals: isIncline(field)) : nil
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

    /// Half a second: longer than between a double tap's two, shorter than anyone reads the question in.
    private static let pause: TimeInterval = 0.5

    /// Whether a button has been there since long enough for a tap to be meant for it: each stage's come up under the finger
    /// that brought it, and there's no Undo for a rating. The phone's, the session's and the Watch's all go by this. With the
    /// clock set back since, it doesn't wait for it to come round.
    static func isMeant(_ now: Date, since: Date) -> Bool {
        let seconds = now.timeIntervalSince(since)
        return seconds < 0 || seconds >= pause
    }

    private func isMeant(_ now: Date) -> Bool { askedAt.map { Self.isMeant(now, since: $0) } ?? true }

    /// The keys that do something at this stage, as the Mac lists them under the logger: "1 Easy · 2 Just right · 3 Didn't
    /// finish". Nil where none do: with a number still blank, a 2 is meant for its box.
    public var keys: String? {
        switch stage {
        case .ready: nil
        case .running: "Return Done"
        case .confirming:
            needsNumbers
                ? nil
                : [SetRating.green, .orange, .red].enumerated().map { "\($0.offset + 1) \(CardioText.rating($0.element))" }.joined(separator: " · ")
        case .howFar: "Return Log"
        }
    }

    /// What a rating does: logs the piece, or, for "Didn't finish" with the amount still at the target or over it, asks how
    /// far (`howFar`) and returns nil, so a miss never reads as the target done. With the intensity blank there's nowhere to
    /// keep the answer, so it logs like any other rating with a blank. Nothing before `confirming`, nor in its first half second.
    public mutating func rate(_ rating: SetRating, now: Date) -> Logged? {
        guard stage == .confirming, isMeant(now) else { return nil }
        if rating == .red, !correcting, let amount = scale(.amount), let asked = target?.amount, let done = numbers?.amount,
            !amount.isHarder(asked, than: done)
        {
            // The clock's share of it, short of the whole and more than nothing.
            let share = Double(seconds ?? plannedMinutes * 60) / Double(plannedMinutes * 60)
            values[.amount] = min(amount.stepped(asked, by: -1), amount.rounded(asked * share))
            beforeHowFar = done
            askedAt = now
            return nil
        }
        return logged(rating)
    }

    /// Leaves `howFar` for `confirming`, with the amount as it was before the tap. Nothing at any other stage.
    public mutating func back(now: Date) {
        guard let before = beforeHowFar else { return }
        values[.amount] = before
        beforeHowFar = nil
        askedAt = now
    }

    /// After `howFar`: logs as "Didn't finish" with the amount as it stands. Nil at any other stage, and in its first half second.
    public func logHowFar(now: Date) -> Logged? { stage == .howFar && isMeant(now) ? logged(.red) : nil }

    private func logged(_ rating: SetRating) -> Logged {
        logged(CardioResult(numbers: numbers, setting: values[.setting], rating: rating, seconds: seconds))
    }

    private func logged(_ result: CardioResult) -> Logged {
        // Only a finished piece is ever logged; the stages see to it.
        let to = finished ?? .distantPast
        let from = to.addingTimeInterval(-Double(clock ?? plannedMinutes * 60))
        return Logged(minutes: minutes, result: result, from: clock == nil ? from : started ?? from, to: to)
    }

    /// What's logged of a piece that's done when the session ends with nobody having said how it went: the time it took. Not the
    /// numbers, which are still the target's, so it leaves the next one alone. `timer` is the Watch's clock, where it has one.
    /// Nil for a piece that's running, skipped or logged.
    static func unrated(_ item: LiveItem, timer: ItemTimer?) -> Logged? {
        guard item.conditioning == nil, let plan = item.cardioPlan, let next = item.nextSet else { return nil }
        let (started, ended) = item.cardioClock(timer)
        guard let ended else { return nil }
        // The exercise only says what its numbers are in.
        var draft = CardioDraft(setID: item.sets[next].id, plan: plan, exercise: .placeholder(id: item.exerciseID), distance: .km)
        draft.setClock(from: started, to: ended)
        return draft.logged(CardioResult(seconds: draft.seconds))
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
