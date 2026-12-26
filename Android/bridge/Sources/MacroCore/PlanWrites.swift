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
/// would find the first half done and the offer gone, and the rest would never be saved. The rest of a start goes in by itself, too,
/// before the next change and before the next week's check-in (`MacroApp.finishStart`, `saveFirstTargets`).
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
        /// Its first targets, in place of what was made on their day, and next week's check-in made again for it when there was one
        /// (`PlanStart.nextCheckIn`). In one commit: with the first alone in on the Monday, the old one would be the later of the two.
        case firstTargets(CheckIn, next: CheckIn?)
        /// The week's check-in put away, and no phase of the person's own over the plan's (`PlanStart.settled`). What else the
        /// settings say may be changed before a second try, so they're read when they're saved.
        case settings
        /// A day put away on Today, and nothing else of the settings.
        case putAway(Day)
        /// The same for the check-in with this id if its answers say so once it's saved (`PlanEdits.putAway`). One of them may have been
        /// taken back before a second try.
        case putAwayAnswered(UUID)
        /// The person's own targets from their day, or the plan's again, and next week's check-in after them when it's made
        /// (`CheckInSaves.own`).
        case ownTargets(CheckIn)
        /// The person's own targets gone, where there's no plan to go back to (`OwnTargets.Back.remove`).
        case withoutOwnTargets([UUID])
        /// The week's check-in put away, whichever that is with the ones before this saved.
        case putWeekAway
        /// The profile, with its goals changed.
        case profile(SharedProfile)
        /// The person's own finish line in centimetres, or nil for the default, and nothing else of the settings.
        case finishLine(Double?)
        /// A life mode with its new dates, or the copy of one that says it's deleted.
        case life(LifeModePeriod)

        /// For the log.
        var name: String {
            switch self {
            case .planCheckUsed, .planKept, .answered: "week's check-in"
            case .plan: "plan"
            case .replaced: "plans it replaces"
            case .firstTargets: "first targets"
            case .settings, .putAway, .putAwayAnswered, .putWeekAway: "settings"
            case .ownTargets, .withoutOwnTargets: "own targets"
            case .profile: "profile"
            case .finishLine: "finish line"
            case .life: "life mode"
            }
        }

        /// The change the tap was for, which the rest only goes with.
        var isThePlan: Bool { if case .plan = self { true } else { false } }

        var isTheFirstTargets: Bool { if case .firstTargets = self { true } else { false } }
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

    /// Whether this is the rest of a start whose plan is in force. It goes in before any later change (`MacroApp.finishStart`), which
    /// is then judged by the store iOS would have had: there a start is whole before anything else can be tapped.
    var isTheRestOfAStart: Bool { tap != nil && !left.contains(where: \.isThePlan) }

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

/// A change that stopped half way.
struct UnfinishedChange {
    /// The tap's own id as it was sent, for the answer that says it's finished.
    var action: String
    /// What it was sent for.
    var asked: String
    var steps: PlanSteps
}

extension MacroPlanResult: MacroAnswer {
    var wrote: Bool { result == MacroPlanResultKind.saved.rawValue }

    func again(with status: MacroAppStatus) -> MacroPlanResult { MacroPlanResult(result: result, finished: finished, status: status) }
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
    /// What an earlier start has left to save goes in first (`finishStart`), and `work` is then asked: a check-in the start has taken
    /// the place of can't be answered. When that fails, it throws with nothing of this change saved. Only another plan in place of the
    /// started one, which is `replacing`, lets go of the rest instead. The answer names what was finished.
    ///
    /// `asked` is what the action is for, the call's name and its request. The same action sent for anything else is refused: its
    /// answer would be another's. With `analysing` the numbers are worked out again before it returns, so what's opened by its answer
    /// has them; without, the next page to read does that, or `settle`.
    func change(
        _ action: String, asked: String, _ moment: Moment, replacing: Bool = false, analysing: Bool = true,
        _ work: () throws(MacroCoreError) -> PlanChangeAsked
    ) throws(MacroCoreError) -> MacroPlanResult {
        let id = try Self.actionID(action)
        try records(at: moment)
        if let given: MacroPlanResult = try answer(to: id, sentTo: asked, moment) { return given }
        let held = unfinished[id]
        if let held, held.asked != asked { throw Self.anothers(action, sentTo: held.asked, now: asked) }
        if !replacing { try finishStart(before: id, moment) }

        var change: UnfinishedChange
        if let held {
            if try isOvertaken(held.steps, moment) {
                letGo(of: id, moment)
                return result(.changed, moment)
            }
            change = held
        } else {
            switch try work() {
            case .nothing: return result(.nothing, moment)
            case .changed: return result(.changed, moment)
            case .steps(let steps): change = UnfinishedChange(action: action, asked: asked, steps: steps)
            }
        }
        guard try save(&change, as: id, moment) else { return result(.notSaved, moment) }

        if analysing {
            do throws(MacroCoreError) {
                try analysed(at: moment)
            } catch {
                Self.planLog.error("The change is saved, and reading it back failed: \(String(describing: error), privacy: .public)")
            }
        }
        let saved = result(.saved, moment)
        actions.keep(saved, to: id, sentTo: asked)
        return saved
    }

