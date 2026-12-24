import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords

// How a change to the plan, or to the week's check-in under it, is saved. What's saved is NutritionEngine's (`PlanStart`, `PlanEdits`,
// `CheckInSaves`). Here it's put in the store in an order that leaves a plan in force wherever it stops, each record stamped past the
// store's own copy of it.

/// What a change to the plan has left to save, in order. The store commits one kind of record at a time, so a change can stop half
/// way. What's left is then held by its action (`MacroApp.unfinished`), and trying again goes on from there: worked out again, it
/// would find the first half done and the offer gone, and the rest would never be saved.
///
/// It's in memory only. The app ended half way loses the rest, as on iOS. The next week's check-in then puts the targets right, unless
/// they're the person's own, which carry on until they're turned off.
struct PlanSteps {
    enum Step {
        /// The change the week's check-in found has been used (`PlanEdits.usedPlanCheck`). Before the plan it changes: with the plan
        /// at its lower pace and the check still on, the page would offer the change again, to lower it once more.
        case planCheckUsed
        /// The change it found has been turned down (`PlanEdits.keptPlan`).
        case planKept
        /// The week's check-in with an answer on it.
        case answered(CheckIn)
        /// The plan that starts, or that changes under its id.
        case plan(PhasePlan)
        /// The plans it takes the place of. They go once it's in: until then one of them is the plan in force.
        case replaced([UUID])
        /// Its first targets, in place of what was made on their day.
        case firstTargets(CheckIn)
        /// The week's check-in put away, and no phase of the person's own over the plan's (`PlanStart.settled`). What else the
        /// settings say may be changed before a second try, so they're read when they're saved.
        case settings
        /// A day put away on Today, and nothing else of the settings.
        case putAway(Day)
        /// The same for the check-in with this id if its answers say so once it's saved (`PlanEdits.putAway`). One of them may have been
        /// taken back before a second try.
        case putAwayAnswered(UUID)
        /// The profile, with its goals changed.
        case profile(SharedProfile)

        /// For the log.
        var name: String {
            switch self {
            case .planCheckUsed, .planKept, .answered: "week's check-in"
            case .plan: "plan"
            case .replaced: "plans it replaces"
            case .firstTargets: "first targets"
            case .settings, .putAway, .putAwayAnswered: "settings"
            case .profile: "profile"
            }
        }

        /// The change the tap was for, which the rest only goes with.
        var isThePlan: Bool { if case .plan = self { true } else { false } }
    }

    /// The tap on Start it's for. Nil for a change that isn't one.
    let tap: PlansOnOffer.Tap?
    /// The day of the tap, which a second try can come after: what's left is still for the check-ins of that day.
    let day: Day
    private(set) var left: [Step]
    /// Whether the first is in the store.
    private(set) var begun = false
    /// The id of the plan it puts in force or changes. Nil for a change to the week's check-in or to the goals, which leaves the plan as
    /// it is.
    private let plan: UUID?

    init(_ steps: [Step], by tap: PlansOnOffer.Tap? = nil, on day: Day) {
        left = steps
        self.tap = tap
        self.day = day
        plan = steps.lazy.compactMap { if case .plan(let plan) = $0 { plan.id } else { nil } }.first
    }

    /// Whether what's left here is wrong to save once `later` has begun: the copy of a plan that has been changed or replaced since,
    /// and anything else that was for a plan another has taken the place of. What's left of a start whose plan is still in force is
    /// still to be saved, whatever else has been: without its first targets the person's own would stay on.
    func isRuledOut(by later: PlanSteps) -> Bool {
        guard let plan, let changed = later.plan else { return false }
        return plan != changed || left.contains(where: \.isThePlan)
    }

    mutating func done() {
        left.removeFirst()
        begun = true
    }
}

/// What a tap comes to, before anything is saved.
enum PlanChangeAsked {
    /// The very same has been done already, and it stands.
    case nothing
    /// What it names isn't there any more.
    case changed
    case steps(PlanSteps)
}

/// A change that stopped half way, and what its action was sent for.
struct UnfinishedChange {
    var asked: String
    var steps: PlanSteps
}

extension MacroPlanResult: MacroAnswer {
    init(_ kind: MacroPlanResultKind, _ status: MacroAppStatus) { self.init(result: kind.rawValue, status: status) }

    var wrote: Bool { result == MacroPlanResultKind.saved.rawValue }

    func again(with status: MacroAppStatus) -> MacroPlanResult { MacroPlanResult(result: result, status: status) }
}

extension MacroApp {
    static let planLog = StadigLogger(subsystem: "dev.svindland.stadig.macro", category: "plan")

