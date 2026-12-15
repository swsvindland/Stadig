import ExerciseLibrary
import Foundation
import SystemCore

/// The numbers for the set in front of you: the dock's, and a correction's. A new set starts again
/// from its prescription; the same set again keeps what was changed.
public struct SessionDraft: Sendable {
    /// The set the numbers are for.
    public private(set) var setID: UUID?
    /// The weight, the first set's for a rest-pause or drop set.
    public private(set) var loadKg: Double = 0
    public var reps = 0
    public var timerStart: Date?
    /// A rest-pause or drop set's bursts or drops, as they'll be logged with it; nil for a straight set.
    public var parts: PartsDraft?
    /// A cardio piece's clock, numbers and stage; nil for anything else.
    public var cardio: CardioDraft?
    /// The gym's steps for the set's exercise, and the reps a new weight works a styled set's parts out from.
    private var increments: GymIncrements?
    private var styledReps: Int?

    public init() {}

    /// Fills the load, reps and parts for a set from its prescription and where its load starts, and takes
    /// a cardio piece's entry to begin with. The same set again keeps what's been changed, and the entry
    /// it has, clock and all.
    public mutating func prepare(_ set: LiveSet, startingLoad: Double, increments: GymIncrements, cardio: CardioDraft? = nil) {
        guard setID != set.id else { return }
        setID = set.id
        reps = set.prescription.targetReps
        loadKg = startingLoad
        adopt(set.prescription, increments: increments)
        parts = set.prescription.style.map { PartsDraft(style: $0, parts: set.prescription.parts ?? []) }
        self.cardio = cardio
        timerStart = nil
    }

    /// A new weight for the first set: the parts are worked out again from it, keeping what the
    /// person changed by hand that still makes sense under it (`PartsDraft.follow`), as the Watch does.
    public mutating func setLoad(_ kg: Double) {
        guard kg != loadKg else { return }
        loadKg = kg
        guard var current = parts, let increments, let styledReps else { return }
        current.follow(
            loadKg,
            worked: PartsDraft.worked(style: current.style, loadKg: loadKg, targetReps: styledReps, increments: increments))
        parts = current
    }

    /// What `LiveSession.log` gets: load 0 for an exercise loaded by nothing, and the parts filled in
    /// here only for the set they were filled in for; another set logs as planned.
    public func logArguments(for set: LiveSet, basis: LoadBasis) -> (reps: Int, loadKg: Double, parts: [SetPart]?) {
        let logged = set.prescription.style == nil ? nil : (set.id == setID ? parts?.done : set.prescription.parts)
        return (reps, basis == .none ? 0 : loadKg, logged)
    }

    /// What `LiveSession.edit` gets when a correction is saved: load 0 for an exercise loaded by nothing, and the parts at the
    /// corrected weight (`correctionParts()`).
    public func correctionArguments(basis: LoadBasis) -> (reps: Int, loadKg: Double, parts: [SetPart]?) {
        (reps, basis == .none ? 0 : loadKg, correctionParts())
    }

    /// A timed set's seconds: since its clock started, else as prescribed.
    public func timedSeconds(_ prescription: SetPrescription, now: Date) -> Int? {
        let elapsed = timerStart.map { Int(now.timeIntervalSince($0)) }
        return elapsed ?? prescription.seconds
    }

    /// A conditioning exercise's minutes when Done is tapped: the whole minutes its clock ran (at least one), else the plan's.
    public func conditioningMinutes(_ plan: ConditioningPlan, now: Date) -> Int {
        timerStart.map { max(1, Int(now.timeIntervalSince($0) / 60)) } ?? plan.minutes
    }

    /// After `undoLastSet`: the set's numbers as logged, and the parts as logged, and the reps and weights
    /// that differ from the plan as changed by hand, so a new weight keeps them as it would have before.
    public mutating func undone(set: LiveSet, logged: LoggedSet, prescription: SetPrescription, increments: GymIncrements) {
        setID = set.id
        loadKg = logged.loadKg
        reps = logged.reps
        adopt(prescription, increments: increments)
        parts = prescription.style.map { PartsDraft(style: $0, logged: logged.parts ?? [], planned: prescription.parts ?? []) }
        cardio = nil
        timerStart = nil
    }

