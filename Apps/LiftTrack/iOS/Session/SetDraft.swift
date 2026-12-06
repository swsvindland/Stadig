import ExerciseLibrary
import Foundation
import LiftEngine
import Observation
import SwiftUI
import SystemCore

/// The set in front of you as the dock and Floor mode both have it: the load and reps (changed in
/// the dock before the phone is set down, they're what the floor logs), a rest-pause or drop set's
/// parts, and a timed set's clock. The session screen owns one; a new set starts again from its
/// prescription.
@MainActor @Observable
final class SetDraft {
    /// The set the numbers are for.
    private(set) var setID: UUID?
    /// The weight, the first set's for a rest-pause or drop set. Changed, it works the parts out again,
    /// so a lighter weight never leaves a drop as heavy as it.
    var load: Double {
        get { loadKg }
        set {
            guard newValue != loadKg else { return }
            loadKg = newValue
            followLoad()
        }
    }
    var reps = 0
    var timerStart: Date?
    /// A rest-pause or drop set's bursts or drops, as they'll be logged with it; nil for a straight set.
    var styledParts: PartsDraft?
    private var loadKg: Double = 0
    /// The styled set as prescribed and the gym's steps for its exercise: what a new weight works its parts out from.
    @ObservationIgnored private var styled: (prescription: SetPrescription, increments: GymIncrements)?

    /// The parts as they stand; none for a straight set.
    var parts: [SetPart] { styledParts?.parts ?? [] }
    /// Whether a part has been changed by hand, or a burst added or taken off.
    var partsEdited: Bool { styledParts?.edited ?? false }

    /// Fills the load, reps and parts for a set from its prescription, or a sensible starting guess
    /// when the person is picking a weight. The same set again keeps what's been changed.
    func prepare(item index: Int, set setIndex: Int, model: AppModel) {
        guard let live = model.live, live.items.indices.contains(index), live.items[index].sets.indices.contains(setIndex) else { return }
        let item = live.items[index]
        let set = item.sets[setIndex]
        guard setID != set.id else { return }
        setID = set.id
        reps = set.prescription.targetReps
        let exercise = model.catalog.resolve(item.exerciseID)
        loadKg = model.startingLoad(for: set, at: setIndex, of: item, exercise: exercise)
        adopt(set.prescription, exercise: exercise, model: model)
        styledParts = set.prescription.style.map { PartsDraft(style: $0, parts: set.prescription.parts ?? []) }
        timerStart = nil
    }

    /// Logs the set with these numbers and a rating (none for a warm-up or a rep-out): the dock's
    /// rating buttons, Done and "Log 9 reps", and the floor's tap and swipes, so a gesture is a button.
    /// A rest-pause or drop set's rating is its first set's, and logs the parts with it.
    func log(item index: Int, set setIndex: Int, rating: SetRating?, model: AppModel) {
        guard let live = model.live, live.items.indices.contains(index), live.items[index].sets.indices.contains(setIndex) else { return }
        let exercise = model.catalog.resolve(live.items[index].exerciseID)
        let environment = model.sessionEnvironment
        let (reps, load) = (reps, load)
        // The parts filled in here belong to the set they were filled in for; another set logs as planned.
        let set = live.items[index].sets[setIndex]
        let parts = set.prescription.style == nil ? nil : (set.id == setID ? styledParts?.done : set.prescription.parts)
        model.update { live in
            live.log(
                item: index, set: setIndex, reps: reps, loadKg: exercise.loadBasis == .none ? 0 : load, rating: rating, parts: parts,
                environment: environment, now: Date())
        }
        AccessibilityNotification.Announcement(model.live?.message ?? "Logged").post()
    }

    /// Keeps what a new weight works a styled set's parts out from.
    private func adopt(_ prescription: SetPrescription, exercise: Exercise, model: AppModel) {
        styled = prescription.style == nil ? nil : (prescription, model.gymForToday.increments(for: exercise))
    }

    /// A new weight for the first set: the parts are worked out again from it, keeping what the
    /// person changed by hand that still makes sense under it (`PartsDraft.follow`), as the Watch does.
    private func followLoad() {
        guard var current = styledParts, let styled else { return }
        current.follow(
            loadKg,
            worked: PartsDraft.worked(
                style: current.style, loadKg: loadKg, targetReps: styled.prescription.targetReps, increments: styled.increments))
        styledParts = current
    }

    /// Logs a timed set or a drill's reps: the time since its clock started, or what was prescribed.
    func logTimed(item index: Int, set setIndex: Int, model: AppModel) {
        guard let live = model.live, live.items.indices.contains(index), live.items[index].sets.indices.contains(setIndex) else { return }
        let prescription = live.items[index].sets[setIndex].prescription
        let elapsed = timerStart.map { Int(Date().timeIntervalSince($0)) }
        let environment = model.sessionEnvironment
        model.update { live in
            live.log(
                item: index, set: setIndex, reps: prescription.targetReps, loadKg: nil, rating: nil,
                seconds: elapsed ?? prescription.seconds, environment: environment, now: Date())
        }
        timerStart = nil
    }