    /// Makes the change to the plan that `action` asks for, once, as `once` does for what's one write. `work` says what there is to
    /// save, from an analysis of its own, and saves nothing of the change itself.
    ///
    /// - The first step fails: it throws, and nothing of the change is saved. Trying again works it out again, by the day it is then.
    /// - The store won't take the plan (a newer version of the app has saved over it), or the first step whatever it is: `notSaved`,
    ///   and nothing after it is done.
    /// - A later step fails: it throws with the change begun, and the same action goes on from that step, unless the next check-in has
    ///   looked at the plan since (`isOvertaken`), which is `changed`.
    /// - The store won't take a later record, or the reading after the last step fails: `saved` all the same, and logged. The change
    ///   the person asked for is in force, and to be told that it isn't would have them make it again.
    ///
    /// `asked` is what the action is for, the call's name and its request. The same action sent for anything else is refused: its
    /// answer would be another's. With `analysing` the numbers are worked out again before it returns, so what's opened by its answer
    /// has them; without, the next page to read does that, or `settle`.
    func change(
        _ action: String, asked: String, _ moment: Moment, analysing: Bool = true,
        _ work: () throws(MacroCoreError) -> PlanChangeAsked
    ) throws(MacroCoreError) -> MacroPlanResult {
        let id = try Self.actionID(action)
        try records(at: moment)
        if let given: MacroPlanResult = try answer(to: id, sentTo: asked, moment) { return given }

        var steps: PlanSteps
        if let held = unfinished[id] {
            guard held.asked == asked else { throw Self.anothers(action, sentTo: held.asked, now: asked) }
            if try isOvertaken(held.steps, moment) {
                letGo(of: id, moment)
                return MacroPlanResult(.changed, status(moment))
            }
            steps = held.steps
        } else {
            switch try work() {
            case .nothing: return MacroPlanResult(.nothing, status(moment))
            case .changed: return MacroPlanResult(.changed, status(moment))
            case .steps(let made): steps = made
            }
        }

        while let step = steps.left.first {
            let landed: Bool
            do throws(MacroCoreError) {
                landed = try take(step, of: steps, moment)
            } catch {
                if steps.begun { unfinished[id] = UnfinishedChange(asked: asked, steps: steps) }
                throw error
            }
            if !landed {
                if !steps.begun || step.isThePlan {
                    unfinished[id] = nil
                    return MacroPlanResult(.notSaved, status(moment))
                }
                Self.planLog.error("The store kept its own \(step.name, privacy: .public) over a change to the plan")
            }
            if !steps.begun { for (other, held) in unfinished where held.steps.isRuledOut(by: steps) { letGo(of: other, moment) } }
            steps.done()
        }
        unfinished[id] = nil

        if analysing {
            do throws(MacroCoreError) {
                try analysed(at: moment)
            } catch {
                Self.planLog.error("The change is saved, and reading it back failed: \(String(describing: error), privacy: .public)")
            }
        }
        let result = MacroPlanResult(.saved, status(moment))
        actions.keep(result, to: id, sentTo: asked)
        return result
    }

    /// Whether a used plan check, off its check-in with the plan still as it was, has had a newer check-in made since its tap. That one
    /// has looked for itself, at the pace as it still was. This change saved under it would leave its card up, to lower the pace again.
    private func isOvertaken(_ steps: PlanSteps, _ moment: Moment) throws(MacroCoreError) -> Bool {
        guard steps.left.contains(where: \.isThePlan) else { return false }
        // Makes the check-in when it's due and nothing has read since.
        let checkIns = try analysed(at: moment).records.checkIns
        guard let newest = CheckIns.newest(checkIns, today: moment.today)?.day else { return false }
        // The day can go back too, on a flight west: the newest there is an older one, and nothing has looked since.
        guard let found = CheckIns.newest(checkIns, today: steps.day)?.day else { return true }
        return newest > found
    }

    /// Lets go of what an earlier change had left to save, which was for the plan and the targets as they were. Tried again, it's told
    /// that things have changed. Worked out again, a phase chosen for the earlier one would start in place of a later one.
    private func letGo(of id: UUID, _ moment: Moment) {
        guard let change = unfinished.removeValue(forKey: id) else { return }
        actions.keep(MacroPlanResult(.changed, status(moment)), to: id, sentTo: change.asked)
    }