    /// A correction's numbers for a logged set: as logged, the parts through `PartsDraft.correcting`.
    public static func correcting(_ set: LiveSet, logged: LoggedSet, increments: GymIncrements) -> SessionDraft {
        var draft = SessionDraft()
        draft.setID = set.id
        draft.loadKg = logged.loadKg
        draft.reps = logged.reps
        draft.increments = increments
        draft.parts = PartsDraft.correcting(logged, increments: increments)
        return draft
    }

    /// The corrected weight. A rest-pause or drop set's parts follow it as they do in the logger, with the
    /// reps as they stand now, so a lighter weight never leaves a drop as heavy as it.
    public mutating func correctedLoad(_ kg: Double) {
        loadKg = kg
        guard var draft = parts, let increments else { return }
        draft.follow(kg, worked: PartsDraft.worked(style: draft.style, loadKg: kg, targetReps: reps, increments: increments))
        parts = draft
    }

    /// What a correction saves for the parts: bursts at the corrected weight, and none done clears them.
    public func correctionParts() -> [SetPart]? {
        parts.map { draft in
            var draft = draft
            draft.burstsAt(loadKg)
            return draft.done
        }
    }

    /// Whether Missed asks how many first: only when the reps are still at or over the target.
    public func missedOpensSheet(target: Int) -> Bool { reps >= target }

    /// What Missed offers for the reps got, highest first: from one under the target down to six under it, and never below none.
    public static func missedChoices(target: Int) -> [Int] {
        guard target > 0 else { return [] }
        return (max(0, target - 6)..<target).reversed()
    }

    /// The reps stepped by `delta` (the logger's - and +), which never go below none.
    public mutating func stepReps(by delta: Int) { reps = max(0, reps + delta) }

    /// Keeps what a new weight works a styled set's parts out from.
    private mutating func adopt(_ prescription: SetPrescription, increments: GymIncrements) {
        self.increments = increments
        styledReps = prescription.style == nil ? nil : prescription.targetReps
    }
}

/// A rest-pause or drop set's bursts or drops while they're filled in: the dock's (`SessionDraft`) and a
/// correction's (`EditSetSheet`). Each starts as planned. Which reps and which drop weights have been
/// changed by hand is kept, apart: a drop's reps are only a guess until then ("about 8"), and a new
/// weight for the first set keeps what the person said where it still holds under it.
public struct PartsDraft: Equatable, Sendable {
    public let style: SetStyle
    public private(set) var parts: [SetPart]
    /// The parts whose reps were changed by hand, by index.
    private(set) var touchedReps: Set<Int> = []
    /// The drops whose weight was changed by hand, by index.
    private(set) var touchedLoads: Set<Int> = []
    /// A burst added or taken off.
    private(set) var resized = false

    public init(style: SetStyle, parts: [SetPart]) {
        self.style = style
        self.parts = parts
    }

    /// The parts a set was logged with, set against its plan: reps or a weight that differ from it count as changed.
    public init(style: SetStyle, logged: [SetPart], planned: [SetPart]) {
        self.init(style: style, parts: logged)
        touchedReps = Set(logged.indices.filter { !planned.indices.contains($0) || planned[$0].reps != logged[$0].reps })
        touchedLoads = Set(logged.indices.filter { !planned.indices.contains($0) || planned[$0].loadKg != logged[$0].loadKg })
        resized = logged.count != planned.count
    }

    /// A set's parts as logged, for a correction: what was done, so none of them is a guess.
    public static func asLogged(_ parts: [SetPart], style: SetStyle) -> PartsDraft {
        var draft = PartsDraft(style: style, parts: parts)
        draft.touchedReps = Set(parts.indices)
        draft.touchedLoads = Set(parts.indices)
        return draft
    }

    /// A logged set's parts for a correction (`EditSetSheet`), nil for a straight set: what was done,
    /// none a guess. A drop set logged with no drops (from a Watch a version behind, or with every
    /// drop left at nothing) gets the drops its weight makes, as guesses to fill in, and none only
    /// where nothing lighter is made; a rest-pause set with none has Add a burst.
    public static func correcting(_ logged: LoggedSet, increments: any LoadIncrements) -> PartsDraft? {
        guard let style = logged.style else { return nil }
        if let parts = logged.parts, !parts.isEmpty { return asLogged(parts, style: style) }
        guard style == .dropSet else { return PartsDraft(style: style, parts: []) }
        // The reps done, not the plan's: the guess is about what this set left.
        return PartsDraft(style: style, parts: worked(style: style, loadKg: logged.loadKg, targetReps: logged.reps, increments: increments))
    }