    /// Saves what's left of `change`, whose action is `id`, in order. False when the store won't take the plan, or the first step
    /// whatever it is, with nothing after it done. When a step fails it throws, and what's left once it has begun is held.
    private func save(_ change: inout UnfinishedChange, as id: UUID, _ moment: Moment) throws(MacroCoreError) -> Bool {
        while let step = change.steps.left.first {
            let landed: Bool
            do throws(MacroCoreError) {
                landed = try take(step, of: change.steps, moment)
            } catch {
                if change.steps.begun { unfinished[id] = change }
                throw error
            }
            if !landed {
                if !change.steps.begun || step.isThePlan {
                    unfinished[id] = nil
                    return false
                }
                Self.planLog.error("The store kept its own \(step.name, privacy: .public) over a change to the plan")
            }
            if !change.steps.begun {
                for (other, held) in unfinished where held.steps.isRuledOut(by: change.steps) { letGo(of: other, moment) }
            }
            change.steps.done()
        }
        unfinished[id] = nil
        return true
    }

    /// Tries again to save a start's first targets, on a later day than its tap or when the week's check-in is due, which has to wait for
    /// them. Made from the numbers they're to take the place of, it would be the later of the two, and would bring those back for the
    /// week, a person's own among them, with the start said to be finished. Whether they're in: another failure is logged, and no more is
    /// said of it than was.
    func saveFirstTargets(_ moment: Moment) -> Bool {
        do throws(MacroCoreError) {
            try finishStart(moment)
        } catch {
            Self.planLog.error("A start's first targets fail again, and the week's check-in waits: \(String(describing: error), privacy: .public)")
        }
        return firstTargetsToSave == nil
    }

    /// The day of the tap on a start that's in force with its first targets still to save. Nil when there's none.
    var firstTargetsToSave: Day? {
        unfinished.values.first { $0.steps.isTheRestOfAStart && $0.steps.left.contains(where: \.isTheFirstTargets) }?.steps.day
    }

    /// Saves the rest of a start, unless it's the one with the action `id`, which is being tried again itself. There's one at the
    /// most: a start puts another plan in, which lets go of the rest of the one before, or is a used plan check, which comes after it
    /// here. Dismissing what was said of it doesn't let go of it: that puts away the words, not the plan the person started.
    private func finishStart(before id: UUID? = nil, _ moment: Moment) throws(MacroCoreError) {
        for (other, held) in unfinished where other != id && held.steps.isTheRestOfAStart {
            var start = held
            _ = try save(&start, as: other, moment)
            finish(start, as: other, moment)
        }
    }

    /// `change` has nothing left to save, though its own action wasn't sent again. That's `saved` from here, and the next answer says
    /// that it's finished.
    private func finish(_ change: UnfinishedChange, as id: UUID, _ moment: Moment) {
        unfinished[id] = nil
        actions.keep(MacroPlanResult(result: MacroPlanResultKind.saved.rawValue, finished: [], status: status(moment)), to: id, sentTo: change.asked)
        finishedUnsaid.append(change.action)
    }

    /// What a change came to, with the earlier ones that are finished since the last answer. An answer that never comes, since the
    /// change failed, leaves them to the next.
    private func result(_ kind: MacroPlanResultKind, _ moment: Moment) -> MacroPlanResult {
        do throws(MacroCoreError) {
            for (id, held) in unfinished where try hasNothingLeft(held.steps, moment) { finish(held, as: id, moment) }
        } catch {
            Self.planLog.error("What an earlier change had left can't be read: \(String(describing: error), privacy: .public)")
        }
        defer { finishedUnsaid = [] }
        return MacroPlanResult(result: kind.rawValue, finished: finishedUnsaid, status: status(moment))
    }

