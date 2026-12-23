import ExerciseLibrary
import Foundation
import LiftEngine
import Observation
import SwiftUI
import SystemCore

/// The set in front of you as the dock and Floor mode both have it: the load and reps (changed in
/// the dock before the phone is set down, they're what the floor logs), a rest-pause or drop set's
/// parts, and a timed set's clock. The session screen owns one; a new set starts again from its
/// prescription. The numbers and their rules are LiftEngine's `SessionDraft`; this is it, observable.
@MainActor @Observable
final class SetDraft {
    private var draft = SessionDraft()

    /// The set the numbers are for.
    var setID: UUID? { draft.setID }
    /// The weight, the first set's for a rest-pause or drop set. Changed, it works the parts out again,
    /// so a lighter weight never leaves a drop as heavy as it.
    var load: Double {
        get { draft.loadKg }
        set { draft.setLoad(newValue) }
    }
    var reps: Int {
        get { draft.reps }
        set { draft.reps = newValue }
    }
    /// The reps stepped by `delta`, never below none.
    func stepReps(by delta: Int) { draft.stepReps(by: delta) }
    var timerStart: Date? {
        get { draft.timerStart }
        set { draft.timerStart = newValue }
    }
    /// A rest-pause or drop set's bursts or drops, as they'll be logged with it; nil for a straight set.
    var styledParts: PartsDraft? {
        get { draft.parts }
        set { draft.parts = newValue }
    }

    /// A cardio piece's clock, its numbers and how far through entering them it is; nil for anything else. The clock is the
    /// session's (`startCardio`, `finishCardio`), so this one can be made again from it after the app was closed.
    var cardio: CardioDraft? {
        get { draft.cardio }
        set { draft.cardio = newValue }
    }

    /// The session's mobility test while it's taken: kept here so a hold goes on counting when the board
    /// or the dock takes the other's place, and Undo finds what was saved.
    var testDraft = MobilityTestDraft(.hip9090)

    /// The parts as they stand; none for a straight set.
    var parts: [SetPart] { styledParts?.parts ?? [] }
    /// Whether a part has been changed by hand, or a burst added or taken off.
    var partsEdited: Bool { styledParts?.edited ?? false }

    /// Fills the load, reps and parts for a set from its prescription, or a sensible starting guess
    /// when the person is picking a weight. The same set again keeps what's been changed, and its cardio goes by the
    /// session's clock.
    func prepare(item index: Int, set setIndex: Int, model: AppModel) {
        guard let live = model.live, live.items.indices.contains(index), live.items[index].sets.indices.contains(setIndex) else { return }
        let item = live.items[index]
        let set = item.sets[setIndex]
        guard setID != set.id else { return followCardio(index, model) }
        if let test = item.mobilityTest { testDraft = MobilityTestDraft(test) }
        let exercise = model.catalog.resolve(item.exerciseID)
        draft.prepare(
            set, startingLoad: model.startingLoad(for: set, at: setIndex, of: item, exercise: exercise),
            increments: model.gymForToday.increments(for: exercise),
            cardio: CardioDraft(resuming: item, exercise: exercise, distance: model.units.distance))
    }

    /// Whether Missed asks how many first: only when the reps are still at or over the target.
    func missedOpensSheet(target: Int) -> Bool { draft.missedOpensSheet(target: target) }

    /// Logs the set with these numbers and a rating (none for a warm-up or a rep-out): the dock's
    /// rating buttons, Done and "Log 9 reps", and the floor's tap and swipes, so a gesture is a button.
    /// A rest-pause or drop set's rating is its first set's, and logs the parts with it.
    func log(item index: Int, set setIndex: Int, rating: SetRating?, model: AppModel) {
        guard let live = model.live, live.items.indices.contains(index), live.items[index].sets.indices.contains(setIndex) else { return }
        let exercise = model.catalog.resolve(live.items[index].exerciseID)
        let environment = model.sessionEnvironment
        // The parts filled in here belong to the set they were filled in for; another set logs as planned.
        let set = live.items[index].sets[setIndex]
        let (reps, load, parts) = draft.logArguments(for: set, basis: exercise.loadBasis)
        model.update { live in
            live.log(
                item: index, set: setIndex, reps: reps, loadKg: load, rating: rating, parts: parts,
                environment: environment, now: Date())
        }
        AccessibilityNotification.Announcement(model.live?.message ?? "Logged").post()
    }

    /// Logs a timed set or a drill's reps: the time since its clock started, or what was prescribed.
    func logTimed(item index: Int, set setIndex: Int, model: AppModel) {
        guard let live = model.live, live.items.indices.contains(index), live.items[index].sets.indices.contains(setIndex) else { return }
        let prescription = live.items[index].sets[setIndex].prescription
        let seconds = draft.timedSeconds(prescription, now: Date())
        let environment = model.sessionEnvironment
        model.update { live in
            live.log(
                item: index, set: setIndex, reps: prescription.targetReps, loadKg: nil, rating: nil,
                seconds: seconds, environment: environment, now: Date())
        }
        timerStart = nil
    }

    /// Start on the cardio piece, kept in the session so it goes on with the app closed.
    func startCardio(item index: Int, model: AppModel, now: Date = Date()) {
        guard isOpenCardio(index, model) else { return }
        model.update { $0.startConditioning(item: index, now: now) }
        followCardio(index, model)
    }

    /// Done on it: its time stands, and the numbers are asked for.
    func finishCardio(item index: Int, model: AppModel, now: Date = Date()) {
        guard isOpenCardio(index, model) else { return }
        model.update { $0.endConditioning(item: index, now: now) }
        followCardio(index, model)
    }