    /// The parts the rule works out for a styled set at a weight (`SetStyles.withParts`). A drop set
    /// with nothing lighter for the gym to make has none: the rule would make it rest-pause, but the set
    /// is still logged as the drop set it was planned as, with no drops rather than drops as heavy as it.
    public static func worked(style: SetStyle, loadKg: Double, targetReps: Int, increments: any LoadIncrements) -> [SetPart] {
        let set = SetStyles.withParts(
            SetPrescription(kind: .working, loadKg: loadKg, targetReps: targetReps, targetRIR: 0, style: style), increments: increments)
        return set.style == style ? set.parts ?? [] : []
    }

    public var edited: Bool { resized || !touchedReps.isEmpty || !touchedLoads.isEmpty }

    /// A drop's reps are the logger's guess until they're changed; a burst's are a target, not a guess.
    public func isGuess(_ index: Int) -> Bool { style == .dropSet && !touchedReps.contains(index) }

    /// The drops still guessed, for `Format.parts`.
    public var guesses: Set<Int> { Set(parts.indices.filter(isGuess)) }

    public var canAddBurst: Bool { style == .restPause && parts.count < SetStyles.maxBursts }

    /// What's logged with the set: the parts done, so a part left at no reps wasn't.
    public var done: [SetPart] { parts.filter { $0.reps > 0 } }

    public mutating func set(reps: Int, of index: Int) {
        guard parts.indices.contains(index) else { return }
        parts[index].reps = min(100, max(0, reps))
        touchedReps.insert(index)
    }

    public mutating func set(loadKg: Double, of index: Int) {
        guard parts.indices.contains(index) else { return }
        parts[index].loadKg = max(0, loadKg)
        touchedLoads.insert(index)
    }

    /// One more burst, as many reps as the last (or a third of the first set's), at its weight.
    public mutating func addBurst(loadKg: Double, firstSetReps: Int) {
        guard canAddBurst else { return }
        parts.append(SetPart(loadKg: loadKg, reps: parts.last?.reps ?? SetStyles.burstReps(firstSetReps: firstSetReps)))
        resized = true
    }

    /// The last burst wasn't done (or the first set was all there was).
    public mutating func removeLastBurst() {
        guard style == .restPause, !parts.isEmpty else { return }
        parts.removeLast()
        touchedReps.remove(parts.count)
        touchedLoads.remove(parts.count)
        resized = true
    }

    /// A burst is at the first set's weight, whatever it's changed to.
    public mutating func burstsAt(_ loadKg: Double) {
        guard style == .restPause else { return }
        for index in parts.indices { parts[index].loadKg = loadKg }
    }

    /// A new weight for the first set, with the parts the rule works out for it (`worked`). Bursts
    /// keep their count and reps, at the new weight. Drops take the rule's weights and guesses, keeping
    /// the reps changed by hand, and a weight changed by hand while it's still under the weight before
    /// it; one that isn't is worked out again, so a drop is never as heavy as the set before it.
    public mutating func follow(_ loadKg: Double, worked: [SetPart]) {
        guard style == .dropSet else {
            burstsAt(loadKg)
            return
        }
        var next = worked
        for index in next.indices where parts.indices.contains(index) {
            if touchedReps.contains(index) { next[index].reps = parts[index].reps }
            let before = index == 0 ? loadKg : next[index - 1].loadKg
            if touchedLoads.contains(index), parts[index].loadKg < before {
                next[index].loadKg = parts[index].loadKg
            } else {
                touchedLoads.remove(index)
            }
        }
        touchedReps = touchedReps.filter(next.indices.contains)
        touchedLoads = touchedLoads.filter(next.indices.contains)
        parts = next
    }

    /// Whether the minus beside "Then bursts" shows: a rest-pause set with a burst to take off.
    public var canRemoveBurst: Bool { style == .restPause && !parts.isEmpty }

    /// What to say when there are no parts, nil when there are some: none done, or for a drop set
    /// nothing lighter to drop to from `firstLoad`, said only when it's so.
    public func emptyFact(firstLoad: Double, increments: any LoadIncrements) -> Empty? {
        guard parts.isEmpty else { return nil }
        guard style == .dropSet else { return .noBursts }
        return SetStyles.dropLoads(from: firstLoad, increments: increments).isEmpty ? .nothingLighter : .noDrops
    }

    public enum Empty: Equatable, Sendable {
        case noBursts, noDrops, nothingLighter
    }
}
