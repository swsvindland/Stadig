import Foundation
import SystemCore

/// "Up next": the few things waiting for the person on Today, in a fixed order of importance. The
/// app model feeds it what the analysis found; this only chooses and orders.
public enum UpNext {
    public static let limit = 2
    /// How long before a planned meal's time it's offered.
    public static let mealLead: TimeInterval = 3600

    /// One of the meal plan's meals today, as Up next needs it.
    public struct PlanMeal: Hashable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var time: Date
        public var nutrients: Nutrients
        public var logged: Bool

        public init(id: String, name: String, time: Date, nutrients: Nutrients, logged: Bool) {
            self.id = id
            self.name = name
            self.time = time
            self.nutrients = nutrients
            self.logged = logged
        }
    }

    public enum Item: Hashable, Sendable, Identifiable {
        case overLimit(NutrientReading)
        /// This device has Apple Health and has never been asked to use it.
        case connectHealth
        case planCheck(PhasePlan)
        /// What a managed plan's deload week decided (`MacroAnalysis.decision`).
        case decision(PlanDecision)
        /// The goals the plan was made for, no longer the person's (`MacroAnalysis.goalsChange`).
        case goalsChanged(GoalsChange)
        case catchUp(MacroAction)
        /// `.planReady` or `.reviewPlan`.
        case plan(MacroAction)
        case planMeal(PlanMeal)
        case whatFits(WhatFits.Option)
        case checkIn(CheckIn, previous: CheckIn?)
        case protein(MacroAction)

        /// The case name joined to its payload's id, steady across recomputes.
        public var id: String {
            switch self {
            case .overLimit(let reading): "overLimit.\(reading.id)"
            case .connectHealth: "connectHealth"
            case .planCheck(let plan): "planCheck.\(plan.id)"
            // A decision for one week, whatever answers given in it change it to.
            case .decision(let decision): "decision.\(decision.deload.start.iso)"
            case .goalsChanged(let change): "goalsChanged.\(change.now.map(\.rawValue).joined(separator: ","))"
            case .catchUp(let action): "catchUp.\(action.id)"
            case .plan(let action): "plan.\(action.id)"
            case .planMeal(let meal): "planMeal.\(meal.id)"
            case .whatFits(let option): "whatFits.\(option.id)"
            case .checkIn(let checkIn, _): "checkIn.\(checkIn.id)"
            case .protein(let action): "protein.\(action.id)"
            }
        }
    }

    /// The first `limit` things waiting, most important first. The rest of the analysis's actions
    /// (weigh-ins, whooshes, fast water) aren't asked of the person here. Of the plan's meals the
    /// one in question is the latest whose window has started (`mealLead` before its time), logged
    /// or not, and it's offered only while unlogged: an earlier meal isn't "next" once a later
    /// one is due, so a skipped lunch isn't offered after dinner has been eaten.
    ///
    /// Connecting Apple Health (`connectHealth`) comes before all but a nutrient over its safe limit:
    /// it's asked once on a device and answered with one tap, where the rest come round again, and
    /// under them it could go unseen for weeks while nothing reaches Health.
    ///
    /// While the check-in asks how the week felt (`asksHowItFelt`, a cut in force) and its three
    /// questions aren't all answered, it keeps the last place rather than going under what's above
    /// it: on a deload's Monday the decision is there too, and the answers given that week can
    /// still change it.
    ///
    /// `offers` says which of them this app can act on. The rest are left out before the limit, not after it, where two it can't
    /// act on would leave nothing.
    public static func items(
        overLimit: [NutrientReading], connectHealth: Bool = false, weekCheckIn: WeekCheckIn?, decision: PlanDecision? = nil,
        goalsChange: GoalsChange? = nil,
        asksHowItFelt: Bool = false, actions: [MacroAction], planMeals: [PlanMeal], whatFits: [WhatFits.Option], now: Date,
        offers: (Item) -> Bool = { _ in true }
    ) -> [Item] {
        var items: [Item] = []
        if let reading = overLimit.first { items.append(.overLimit(reading)) }
        if connectHealth { items.append(.connectHealth) }
        if case .planCheck(let plan) = weekCheckIn { items.append(.planCheck(plan)) }
        if let decision { items.append(.decision(decision)) }
        if let goalsChange { items.append(.goalsChanged(goalsChange)) }
        if let action = actions.first(where: { $0.kind == .logYesterday }) { items.append(.catchUp(action)) }
        if let action = actions.first(where: { $0.kind == .planReady || $0.kind == .reviewPlan }) { items.append(.plan(action)) }
        if let meal = planMeals.filter({ $0.time.addingTimeInterval(-mealLead) <= now }).max(by: { $0.time < $1.time }), !meal.logged {
            items.append(.planMeal(meal))
        }
        if let option = whatFits.first { items.append(.whatFits(option)) }
        if case .targets(let checkIn, let previous) = weekCheckIn { items.append(.checkIn(checkIn, previous: previous)) }
        if let action = actions.first(where: { $0.kind == .protein }) { items.append(.protein(action)) }
        items = items.filter(offers)
        if asksHowItFelt, case .targets(let checkIn, let previous) = weekCheckIn, checkIn.answers?.complete != true {
            let questions = Item.checkIn(checkIn, previous: previous)
            if offers(questions), !items.prefix(limit).contains(questions) { return Array(items.prefix(limit - 1)) + [questions] }
        }
        return Array(items.prefix(limit))
    }
}
