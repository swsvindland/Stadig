import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// What a tap on Plan, on Program or on an exercise's page saves at once: a lift swapped for the rest of the block, one put back, an
// exercise set aside, an injury's say about one, "Prioritise automatically", and the assessment for someone who has none. What each makes
// is LiftEngine's (`Mesocycle.swapping` and `puttingBack`, `LiftSettings.settingAside`, `LifeModePeriod.togglingOverride`), as iOS's app
// model calls it. iOS has no Undo for a swap.
//
// Each answer says what should be true, not what to flip, so the same one twice changes nothing the second time. The page that was tapped
// can be behind: a swap in a block, day or slot that has gone is refused, and so is a say about an injury that has gone or is over.

extension LiftApp {
    private enum PlanAction: String { case swap, unswap, prioritise, startAssessment, setAside, allowBack, ruleOut, allow }

    /// A tap that writes (a `PlanAnswer`), as `BridgeJSON` of the `AppStatus` after it. One that changes nothing saves nothing, and
    /// answers the status as it is.
    public func planAnswerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: PlanAnswer = try Self.decode(requestJSON)
        let action: PlanAction = try Self.named(request.action, "answer")
        try restoreLive(moment)
        let state = try current(moment)
        // Nothing is read again after a save, as for a tap on Today.
        switch action {
        case .swap: try swapForTheBlock(request, state, moment)
        case .unswap: try putBack(request, state, moment)
        case .prioritise:
            guard let on = request.on else { throw .invalidRequest("Prioritise says on or off") }
            var settings = state.settings
            settings.autoPrioritise = on
            try save(settings, over: state, moment)
        case .startAssessment: try startLate(state, moment)
        case .setAside, .allowBack:
            let exercise = try exercise(request)
            if let settings = state.settings.settingAside(exercise.id, action == .setAside) { try save(settings, over: state, moment) }
        case .ruleOut, .allow: try overrule(request, out: action == .ruleOut, state, moment)
        }
        return BridgeJSON.string(status(moment))
    }

    /// The assessment for someone whose setup ended without it, from today. It's what they're counted from: nothing was planned before it,
    /// so no session was missed. The day is saved first, since once there's a block this can't be asked for again.
    private func startLate(_ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        guard state.canStartAssessment, let snapshot = state.snapshot else { return }
        var settings = state.settings
        settings.assessmentStart = moment.today
        try save(settings, over: state, moment)
        try startAssessment(snapshot, moment)
    }

    /// The exercise whose page was tapped. One the library doesn't have has a page too, and what its buttons save is its id.
    private func exercise(_ request: PlanAnswer) throws(LiftCoreError) -> Exercise {
        guard let id = request.exerciseID else { throw .invalidRequest("No exercise 'missing'") }
        return catalog.resolve(id)
    }

    private func swapForTheBlock(_ request: PlanAnswer, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        let (blockID, dayID) = (try Self.id(request.mesocycleID, "block"), try Self.id(request.dayID, "day"))
        let slotID = try Self.id(request.slotID, "slot")
        let exercise = try exercise(request)
        // A block only takes on what the library knows how to plan.
        guard catalog[exercise.id] != nil else { throw .invalidRequest("No exercise '\(exercise.id)'") }
        let stored = state.mesocycles.first { $0.id == blockID }
        let slot = stored?.days.first { $0.id == dayID }?.slots.first { $0.id == slotID }
        // The block has been rebuilt since, as when a swap that failed is tried again later: answered as done, it would leave the person
        // with a lift they think they swapped out.
        guard let stored, let slot else { throw .invalidRequest("No slot '\(slotID)' in the block any more") }
        guard var block = stored.swapping(slot: slotID, day: dayID, to: exercise.id, catalog: catalog) else { return }
        block.updatedAt = moment.now
        try save([block])
        lastSwapped.hold(LastSwapped.Held(mesocycleID: blockID, dayID: dayID, slot: slot, to: exercise.id))
    }

    /// The swaps for the block made here lately, each with its slot as it was, for their Undo: in memory, as what was deleted is. Swapping
    /// back would say "You swapped this in for …" of the lift that was there all along.
    struct LastSwapped {
        static let most = 8

        struct Held {
            var mesocycleID: UUID
            var dayID: UUID
            /// As it was before.
            var slot: SlotPlan
            /// The exercise that took its place.
            var to: String

            func isOf(_ slotID: UUID, _ exerciseID: String) -> Bool { slot.id == slotID && to == exerciseID }
        }

        /// Oldest first.
        private(set) var held: [Held] = []

        mutating func hold(_ swap: Held) {
            forget(swap.slot.id, swap.to)
            held.append(swap)
            if held.count > Self.most { held.removeFirst() }
        }

        mutating func forget(_ slotID: UUID, _ exerciseID: String) { held.removeAll { $0.isOf(slotID, exerciseID) } }
    }

    /// A swap's Undo: the slot as it was, while it still holds what that swap put there. With nothing held, or something else there by now,
    /// nothing is saved, and nothing's wrong: a second Undo finds it so.
    private func putBack(_ request: PlanAnswer, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        let (blockID, dayID) = (try Self.id(request.mesocycleID, "block"), try Self.id(request.dayID, "day"))
        let slotID = try Self.id(request.slotID, "slot")
        let exercise = try exercise(request)
        guard let swap = lastSwapped.held.first(where: { $0.mesocycleID == blockID && $0.dayID == dayID && $0.isOf(slotID, exercise.id) }),
            var block = state.mesocycles.first(where: { $0.id == blockID })?.puttingBack(swap.slot, day: dayID, takingOut: exercise.id)
        else { return }
        block.updatedAt = moment.now
        try save([block])
        lastSwapped.forget(slotID, exercise.id)
    }

    /// The settings as changed, unless nothing has. Nobody has any to change before they've set up.
    func save(_ settings: LiftSettings, over state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        guard state.profile != nil, settings != state.settings else { return }
        try save([settings.saved(over: state.settings, today: moment.today, now: moment.now)])
    }

    /// An exercise allowed despite an injury, or ruled out for it, on the injury itself, so every app and device sees it. Only an injury in
    /// force has a say to change: about one that has gone or is over nothing would be saved, so it's refused, for the person to be told.
    private func overrule(_ request: PlanAnswer, out: Bool, _ state: ReadState, _ moment: Moment) throws(LiftCoreError) {
        let periodID = try Self.id(request.periodID, "life mode")
        let exercise = try exercise(request)
        guard let period = LiftReading.activeInjuries(state.lifeModes, today: moment.today).first(where: { $0.id == periodID }),
            case .injury(let injury) = period.kind
        else { throw .invalidRequest("No injury '\(periodID)' in force any more") }
        guard injury.excludes(exercise) != out, let changed = period.togglingOverride(for: exercise) else { return }
        _ = try save(lifeMode: changed, moment)
    }

    // MARK: The session's bar

    /// The session in progress for the bar over the tabs, as `BridgeJSON` of a `LiveBarScreen`. Asking is as `planJSON` says.
    public func liveBarJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        return BridgeJSON.string(
            LiveBarScreen(
                live: live.map { live in
                    LiveBarView(
                        restEndsAtMillis: live.activeRest(now: moment.now).map { LiveSessionBuilder.millis($0.endsAt) },
                        next: live.current.map { catalog.resolve(live.items[$0.item].exerciseID).name })
                }))
    }
}

extension LiftApp.ReadState {
    /// Set up, with no block at all: a finish that was cut off before its assessment was saved.
    var canStartAssessment: Bool { LiftReading.onboarded(profile: profile, settings: settings) && mesocycles.isEmpty }
}