    /// Whether all `steps` had left was to put a check-in away that has been put away since, or isn't to be any more: Got it after a
    /// Keep my plan that stopped half way.
    private func hasNothingLeft(_ steps: PlanSteps, _ moment: Moment) throws(MacroCoreError) -> Bool {
        for step in steps.left {
            switch step {
            case .putAway(let day): if try isToPutAway(day, moment) { return false }
            case .putAwayAnswered(let id): if let day = try answered(id), try isToPutAway(day, moment) { return false }
            case .putWeekAway: if try isToPutAway(weekCheckInDay(steps), moment) { return false }
            default: return false
            }
        }
        return true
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
        actions.keep(
            MacroPlanResult(result: MacroPlanResultKind.changed.rawValue, finished: [], status: status(moment)), to: id, sentTo: change.asked)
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
        case .firstTargets(var first, let next):
            // Beside what the store has now, which can be more than when the change was worked out.
            let stored = try all(CheckIn.self)
            first.updatedAt = try later(than: CheckIn.self, id: first.id, first.updatedAt)
            var saves = CheckInSaves.forItsDay(first, stored: stored)
            if var next {
                next.updatedAt = try later(than: CheckIn.self, id: next.id, next.updatedAt)
                let again = CheckInSaves.madeAgain(next, stored: stored)
                saves.saves += again.saves
                saves.deletes += again.deletes
            }
            let outcomes = try save(saves, moment)
            return saves.saves.allSatisfy { outcomes[$0.id] == .written }
        case .settings:
            let stored = MacroReading.settings(try all(MacroSettings.self))
            var settings = PlanStart.settled(stored, checkIns: try all(CheckIn.self), today: steps.day, now: moment.now)
            if let day = settings.checkInPutAway, !(try isToPutAway(day, moment)) { settings.checkInPutAway = stored.checkInPutAway }
            settings.updatedAt = try later(than: MacroSettings.self, id: settings.id, moment.now)
            return try save([settings], moment)[settings.id] == .written
        case .putAway(let day):
            return try putAway(day, moment)
        case .putAwayAnswered(let id):
            guard let day = try answered(id) else { return true }
            return try putAway(day, moment)
        case .ownTargets(let own):
            return try saveOwn(own, moment)
        case .withoutOwnTargets(let ids):
            try delete(CheckIn.self, ids: ids, moment)
            return true
        case .putWeekAway:
            return try putAway(weekCheckInDay(steps), moment)
        case .profile(var profile):
            profile.updatedAt = try later(than: ProfileRecord.self, id: ProfileRecord.singletonID, moment.now)
            return try save([ProfileRecord(profile)], moment)[ProfileRecord.singletonID] == .written
        case .finishLine(let cm):
            var settings = MacroReading.settings(try all(MacroSettings.self))
            settings.finishWaistCm = cm
            settings.updatedAt = try later(than: MacroSettings.self, id: settings.id, moment.now)
            return try save([settings], moment)[settings.id] == .written
        case .life(var period):
            let stamp = try later(than: LifeModeRecord.self, id: period.id, moment.now)
            if period.isDeleted { period = period.deleted(at: stamp) } else { period.updatedAt = stamp }
            return try save([LifeModeRecord(period)], moment)[period.id] == .written
        }
    }

    /// Saves the person's own targets, or the plan's again, on their day and on next week's check-in when it's made. Whether the store has
    /// their day's.
    func saveOwn(_ checkIn: CheckIn, _ moment: Moment) throws(MacroCoreError) -> Bool {
        var own = checkIn
        own.updatedAt = moment.now
        var saves = CheckInSaves.own(own, stored: try all(CheckIn.self))
        for place in saves.saves.indices {
            let made = saves.saves[place]
            saves.saves[place].updatedAt = try later(than: CheckIn.self, id: made.id, made.updatedAt)
        }
        return try save(saves, moment)[own.id] == .written
    }

    private func weekCheckInDay(_ steps: PlanSteps) throws(MacroCoreError) -> Day {
        CheckInSaves.weekCheckInDay(try all(CheckIn.self), today: steps.day)
    }

    /// Puts the check-in of `day` away on Today, if it's still to be.
    private func putAway(_ day: Day, _ moment: Moment) throws(MacroCoreError) -> Bool {
        guard try isToPutAway(day, moment) else { return true }
        var settings = MacroReading.settings(try all(MacroSettings.self))
        settings.checkInPutAway = day
        settings.updatedAt = try later(than: MacroSettings.self, id: settings.id, moment.now)
        return try save([settings], moment)[settings.id] == .written
    }

    /// Whether the check-in of `day` is still to be put away on Today. It isn't when it is already, nor once a newer one has been made,
    /// before a second try: Today is done with this one, and only the day last put away is remembered, so the newer one would be back.
    private func isToPutAway(_ day: Day, _ moment: Moment) throws(MacroCoreError) -> Bool {
        let newest = CheckIns.newest(MacroReading.checkIns(try all(CheckIn.self)), today: moment.today)
        return MacroReading.settings(try all(MacroSettings.self)).checkInPutAway != day && newest.map { $0.day <= day } ?? true
    }

    /// The day the check-in with this id is put away for its answers. Nil for one that's gone, or has a question open.
    private func answered(_ id: UUID) throws(MacroCoreError) -> Day? {
        try all(CheckIn.self).first { $0.id == id }.flatMap(PlanEdits.putAway(answered:))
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
        var start = PlanStart.make(
            plan, fromPlanCheck: fromPlanCheck, analysis: analysis, latestWeighIn: WeighInForm.latest(records.weighIns), storedPlans: stored,
            current: records.plan, checkIns: records.checkIns, settings: records.settings, today: moment.today, now: moment.now)
        var started = start.plan
        // Its days begin with the tap, not when the page worked it out. A plan check's is the running plan, which began long ago.
        if !fromPlanCheck { started.created = moment.now }
        for other in stored.map(\.updatedAt) { started.updatedAt = PlanEdits.stamp(started.updatedAt, after: other) }

        var steps: [PlanSteps.Step] = fromPlanCheck ? [.planCheckUsed] : []
        start.plan = started
        steps += [.plan(started), .replaced(start.replacedPlans)]
        let next = records.macroState(moment).flatMap { start.nextCheckIn(in: $0, calendar: moment.calendar) }
        steps += start.checkIns.saves.map { .firstTargets($0, next: next) }
        return PlanSteps(steps + [.settings], by: tap, on: moment.today)
    }
}
