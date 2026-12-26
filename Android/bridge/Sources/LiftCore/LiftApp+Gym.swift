import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// The gym's page, which is saved on the way out like the profile's, and the step of one exercise's machine, which a session's menu asks
// for. Both change the person's own gym, whatever a life mode has them train with today.

extension LiftApp {
    private enum StepAction: String { case show, save, reset }

    /// The gym's page after a `GymEditRequest`, as `BridgeJSON` of a `GymEditScreen`. It follows the gym for as long as that has
    /// everything on it, and a save puts only what was changed onto the gym as it is by then (`Gym.applying`), as `profileEditJSON` does.
    public func gymEditJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: GymEditRequest = try Self.decode(requestJSON)
        try restoreLive(moment)
        let state = try current(moment)
        var edit = EditedCopy(state.gym)
        if let original = request.original, let draft = request.draft {
            edit = EditedCopy(value: try draft.gym(over: state.gym), original: try original.gym(over: state.gym))
        } else if request.original != nil || request.draft != nil {
            throw .invalidRequest("Half a page's copy says nothing of what was changed")
        }
        // A save that came again finds the gym as asked, and `keep` may still have the settings to see to.
        let asked = edit.isPending
        // Before the tap, which would otherwise be on a gym that's gone and undo what changed since; and after it, when it's the one that
        // takes the page's last change back.
        edit.catchUp(to: state.gym, applying: state.gym.applying(_:from:))
        if let tap = request.tap { edit.value = try edit.value.tapped(tap) }
        edit.catchUp(to: state.gym, applying: state.gym.applying(_:from:))
        if request.save, asked || edit.isPending {
            let gym = state.gym.applying(edit.value, from: edit.original)
            try keep(gym, state, moment)
            edit.saved(gym)
        }
        return BridgeJSON.string(GymEditScreen(edit, catalog: catalog, done: request.save ? status(moment) : nil))
    }

    /// Saves the gym when that changes it, and when the settings don't point at it: a first gym's save can have stopped short of them, and
    /// the same save tried again finds the gym as asked.
    private func keep(_ gym: Gym, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        guard gym != state.gym || (state.gymIsSaved && state.settings.gymID != gym.id) else { return }
        try save(gym: gym, state, moment)
    }

    /// The step one exercise goes up by at the person's gym (a `WeightStepRequest`), as `BridgeJSON` of a `WeightStepScreen`. One that can't
    /// be is refused, with nothing saved. The one the gym has for such equipment is no step of its own, so it follows the gym's again.
    public func weightStepJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: WeightStepRequest = try Self.decode(requestJSON)
        let action: StepAction = try Self.named(request.action, "weight step")
        let exercise = catalog.resolve(request.exerciseID)
        guard GymIncrements.takesOwnStep(exercise) else { throw .invalidRequest("'\(request.exerciseID)' takes no step of its own") }
        try restoreLive(moment)
        let state = try current(moment)
        var gym = state.gym
        var refused = false
        switch action {
        case .show: break
        case .reset: gym = gym.setting(step: nil, for: exercise)
        case .save:
            let text = (request.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let step = TypedNumber.decimal(text).flatMap(GymIncrements.plausibleStep) {
                gym = gym.setting(step: step, for: exercise)
            } else {
                refused = true
            }
        }
        if action != .show, !refused { try keep(gym, state, moment) }
        return BridgeJSON.string(
            WeightStepScreen(
                name: exercise.name, gym: gym.name, unit: gym.unit.rawValue, own: gym.step(for: exercise),
                usual: gym.increments(for: exercise.equipment).usualStep, refused: refused, done: action == .show || refused ? nil : status(moment)))
    }
}
