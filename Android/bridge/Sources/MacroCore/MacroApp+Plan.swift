import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// The Plan tab, Replan and "Choose a different phase", and the plans they put before the person. What's on offer, when and in what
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
    /// isn't on offer any more, a restored sheet's or yesterday's, it's answered for the one that is now.
    public func phaseChooserJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroChooserRequest = try Self.decode(requestJSON)
        let (records, analysed) = try analysed(at: moment)
        offers.follow(analysed.analysis, number: analyses, records, moment)
        if offers.offer(request.over) == nil, offers.recommendation == nil, offers.next == nil, offers.replan == nil {
            offers.replan(analysed.analysis, records, moment)
        }
        guard let over = offers.offer(request.over) ?? offers.recommendation ?? offers.next ?? offers.replan else {
            throw .invalidRequest("There's no plan to choose a phase over")
        }
        return BridgeJSON.string(MacroChooserScreen(over: over, records: records, analysis: analysed.analysis, moment: moment))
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

    /// The analysis they're from (`MacroApp.analyses`), and the plan then in force.
    private var analysis: Int?
    private var running: UUID?

    /// How many times they've been worked out, for the tests: none of it is for a write to wait on.
    private(set) var workedOut = 0

    /// The offer with this id, if it's still one.
    func offer(_ id: String?) -> Offer? {
        guard let id else { return nil }
        return [recommendation, next, check, replan].compactMap { $0 }.first { $0.id.uuidString == id }
    }

    /// Has the offers be those of the last analysis, the `number`th, which is for the moment's own day and zone.
    mutating func follow(_ found: MacroAnalysis?, number: Int, _ records: MacroRecords, _ moment: MacroApp.Moment) {
        guard analysis != number else { return }
        workedOut += 1
        plans = PlanOffers(found, plan: records.plan, today: moment.today)
        let change = found?.planChange(nextPlan: plans.nextPlan)
        recommendation = held(
            recommendation, found?.recommendationIsReady == false ? .early : .recommended, plans.recommendation, moment)
        switch change {
        case .check(let plan):
            check = held(check, .check, plan, moment)
            next = nil
        case .next(let plan):
            check = nil
            next = held(next, .finished, plan, moment)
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
        workedOut += 1
        replan = held(replan, .replan, PlanOffers.replan(records.plan, analysis: found, goals: records.profile?.goals), moment)
    }

    /// `offer` if `plan` is still what it says, else a new one.
    private func held(_ offer: Offer?, _ kind: Kind, _ plan: PhasePlan?, _ moment: MacroApp.Moment) -> Offer? {
        guard let plan else { return nil }
        if let offer, offer.kind == kind, offer.isFor(moment), offer.plan.saysTheSame(as: plan) { return offer }
        return Offer(id: UUID(), kind: kind, plan: plan, day: moment.today, zone: moment.zone)
    }
}