    /// A Done pressed by mistake taken back: the clock goes on as if it hadn't been.
    func keepCardioGoing(item index: Int, model: AppModel, now: Date = Date()) {
        guard isOpenCardio(index, model), var kept = cardio, kept.keepGoing(now: now) else { return }
        model.update { $0.keepConditioningGoing(item: index, now: now) }
        followCardio(index, model)
    }

    /// The clock is the session's alone: what's on the screen is started, stopped and put away with it, never by itself.
    private func followCardio(_ index: Int, _ model: AppModel) {
        guard let live = model.live, live.items.indices.contains(index) else { return }
        cardio?.follow(live.items[index])
    }

    /// Rates the cardio piece, which logs it; "Didn't finish" with the amount still at the target asks how far first.
    func rateCardio(_ rating: SetRating, item index: Int, model: AppModel, now: Date = Date()) {
        let logged = cardio?.rate(rating, now: now)
        logCardio(logged, item: index, model: model, now: now)
        if logged == nil, cardio?.stage == .howFar { AccessibilityNotification.Announcement("How far did you get?").post() }
    }

    /// Logs the cardio piece that wasn't finished, with how far it got.
    func logHowFar(item index: Int, model: AppModel, now: Date = Date()) {
        logCardio(cardio?.logHowFar(now: now), item: index, model: model, now: now)
    }

    /// Whether the numbers here are for the session's piece, and it's still to be logged: a second tap, or the Watch's log of
    /// it meanwhile, leaves nothing to write.
    private func isOpenCardio(_ index: Int, _ model: AppModel) -> Bool {
        guard let live = model.live, live.items.indices.contains(index) else { return false }
        // One skipped whole still has its set open.
        return !live.items[index].isDone && live.items[index].sets.contains { $0.id == setID && $0.isOpen }
    }

    /// The heart rate is what was measured while the clock ran, however long the numbers took to put right after it.
    private func logCardio(_ logged: CardioDraft.Logged?, item index: Int, model: AppModel, now: Date) {
        guard let logged, isOpenCardio(index, model), let live = model.live else { return }
        let average = live.averageHeartRate(from: logged.from, to: logged.to)
        let zones = live.zoneMinutes(from: logged.from, to: logged.to, zones: model.heartRateZones)
        model.update {
            $0.logConditioning(
                item: index, minutes: logged.minutes, averageHeartRate: average, zoneMinutes: zones, result: logged.result,
                doneAt: logged.to, now: now)
        }
        AccessibilityNotification.Announcement("Logged").post()
    }

    /// Takes back the set just logged (Undo in the rest, on the floor and on the scoreboard): the
    /// session puts it back as it was (`LiveSession.undoLastSet`), and the numbers here are the ones
    /// it was logged with, so logging it again is one tap even after the next set's were filled in.
    func undo(model: AppModel) {
        guard let live = model.live, let (item, set, logged) = live.undoableSet else { return }
        let name = model.justLogged(item: item, set: set)?.name ?? "Set"
        model.update { $0.undoLastSet() }
        // The parts as logged, and the reps and weights that differ from the plan as changed by hand,
        // so a new weight keeps them as it would have before.
        let prescription = model.live?.items[item].sets[set].prescription ?? live.items[item].sets[set].prescription
        draft.undone(
            set: live.items[item].sets[set], logged: logged, prescription: prescription,
            increments: model.gymForToday.increments(for: model.catalog.resolve(live.items[item].exerciseID)))
        AccessibilityNotification.Announcement("\(name) undone").post()
    }
}

extension PartsDraft {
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

extension SetChip {
    /// The chip's words.
    var text: String {
        switch self {
        case .style(let style): style.label
        case .toFormBreakdown: "To form breakdown"
        case .asManyAsYouCan: "As many as you can"
        case .findWeight: "Find weight"
        case .easy: "Easy"
        case .fast: "Fast"
        }
    }
}

/// The set a rest follows, as the rest names it ("Set 2 logged · Just right"), and whether Undo
/// takes it back.
struct JustLogged: Equatable {
    /// "Set 2", "Warm-up", "Fast 1".
    var name: String
    var rating: SetRating?
    /// The rating, or a rep-out's reps.
    var detail: String?
    var undoable: Bool

    /// "Set 2 logged · Just right".
    var text: String { "\(name) logged" + (detail.map { " · \($0)" } ?? "") }
}

extension JustLogged {
    /// The words for the facts LiftEngine works out. In an extension, so the memberwise initializer stays.
    init(_ facts: JustLoggedFacts) {
        name = facts.warmup ? "Warm-up" : "\(facts.fast ? "Fast" : "Set") \(facts.number)"
        rating = facts.rating
        detail = facts.warmup ? nil : facts.rating?.label ?? facts.repOutReps.map { "\($0) reps" }
        undoable = facts.undoable
    }
}

extension AppModel {
    /// The set last logged in an exercise (the one a rest follows), or nil when none is.
    func justLogged(after rest: RestState) -> JustLogged? {
        live.flatMap { JustLoggedFacts.after(rest, in: $0) }.map(JustLogged.init)
    }

    /// The set Undo would take back, when there's one: what the dock shows once every set is done.
    var undoable: JustLogged? {
        live.flatMap { JustLoggedFacts.undoable(in: $0) }.map(JustLogged.init)
    }

    func justLogged(item index: Int, set: Int) -> JustLogged? {
        live.flatMap { JustLoggedFacts.of(item: index, set: set, in: $0) }.map(JustLogged.init)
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