    /// Takes back the set just logged (Undo in the rest, on the floor and on the scoreboard): the
    /// session puts it back as it was (`LiveSession.undoLastSet`), and the numbers here are the ones
    /// it was logged with, so logging it again is one tap even after the next set's were filled in.
    func undo(model: AppModel) {
        guard let live = model.live, let (item, set, logged) = live.undoableSet else { return }
        let name = model.justLogged(item: item, set: set)?.name ?? "Set"
        model.update { $0.undoLastSet() }
        setID = live.items[item].sets[set].id
        loadKg = logged.loadKg
        reps = logged.reps
        // The parts as logged, and the reps and weights that differ from the plan as changed by hand,
        // so a new weight keeps them as it would have before.
        let prescription = model.live?.items[item].sets[set].prescription ?? live.items[item].sets[set].prescription
        adopt(prescription, exercise: model.catalog.resolve(live.items[item].exerciseID), model: model)
        styledParts = prescription.style.map { PartsDraft(style: $0, logged: logged.parts ?? [], planned: prescription.parts ?? []) }
        timerStart = nil
        AccessibilityNotification.Announcement("\(name) undone").post()
    }
}

/// A rest-pause or drop set's bursts or drops while they're filled in: the dock's (`SetDraft`) and a
/// correction's (`EditSetSheet`). Each starts as planned. Which reps and which drop weights have been
/// changed by hand is kept, apart: a drop's reps are only a guess until then ("about 8"), and a new
/// weight for the first set keeps what the person said where it still holds under it.
struct PartsDraft: Equatable {
    let style: SetStyle
    private(set) var parts: [SetPart]
    /// The parts whose reps were changed by hand, by index.
    private(set) var touchedReps: Set<Int> = []
    /// The drops whose weight was changed by hand, by index.
    private(set) var touchedLoads: Set<Int> = []
    /// A burst added or taken off.
    private(set) var resized = false

    init(style: SetStyle, parts: [SetPart]) {
        self.style = style
        self.parts = parts
    }

    /// The parts a set was logged with, set against its plan: reps or a weight that differ from it count as changed.
    init(style: SetStyle, logged: [SetPart], planned: [SetPart]) {
        self.init(style: style, parts: logged)
        touchedReps = Set(logged.indices.filter { !planned.indices.contains($0) || planned[$0].reps != logged[$0].reps })
        touchedLoads = Set(logged.indices.filter { !planned.indices.contains($0) || planned[$0].loadKg != logged[$0].loadKg })
        resized = logged.count != planned.count
    }

    /// A set's parts as logged, for a correction: what was done, so none of them is a guess.
    static func asLogged(_ parts: [SetPart], style: SetStyle) -> PartsDraft {
        var draft = PartsDraft(style: style, parts: parts)
        draft.touchedReps = Set(parts.indices)
        draft.touchedLoads = Set(parts.indices)
        return draft
    }

    /// A logged set's parts for a correction (`EditSetSheet`), nil for a straight set: what was done,
    /// none a guess. A drop set logged with no drops (from a Watch a version behind, or with every
    /// drop left at nothing) gets the drops its weight makes, as guesses to fill in, and none only
    /// where nothing lighter is made; a rest-pause set with none has Add a burst.
    static func correcting(_ logged: LoggedSet, increments: any LoadIncrements) -> PartsDraft? {
        guard let style = logged.style else { return nil }
        if let parts = logged.parts, !parts.isEmpty { return asLogged(parts, style: style) }
        guard style == .dropSet else { return PartsDraft(style: style, parts: []) }
        // The reps done, not the plan's: the guess is about what this set left.
        return PartsDraft(style: style, parts: worked(style: style, loadKg: logged.loadKg, targetReps: logged.reps, increments: increments))
    }

    /// The parts the rule works out for a styled set at a weight (`SetStyles.withParts`). A drop set
    /// with nothing lighter for the gym to make has none: the rule would make it rest-pause, but the set
    /// is still logged as the drop set it was planned as, with no drops rather than drops as heavy as it.
    static func worked(style: SetStyle, loadKg: Double, targetReps: Int, increments: any LoadIncrements) -> [SetPart] {
        let set = SetStyles.withParts(
            SetPrescription(kind: .working, loadKg: loadKg, targetReps: targetReps, targetRIR: 0, style: style), increments: increments)
        return set.style == style ? set.parts ?? [] : []
    }

    var edited: Bool { resized || !touchedReps.isEmpty || !touchedLoads.isEmpty }

    /// A drop's reps are the logger's guess until they're changed; a burst's are a target, not a guess.
    func isGuess(_ index: Int) -> Bool { style == .dropSet && !touchedReps.contains(index) }

    /// The drops still guessed, for `Format.parts`.
    var guesses: Set<Int> { Set(parts.indices.filter(isGuess)) }

    var canAddBurst: Bool { style == .restPause && parts.count < SetStyles.maxBursts }

    /// What's logged with the set: the parts done, so a part left at no reps wasn't.
    var done: [SetPart] { parts.filter { $0.reps > 0 } }