    /// Saves one step of `steps`, as of the day of its tap. Whether the store has it now.
    private func take(_ step: PlanSteps.Step, of steps: PlanSteps, _ moment: Moment) throws(MacroCoreError) -> Bool {
        switch step {
        case .planCheckUsed:
            let checkIns = MacroReading.checkIns(try all(CheckIn.self))
            guard let used = PlanEdits.usedPlanCheck(checkIns, today: steps.day, now: moment.now) else { return true }
            return try save([used], moment)[used.id] == .written
        case .planKept:
            let checkIns = MacroReading.checkIns(try all(CheckIn.self))
            guard var kept = PlanEdits.keptPlan(checkIns, today: steps.day, now: moment.now) else { return true }
            kept.updatedAt = try later(than: CheckIn.self, id: kept.id, kept.updatedAt)
            guard try save([kept], moment)[kept.id] == .written else { return false }
            offers.planKept(on: kept.id)
            return true
        case .answered(var checkIn):
            checkIn.updatedAt = try later(than: CheckIn.self, id: checkIn.id, checkIn.updatedAt)
            return try save([checkIn], moment)[checkIn.id] == .written
        case .plan(let plan):
            guard try save([plan], moment)[plan.id] == .written else { return false }
            offers.planChanged(to: plan, by: steps.tap, today: steps.day)
            return true
        case .replaced(let ids):
            try delete(PhasePlan.self, ids: ids, moment)
            return true
        case .firstTargets(var first):
            first.updatedAt = try later(than: CheckIn.self, id: first.id, first.updatedAt)
            // Beside what the store has now, which can be more than when the change was worked out.
            return try save(CheckInSaves.forItsDay(first, stored: try all(CheckIn.self)), moment)[first.id] == .written
        case .settings:
            let stored = MacroReading.settings(try all(MacroSettings.self))
            var settings = PlanStart.settled(stored, checkIns: try all(CheckIn.self), today: steps.day, now: moment.now)
            settings.updatedAt = try later(than: MacroSettings.self, id: settings.id, moment.now)
            return try save([settings], moment)[settings.id] == .written
        case .putAway(let day):
            return try putAway(day, moment)
        case .putAwayAnswered(let id):
            guard let checkIn = try all(CheckIn.self).first(where: { $0.id == id }), let day = PlanEdits.putAway(answered: checkIn) else {
                return true
            }
            return try putAway(day, moment)
        case .profile(var profile):
            profile.updatedAt = try later(than: ProfileRecord.self, id: ProfileRecord.singletonID, moment.now)
            return try save([ProfileRecord(profile)], moment)[ProfileRecord.singletonID] == .written
        }
    }

    /// Puts the check-in of `day` away on Today. There's nothing to save when it is already, nor once a newer one has been made, before
    /// a second try: Today is done with this one, and only the day last put away is remembered, so the newer one would be back.
    private func putAway(_ day: Day, _ moment: Moment) throws(MacroCoreError) -> Bool {
        let newest = CheckIns.newest(MacroReading.checkIns(try all(CheckIn.self)), today: moment.today)
        var settings = MacroReading.settings(try all(MacroSettings.self))
        guard settings.checkInPutAway != day, newest.map({ $0.day <= day }) ?? true else { return true }
        settings.checkInPutAway = day
        settings.updatedAt = try later(than: MacroSettings.self, id: settings.id, moment.now)
        return try save([settings], moment)[settings.id] == .written
    }

    /// `date`, or just past the store's copy of the record when that's later, or past its deletion: from a clock ahead of this one,
    /// or before this one was set back, either would have the store pass over what's saved now.
    func later<Record: StoredRecord>(than type: Record.Type, id: UUID, _ date: Date) throws(MacroCoreError) -> Date {
        PlanEdits.stamp(date, after: try stamp(of: type, id: id))
    }

    /// What starting `plan` saves (`PlanStart`), in Android's order: the plan, and what it replaces after, so that one is in force
    /// wherever it stops. iOS deletes first, and each of its saves is one of its own too: stopped after the first, it has no plan.
    ///
    /// The plan is stamped past every other in the store, since the newest is the one in force: over one stamped ahead of the clock
    /// it would be passed over by the reading, though the store had taken it.
    func steps(
        toStart plan: PhasePlan, by tap: PlansOnOffer.Tap?, fromPlanCheck: Bool, _ records: MacroRecords, _ analysis: MacroAnalysis,
        _ moment: Moment
    ) throws(MacroCoreError) -> PlanSteps {
        let stored = try all(PhasePlan.self)
        let start = PlanStart.make(
            plan, fromPlanCheck: fromPlanCheck, analysis: analysis, latestWeighIn: records.weighIns.last { !$0.excluded }, storedPlans: stored,
            current: records.plan, checkIns: records.checkIns, settings: records.settings, today: moment.today, now: moment.now)
        var started = start.plan
        // Its days begin with the tap, not when the page worked it out. A plan check's is the running plan, which began long ago.
        if !fromPlanCheck { started.created = moment.now }
        for other in stored.map(\.updatedAt) { started.updatedAt = PlanEdits.stamp(started.updatedAt, after: other) }

        var steps: [PlanSteps.Step] = fromPlanCheck ? [.planCheckUsed] : []
        steps += [.plan(started), .replaced(start.replacedPlans)]
        steps += start.checkIns.saves.map(PlanSteps.Step.firstTargets)
        return PlanSteps(steps + [.settings], by: tap, on: moment.today)
    }
}
