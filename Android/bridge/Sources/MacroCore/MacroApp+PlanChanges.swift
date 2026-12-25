import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// The buttons on the cards of Plan and Up next that change the plan or see to the week's check-in, the check-ins listed under Plan, and
// the three questions on the newest. What each saves, and when it's offered, is NutritionEngine's (`PlanEdits`, `CheckIns`,
// `DecisionOffer`, `WeekAnswers`). Each is given the store's copy, not the one held in memory, and saved by `change`, once.

extension MacroApp {
    /// The weekly check-ins, as `BridgeJSON` of a `MacroCheckInsScreen`.
    public func checkInsJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let (records, analysed) = try analysed(at: moment)
        return BridgeJSON.string(
            MacroCheckInsScreen(records: records, analysis: analysed.analysis, status: status(moment), today: moment.today))
    }

    /// Does what a card's button asks for (a `MacroPlanChange`), as `BridgeJSON` of a `MacroPlanResult`. It's for the card that was
    /// tapped: "Got it" as Sunday's check-in is made doesn't put that one away unseen, and is `changed`, like a button on any card that
    /// has gone. `nothing` is for the same button on the same card once it has done what it does.
    ///
    /// When it throws, some of it may be saved already (`change`): send the same request to finish.
    public func changePlanJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroPlanChange = try Self.decode(requestJSON)
        guard let kind = MacroPlanChangeKind(rawValue: request.kind) else { throw .invalidRequest("There's no '\(request.kind)' to tap") }
        let asked = "\(#function) \(kind.rawValue) \(request.of)"
        return BridgeJSON.string(
            try change(request.action, asked: asked, moment) { () throws(MacroCoreError) in
                switch kind {
                case .keepPlan, .gotIt: try seeing(to: request.of, kind, moment)
                case .keepCutting, .notNow, .changeGoal: try deciding(on: request.of, kind, moment)
                }
            })
    }

    /// Sets one answer to the week's questions, or takes it back (a `MacroWeekAnswer`), as `BridgeJSON` of a `MacroPlanResult`. All
    /// three given puts the check-in away. An answer to a check-in that can't be answered any more is `changed`, and doesn't go on the
    /// one that has taken its place. `nothing` is for the answer that's there.
    ///
    /// The numbers aren't worked out again here, though a "No" can change the plan: the next page to read has what it comes to, or
    /// `settleJSON`.
    public func answerWeekJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroWeekAnswer = try Self.decode(requestJSON)
        let asked = "\(#function) \(request.checkIn) \(request.question) \(request.choice ?? "taken back")"
        return BridgeJSON.string(
            try change(request.action, asked: asked, moment, analysing: false) { () throws(MacroCoreError) in try answering(request, moment) })
    }

    /// Keep my plan and Got it, on the week's check-in with the id `tapped`. The analysis comes first, here and below: it makes the
    /// check-in that's due, which is then the week's.
    private func seeing(to tapped: String, _ kind: MacroPlanChangeKind, _ moment: Moment) throws(MacroCoreError) -> PlanChangeAsked {
        try analysed(at: moment, settling: true)
        let stored = MacroReading.checkIns(try all(CheckIn.self))
        guard let week = CheckIns.newest(stored, today: moment.today), week.id.uuidString == tapped else { return .changed }
        if kind == .gotIt {
            let settings = MacroReading.settings(try all(MacroSettings.self))
            return settings.checkInPutAway == week.day ? .nothing : .steps(PlanSteps([.putAway(week.day)], on: moment.today))
        }
        guard PlanEdits.keptPlan(stored, today: moment.today, now: moment.now) != nil else { return offers.kept == week.id ? .nothing : .changed }
        return .steps(PlanSteps([.planKept, .putAway(week.day)], on: moment.today))
    }

    /// Keep cutting, Not now and Change goal, on what was decided for the plan with the id `tapped`.
    private func deciding(on tapped: String, _ kind: MacroPlanChangeKind, _ moment: Moment) throws(MacroCoreError) -> PlanChangeAsked {
        let analysis = try analysed(at: moment, settling: true).analysed.analysis
        guard let plan = MacroReading.plan(try all(PhasePlan.self)), plan.id.uuidString == tapped else { return .changed }
        let offer = analysis?.decision.map(DecisionOffer.init)
        switch kind {
        case .keepPlan, .gotIt: return .changed
        case .keepCutting:
            guard let kept = PlanEdits.keptCutting(plan, input: analysis?.managedInput, now: moment.now) else {
                return plan.decision?.keptCutting == true ? .nothing : .changed
            }
            return .steps(try steps(toChange: kept, moment))
        case .notNow:
            if plan.decision?.offerDeclined == true { return .nothing }
            guard offer == .changeGoal, let declined = PlanEdits.declinedFinish(plan, now: moment.now) else { return .changed }
            return .steps(try steps(toChange: declined, moment))
        case .changeGoal:
            // On offer for as long as Leaner is among the goals, so there is one to change.
            guard offer == .changeGoal, let profile = MacroReading.profile(try all(ProfileRecord.self)) else { return .changed }
            return .steps(PlanSteps([.profile(PlanEdits.afterFinish(profile))], on: moment.today))
        }
    }

    /// What saves `plan`, changed under its id.
    private func steps(toChange plan: PhasePlan, _ moment: Moment) throws(MacroCoreError) -> PlanSteps {
        var plan = plan
        plan.updatedAt = try later(than: PhasePlan.self, id: plan.id, plan.updatedAt)
        return PlanSteps([.plan(plan)], on: moment.today)
    }

    private func answering(_ request: MacroWeekAnswer, _ moment: Moment) throws(MacroCoreError) -> PlanChangeAsked {
        let asks = try analysed(at: moment).analysed.analysis?.asksHowItFelt == true
        let stored = MacroReading.checkIns(try all(CheckIn.self))
        guard let week = CheckIns.answerable(stored, asksHowItFelt: asks, today: moment.today), week.id.uuidString == request.checkIn else {
            return .changed
        }
        let given = week.answers ?? WeekAnswers()
        // Neither is said: what's refused ends in the log.
        guard let answers = given.setting(request.question, to: request.choice) else { throw .invalidRequest("There's no such answer to the week") }
        guard answers != given, let answered = PlanEdits.answered(answers, stored, today: moment.today, now: moment.now) else { return .nothing }
        return .steps(PlanSteps([.answered(answered), .putAwayAnswered(answered.id)], on: moment.today))
    }
}
