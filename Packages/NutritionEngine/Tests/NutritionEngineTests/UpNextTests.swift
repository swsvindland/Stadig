import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Today's "Up next": at most two things waiting, in a fixed order of importance.
@Suite("Up next")
struct UpNextTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()

    let today = Day(year: 2026, month: 11, day: 11)

    func at(_ hour: Int, _ minute: Int = 0) -> Date { today.at(hour: hour, minute: minute, calendar: Self.calendar) }

    var reading: NutrientReading {
        NutrientReading(
            nutrient: NutrientInfo(key: "sodium", label: "Sodium", unit: .mg, goal: .atMost, watched: true, why: ""), daily: 3_200, measured: 3_200,
            coverage: 1, target: 2_300, status: .high, sources: [])
    }

    // Stored, so each use is the same plan (it has an id of its own).
    let plan = PhasePlan(
        phases: [PlannedPhase(kind: .cut, weeks: 8, start: Day(year: 2026, month: 11, day: 11))], headline: "Hold the cut", reasons: [],
        confidence: nil,
        arc: "")

    var checkIn: CheckIn {
        CheckIn(
            id: CheckIn.id(for: today), day: today, expenditure: 2_600, kcal: 2_150, protein: 170, carbs: 220, fat: 70, status: .updated,
            reason: "Maintenance holding at about 2,600 kcal.", updatedAt: today.date())
    }

    func action(_ kind: MacroAction.Kind) -> MacroAction {
        MacroAction(id: "action-\(kind.rawValue)", kind: kind, title: "", detail: "", action: "", priority: 0)
    }

    func meal(_ id: String, hour: Int, minute: Int = 0, logged: Bool = false) -> UpNext.PlanMeal {
        UpNext.PlanMeal(id: id, name: id, time: at(hour, minute), nutrients: Nutrients(kcal: 600, protein: 40, carbs: 60, fat: 20), logged: logged)
    }

    func option(_ name: String) -> WhatFits.Option {
        let food = FoodEntry(
            date: at(20), day: today, name: name, foodID: "usda:\(name.lowercased())", amountLabel: "1 serving",
            nutrients: Nutrients(kcal: 300, protein: 30, carbs: 30, fat: 8), source: .search, updatedAt: at(20))
        return WhatFits.Option(items: [food], nutrients: food.nutrients, leaves: 20, onTarget: true)
    }

    func items(
        overLimit: [NutrientReading] = [], connectHealth: Bool = false, weekCheckIn: WeekCheckIn? = nil, decision: PlanDecision? = nil,
        goalsChange: GoalsChange? = nil,
        asksHowItFelt: Bool = false, actions: [MacroAction] = [], planMeals: [UpNext.PlanMeal] = [], whatFits: [WhatFits.Option] = [],
        now: Date? = nil, offers: (UpNext.Item) -> Bool = { _ in true }
    ) -> [UpNext.Item] {
        UpNext.items(
            overLimit: overLimit, connectHealth: connectHealth, weekCheckIn: weekCheckIn, decision: decision, goalsChange: goalsChange,
            asksHowItFelt: asksHowItFelt, actions: actions, planMeals: planMeals, whatFits: whatFits, now: now ?? at(18),
            offers: offers)
    }

    /// An app that can't act on a kind yet leaves it out, and what's under it moves up: not a list cut to two and then emptied.
    @Test("what the app can't act on is left out before the limit of two")
    func theFilterComesBeforeTheLimit() {
        let change = GoalsChange(planned: [.leaner], now: [.stronger], text: "Planned for Leaner; your goals are now Stronger.")
        let protein = action(.protein)
        func offered(_ offers: (UpNext.Item) -> Bool) -> [UpNext.Item] {
            items(weekCheckIn: .planCheck(plan), goalsChange: change, actions: [protein], offers: offers)
        }
        #expect(offered { _ in true } == [.planCheck(plan), .goalsChanged(change)])
        #expect(offered { if case .protein = $0 { true } else { false } } == [.protein(protein)])
        #expect(offered { if case .goalsChanged = $0 { false } else { true } } == [.planCheck(plan), .protein(protein)])
        #expect(offered { _ in false }.isEmpty)
    }

    @Test("the check-in's questions keep the last place only where they're offered")
    func theQuestionsAreFilteredToo() {
        let asked = UpNext.Item.checkIn(checkIn, previous: nil)
        let yesterday = action(.logYesterday)
        let ready = action(.planReady)
        func offered(_ offers: (UpNext.Item) -> Bool) -> [UpNext.Item] {
            items(weekCheckIn: .targets(checkIn, previous: nil), asksHowItFelt: true, actions: [yesterday, ready], offers: offers)
        }
        #expect(offered { _ in true } == [.catchUp(yesterday), asked])
        #expect(offered { $0 != asked } == [.catchUp(yesterday), .plan(ready)])
        #expect(offered { $0 != .catchUp(yesterday) } == [.plan(ready), asked])
    }

    @Test("at most two, most important first")
    func atMostTwoInTheirOrder() {
        let everything = items(
            overLimit: [reading], weekCheckIn: .planCheck(plan),
            actions: [action(.protein), action(.planReady), action(.logYesterday)], planMeals: [meal("dinner", hour: 18, minute: 30)],
            whatFits: [option("Chicken")])
        #expect(everything.map(\.id) == [UpNext.Item.overLimit(reading).id, UpNext.Item.planCheck(plan).id])

        let rest = items(
            actions: [action(.protein), action(.planReady), action(.logYesterday)], planMeals: [meal("dinner", hour: 18, minute: 30)],
            whatFits: [option("Chicken")])
        #expect(rest == [.catchUp(action(.logYesterday)), .plan(action(.planReady))])
    }

    @Test("connecting Health comes before all but a nutrient over its limit")
    func connectingHealth() {
        #expect(items(connectHealth: true) == [.connectHealth])
        let behind = items(connectHealth: true, weekCheckIn: .planCheck(plan), actions: [action(.logYesterday)])
        #expect(behind == [.connectHealth, .planCheck(plan)])
        #expect(items(overLimit: [reading], connectHealth: true, weekCheckIn: .planCheck(plan)) == [.overLimit(reading), .connectHealth])
        // A check-in with questions to answer keeps its place beside it.
        let asking = items(
            connectHealth: true, weekCheckIn: .targets(checkIn, previous: nil), asksHowItFelt: true, actions: [action(.logYesterday)])
        #expect(asking == [.connectHealth, .checkIn(checkIn, previous: nil)])
    }

    @Test("Up next puts the decision and the goals row after a plan check")
    func upNextOrder() {
        let decision = PlanDecision(
            deload: DayRange(today, today.adding(days: 6)), outcome: .slowGain, cause: .keepGoing,
            reason: "After this deload: 5 weeks of slow gain, then back to cutting. You said you couldn't keep going.")
        let change = GoalsChange(planned: [.leaner], now: [.stronger], text: "Planned for Leaner; your goals are now Stronger.")
        let yesterday = action(.logYesterday)
        #expect(items(weekCheckIn: .planCheck(plan), decision: decision, goalsChange: change) == [.planCheck(plan), .decision(decision)])
        #expect(items(decision: decision, goalsChange: change, actions: [yesterday]) == [.decision(decision), .goalsChanged(change)])
        #expect(items(weekCheckIn: .planCheck(plan), goalsChange: change, actions: [yesterday]) == [.planCheck(plan), .goalsChanged(change)])
        #expect(items(overLimit: [reading], decision: decision) == [.overLimit(reading), .decision(decision)])
        #expect(items(goalsChange: change, actions: [yesterday]) == [.goalsChanged(change), .catchUp(yesterday)])
        // Steady across recomputes, and apart from each other.
        #expect(UpNext.Item.decision(decision).id == "decision.\(today.iso)")
        #expect(UpNext.Item.goalsChanged(change).id != UpNext.Item.decision(decision).id)
    }

    @Test("The week's questions keep a place on Today until they're answered")
    func theQuestionsKeepAPlace() {
        let decision = PlanDecision(
            deload: DayRange(today, today.adding(days: 6)), outcome: .carryOn, cause: .none, reason: "After this deload: another block of cutting.")
        let week = WeekCheckIn.targets(checkIn, previous: nil)
        let asked = UpNext.Item.checkIn(checkIn, previous: nil)
        let yesterday = action(.logYesterday)
        // A deload's Monday: the decision first, the questions under it, rather than Catch up.
        #expect(items(weekCheckIn: week, decision: decision, asksHowItFelt: true, actions: [yesterday]) == [.decision(decision), asked])
        // Under a nutrient over its limit too, in the decision's place.
        #expect(items(overLimit: [reading], weekCheckIn: week, decision: decision, asksHowItFelt: true) == [.overLimit(reading), asked])
        // Already among the first two, it stays where it is.
        let first = option("Chicken")
        #expect(items(weekCheckIn: week, asksHowItFelt: true, whatFits: [first]) == [.whatFits(first), asked])
        // Two of three answered still asks for the third.
        var some = checkIn
        some.answers = WeekAnswers(hunger: .some, tiredness: .fine)
        #expect(
            items(weekCheckIn: .targets(some, previous: nil), decision: decision, asksHowItFelt: true, actions: [yesterday])
                == [.decision(decision), .checkIn(some, previous: nil)])

        // Not asked (no cut in force), or all three answered: the usual order.
        #expect(items(weekCheckIn: week, decision: decision, actions: [yesterday]) == [.decision(decision), .catchUp(yesterday)])
        var answered = checkIn
        answered.answers = WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes)
        #expect(
            items(weekCheckIn: .targets(answered, previous: nil), decision: decision, asksHowItFelt: true, actions: [yesterday])
                == [.decision(decision), .catchUp(yesterday)])
    }

    @Test("a planned meal is offered from an hour before its time, until it's logged")
    func aPlannedMealFromAnHourBefore() {
        let dinner = meal("dinner", hour: 18, minute: 30)
        #expect(items(planMeals: [dinner], now: at(17, 29)).isEmpty)
        #expect(items(planMeals: [dinner], now: at(17, 30)) == [.planMeal(dinner)])
        #expect(items(planMeals: [meal("dinner", hour: 18, minute: 30, logged: true)], now: at(17, 30)).isEmpty)
    }

    @Test("with two meals due, the later one")
    func theLatestPlannedMealThatsDue() {
        let lunch = meal("lunch", hour: 12, minute: 30)
        let dinner = meal("dinner", hour: 18, minute: 30)
        #expect(items(planMeals: [lunch, dinner], now: at(18)) == [.planMeal(dinner)])
        #expect(items(planMeals: [dinner, lunch], now: at(18)) == [.planMeal(dinner)])
    }

    @Test("an earlier meal isn't offered once a later one's window has started")
    func anEarlierMealIsntOfferedOnceALaterOnesDue() {
        let lunch = meal("lunch", hour: 12, minute: 30)
        let dinner = meal("dinner", hour: 18, minute: 30, logged: true)
        #expect(items(planMeals: [lunch, dinner], now: at(21)).isEmpty)
        #expect(items(planMeals: [lunch, dinner], now: at(15)) == [.planMeal(lunch)])
    }

    @Test("tonight's options come before the check-in's note")
    func tonightBeforeTheCheckInsNote() {
        let first = option("Chicken")
        let result = items(weekCheckIn: .targets(checkIn, previous: nil), whatFits: [first, option("Yogurt")])
        #expect(result == [.whatFits(first), .checkIn(checkIn, previous: nil)])
    }

    @Test("weigh-ins, whooshes and fast water aren't things to do")
    func theRestOfTheAnalysisIsntAsked() {
        let rest = [action(.weighIn), action(.weighInSoon), action(.whoosh), action(.fastWater)]
        #expect(items(actions: rest).isEmpty)
    }
}
