import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// The Plan tab, Replan and "Choose a different phase", the plans they put before the person, and starting one. What's on offer, when and in what
// words is NutritionEngine's (`PlanOffers`, `MacroAnalysis.planChange`, `PhaseChoice`, `MiniCutChoice`). Here each offer gets an id
// and is held, so that what a tap starts is the plan that was on screen.

extension MacroApp {
    /// The Plan tab, as `BridgeJSON` of a `MacroPlanScreen`. What's on offer is worked out by the first call to need it after an
    /// analysis, since the forecast in it isn't free: a write and `settleJSON` never pay for it.
    public func planJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let (records, analysed) = try analysed(at: moment)
        offers.follow(analysed.analysis, number: analyses, records, moment)
        return BridgeJSON.string(
            MacroPlanScreen(records: records, analysis: analysed.analysis, offers: offers, status: status(moment), moment: moment))
    }

    /// Replan (a `MacroReplanRequest`), as `BridgeJSON` of a `MacroReplanScreen`: the plan from today for the goals as they are. The
    /// one that's held is answered again for as long as it can be; anything else asked for is worked out now.
    public func replanJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroReplanRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        offers.follow(analysed.analysis, number: analyses, records, moment)
        if request.held == nil || offers.offer(request.held)?.kind != .replan { offers.replan(analysed.analysis, records, moment) }
        return BridgeJSON.string(MacroReplanScreen(offer: offers.replan.map { MacroOffer($0, analysed.analysis, moment) }))
    }

    /// "Choose a different phase" over an offer (a `MacroChooserRequest`), as `BridgeJSON` of a `MacroChooserScreen`. Over one that
    /// isn't on offer any more, a restored sheet's or yesterday's, it's answered for the one that is now. Refused while there's only
    /// an early look, which has no button for it.
    public func phaseChooserJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroChooserRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        offers.follow(analysed.analysis, number: analyses, records, moment)
        guard let analysis = analysed.analysis, analysis.recommendationIsReady else {
            throw .invalidRequest("There's no plan to choose a phase over yet")
        }
        if offers.over(request.over) == nil { offers.replan(analysis, records, moment) }
        guard let over = offers.over(request.over) else { throw .invalidRequest("There's no plan to choose a phase over") }
        return BridgeJSON.string(MacroChooserScreen(over: over, records: records, analysis: analysis, moment: moment))
    }

    /// Starts what's on offer, or a phase chosen over it (a `MacroPlanStart`), as `BridgeJSON` of a `MacroPlanResult`: the plan in
    /// place of any other, its first targets from today, and the week's check-in put away. What was tapped starts, or nothing does:
    /// an offer the page had and that's since been overtaken is `changed`. A phase the person picked starts whatever has become of
    /// the recommendation under it, since the phase is what they read.
    ///
    /// When it throws, the plan may be in force already with the rest still to save (`change`): read the status again, and send the
    /// same request to finish.
    public func startPlanJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroPlanStart = try Self.decode(requestJSON)
        let asked = "\(#function) \(request.offer) \(request.choice ?? "as offered")"
        return BridgeJSON.string(
            try change(request.action, asked: asked, moment) { () throws(MacroCoreError) in try starting(request, moment) })
    }

    /// What `request` starts, from the numbers as they are now. The analysis comes first: it makes the week's check-in if that's due,
    /// so the plan starts over it rather than before it, and moves the offers on, which remember what they overtook.
    private func starting(_ request: MacroPlanStart, _ moment: Moment) throws(MacroCoreError) -> PlanChangeAsked {
        let (records, analysed) = try analysed(at: moment, settling: true)
        offers.follow(analysed.analysis, number: analyses, records, moment)
        guard let analysis = analysed.analysis, analysis.recommendationIsReady else {
            if offers.wasOffered(request.offer) { return .changed }
            throw .invalidRequest("There's nothing to start until the assessment is over")
        }
        guard let choice = request.choice else {
            guard let offer = offers.offer(request.offer) else { return offers.wasOffered(request.offer) ? .changed : .nothing }
            return .steps(try steps(toStart: offer.plan, fromPlanCheck: offer.kind == .check, records, analysis, moment))
        }
        // Only an offer that went by itself has another worked out in its place. After a start there's none, or a second tap would
        // start the same phase over again.
        if offers.over(request.offer) == nil, offers.wasOffered(request.offer) { offers.replan(analysis, records, moment) }
        guard let over = offers.over(request.offer) else { return .nothing }
        guard let plan = try chosen(choice, over: over.plan, records, moment) else { return .changed }
        return .steps(try steps(toStart: plan, fromPlanCheck: false, records, analysis, moment))
    }

    /// The plan `choice` makes from today, by the lists as they are today. Nil for "until your trip" once it isn't one of the lengths:
    /// the trip was there when the sheet opened, and has come too near or been deleted. Anything else that isn't listed was never
    /// offered, and is refused.
    private func chosen(
        _ choice: String, over: PhasePlan, _ records: MacroRecords, _ moment: Moment
    ) throws(MacroCoreError) -> PhasePlan? {
        let goals = records.profile?.goals
        if let phase = PhaseChoice.all(over: over).first(where: { $0.kind.rawValue == choice && !$0.asksLength }) {
            return .chosen(phase.kind, over: over, goals: goals, today: moment.today)
        }
        if let length = records.miniCutLengths(today: moment.today).first(where: { $0.id == choice }) {
            return .chosen(MiniCuts.phase(length.range), over: over, goals: goals)
        }
        if choice == MiniCutChoice.tripID { return nil }
        throw .invalidRequest("There's no '\(choice)' to choose")
    }
}