    mutating func set(reps: Int, of index: Int) {
        guard parts.indices.contains(index) else { return }
        parts[index].reps = min(100, max(0, reps))
        touchedReps.insert(index)
    }

    mutating func set(loadKg: Double, of index: Int) {
        guard parts.indices.contains(index) else { return }
        parts[index].loadKg = max(0, loadKg)
        touchedLoads.insert(index)
    }

    /// One more burst, as many reps as the last (or a third of the first set's), at its weight.
    mutating func addBurst(loadKg: Double, firstSetReps: Int) {
        guard canAddBurst else { return }
        parts.append(SetPart(loadKg: loadKg, reps: parts.last?.reps ?? SetStyles.burstReps(firstSetReps: firstSetReps)))
        resized = true
    }

    /// The last burst wasn't done (or the first set was all there was).
    mutating func removeLastBurst() {
        guard style == .restPause, !parts.isEmpty else { return }
        parts.removeLast()
        touchedReps.remove(parts.count)
        touchedLoads.remove(parts.count)
        resized = true
    }

    /// A burst is at the first set's weight, whatever it's changed to.
    mutating func burstsAt(_ loadKg: Double) {
        guard style == .restPause else { return }
        for index in parts.indices { parts[index].loadKg = loadKg }
    }

    /// A new weight for the first set, with the parts the rule works out for it (`worked`). Bursts
    /// keep their count and reps, at the new weight. Drops take the rule's weights and guesses, keeping
    /// the reps changed by hand, and a weight changed by hand while it's still under the weight before
    /// it; one that isn't is worked out again, so a drop is never as heavy as the set before it.
    mutating func follow(_ loadKg: Double, worked: [SetPart]) {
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

    /// For VoiceOver, after the first set: "then bursts of 4, 4 and 3 reps", "then drops to 35 kg for
    /// about 8 reps and 25 kg for about 6 reps". Nil with none.
    func spoken(unit: WeightUnit, basis: LoadBasis) -> String? {
        guard !parts.isEmpty else { return nil }
        switch style {
        case .restPause:
            return "then bursts of \(parts.map { "\($0.reps)" }.formatted(.list(type: .and))) reps"
        case .dropSet:
            let drops = parts.indices.map { index in
                "\(Format.load(parts[index].loadKg, unit: unit, basis: basis)) for \(isGuess(index) ? "about " : "")\(parts[index].reps) reps"
            }
            return "then drops to \(drops.formatted(.list(type: .and)))"
        }
    }
}

extension LiveItem {
    /// The style of a rest-pause or drop set still to do: the pill or eyebrow that names the exercise's set says it.
    var openStyle: SetStyle? { sets.first { $0.isOpen && $0.prescription.style != nil }?.prescription.style }
}

/// The set a rest follows, as the rest names it ("Set 2 logged · Just right"), and whether Undo
/// takes it back.
struct JustLogged: Equatable {
    /// "Set 2", "Warm-up".
    var name: String
    var rating: SetRating?
    /// The rating, or a rep-out's reps.
    var detail: String?
    var undoable: Bool

    /// "Set 2 logged · Just right".
    var text: String { "\(name) logged" + (detail.map { " · \($0)" } ?? "") }
}

extension AppModel {
    /// The set last logged in an exercise (the one a rest follows), or nil when none is.
    func justLogged(after rest: RestState) -> JustLogged? {
        guard let live, let index = live.item(rest.itemID) else { return nil }
        let sets = live.items[index].sets
        let logged = sets.indices.filter { sets[$0].logged != nil }
        guard let set = logged.max(by: { (sets[$0].logged?.date ?? .distantPast) < (sets[$1].logged?.date ?? .distantPast) }) else { return nil }
        return justLogged(item: index, set: set)
    }

    /// The set Undo would take back, when there's one: what the dock shows once every set is done.
    var undoable: JustLogged? {
        guard let live, let (item, set, _) = live.undoableSet else { return nil }
        return justLogged(item: item, set: set)
    }

    func justLogged(item index: Int, set: Int) -> JustLogged? {
        guard let live, live.items.indices.contains(index), live.items[index].sets.indices.contains(set),
            let logged = live.items[index].sets[set].logged
        else { return nil }
        let sets = live.items[index].sets
        let undoable = live.undoableSet.map { $0.item == index && $0.set == set } ?? false
        if logged.kind == .warmup { return JustLogged(name: "Warm-up", undoable: undoable) }
        let number = sets[...set].filter { $0.prescription.kind != .warmup }.count
        let detail = logged.rating?.label ?? (logged.kind == .repOut ? "\(logged.reps) reps" : nil)
        return JustLogged(name: "Set \(number)", rating: logged.rating, detail: detail, undoable: undoable)
    }
}

extension AppModel {
    /// What a set is logged against: the analysis's, or a neutral one before there is any.
    var sessionEnvironment: SessionEnvironment {
        environment
            ?? SessionEnvironment(
                catalog: catalog, gym: gym, trust: TrustState(prior: 0.5), phase: NutritionPhase.assumedMaintenance.effects,
                bodyweightKg: nil, history: [:], enduranceScore: nil, heartRateGuidedRest: false)
    }
}