/// The plans on offer, each held from the call that worked it out: a new analysis that comes to the same plan keeps the offer, id and
/// all, so food logged while a card is on screen doesn't change what its button starts. A new day or another zone makes another even
/// when the words are the same, since a plan starts on the day it was made for.
///
/// The plans' `created` and `updatedAt` are the device's clock from when they were worked out. Nothing on a screen is read from them,
/// and starting one has to set both.
struct PlansOnOffer {
    enum Kind: String, CaseIterable {
        case recommended, early, finished, check, replan
    }

    struct Offer {
        /// Its own: a plan check's plan has the running plan's id.
        let id: UUID
        let kind: Kind
        let plan: PhasePlan
        /// The day and the zone it was made in.
        let day: Day
        let zone: TimeZone

        func isFor(_ moment: MacroApp.Moment) -> Bool { day == moment.today && zone == moment.zone }
    }

    /// NutritionEngine's own, as the last analysis has them.
    private(set) var plans = PlanOffers()
    private(set) var recommendation: Offer?
    private(set) var next: Offer?
    private(set) var check: Offer?
    /// Replan's, from the sheet being opened until a plan starts.
    private(set) var replan: Offer?

    /// The ids of the last offers that went without the plan being changed, oldest first. A tap can be sent before the page has read
    /// what took its offer's place, and is told that what it was for has changed, not that there was nothing to do.
    private var overtaken: [UUID] = []

    /// How many: more than go between a page being read and a tap on it.
    static let remembered = 16

    /// The analysis they're from (`MacroApp.analyses`), and the plan then in force.
    private var analysis: Int?
    private var running: UUID?

    /// How many times they've been worked out, for the tests: none of it is for a write to wait on.
    private(set) var workedOut = 0

    /// The offer with this id, if it's still one.
    func offer(_ id: String?) -> Offer? {
        guard let id else { return nil }
        return held.first { $0.id.uuidString == id }
    }

    private var held: [Offer] { [recommendation, next, check, replan].compactMap { $0 } }

    /// Keeps the ids of those of `before` that aren't on offer any more.
    private mutating func remember(_ before: [Offer]) {
        let now = Set(held.map(\.id))
        overtaken = (overtaken + before.map(\.id).filter { !now.contains($0) }).suffix(Self.remembered)
    }

    /// Whether this id was an offer's until something other than a change to the plan took it away.
    func wasOffered(_ id: String) -> Bool { overtaken.contains { $0.uuidString == id } }

    /// What a phase is chosen over: the offer with this id, or the one there is now when that one's gone.
    func over(_ id: String) -> Offer? { offer(id) ?? recommendation ?? next ?? replan }

    /// The plan in force is `plan` now, started or changed under its own id. What was on offer was worked out for the one before, and
    /// goes at once, not when the next analysis lands (`PlanOffers.dropRuledOut`): a second tap finds nothing to start, and isn't
    /// told that anything has changed, since what it asked for is done.
    mutating func planChanged(to plan: PhasePlan, today: Day) {
        plans.dropRuledOut(plan: plan, today: today)
        if plans.recommendation == nil { recommendation = nil }
        if plans.nextPlan == nil { next = nil }
        check = nil
        replan = nil
        overtaken = []
    }

    /// Has the offers be those of the last analysis, the `number`th, which is for the moment's own day and zone.
    mutating func follow(_ found: MacroAnalysis?, number: Int, _ records: MacroRecords, _ moment: MacroApp.Moment) {
        guard analysis != number else { return }
        let before = held
        defer { remember(before) }
        workedOut += 1
        plans = PlanOffers(found, plan: records.plan, today: moment.today)
        let change = found?.planChange(nextPlan: plans.nextPlan)
        recommendation = kept(
            recommendation, found?.recommendationIsReady == false ? .early : .recommended, plans.recommendation, moment)
        switch change {
        case .check(let plan):
            check = kept(check, .check, plan, moment)
            next = nil
        case .next(let plan):
            check = nil
            next = kept(next, .finished, plan, moment)
        case nil:
            check = nil
            next = nil
        }
        // Another plan has started, or the day it was planned from is over, or the goals it's for have changed.
        if let offer = replan, records.plan?.id != running || !offer.isFor(moment) || offer.plan.goals != records.profile?.goals { replan = nil }
        running = records.plan?.id
        analysis = number
    }

    /// Plans again, as opening Replan does.
    mutating func replan(_ found: MacroAnalysis?, _ records: MacroRecords, _ moment: MacroApp.Moment) {
        let before = held
        defer { remember(before) }
        workedOut += 1
        replan = kept(replan, .replan, PlanOffers.replan(records.plan, analysis: found, goals: records.profile?.goals), moment)
    }

    /// `offer` if `plan` is still what it says, else a new one.
    private func kept(_ offer: Offer?, _ kind: Kind, _ plan: PhasePlan?, _ moment: MacroApp.Moment) -> Offer? {
        guard let plan else { return nil }
        if let offer, offer.kind == kind, offer.isFor(moment), offer.plan.saysTheSame(as: plan) { return offer }
        return Offer(id: UUID(), kind: kind, plan: plan, day: moment.today, zone: moment.zone)
    }
}
