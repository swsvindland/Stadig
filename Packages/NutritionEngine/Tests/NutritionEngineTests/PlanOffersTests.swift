import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What Plan offers to start: the recommendation before a plan, what follows a finished one, and
/// Replan's.
@Suite("What Plan offers")
struct PlanOffersTests {
    let fixture = PlanStartTests()
    var today: Day { fixture.today }

    /// The person's, whose one phase ended yesterday.
    var finished: PhasePlan { fixture.plan(.maintenance, from: today.adding(days: -56)) }

    @Test func aRecommendationOnlyWithoutAPlan() {
        let analysis = fixture.analysis()
        let first = PlanOffers(analysis, plan: nil, today: today)
        #expect(first.recommendation?.saysTheSame(as: analysis.recommendedPlan()) == true && first.nextPlan == nil)
        let running = PlanOffers(analysis, plan: fixture.plan(from: today), today: today)
        #expect(running == PlanOffers() && running.recommendation == nil && running.nextPlan == nil)
        #expect(PlanOffers(nil, plan: nil, today: today) == PlanOffers(), "nothing before there's an analysis")
        #expect(PlanOffers(nil, plan: finished, today: today) == PlanOffers())
    }

    @Test func whatComesNextFromTheDayAfterTheLastPhase() throws {
        let analysis = fixture.analysis()
        let end = try #require(finished.phases.last?.end)
        #expect(end == today.adding(days: -1))
        let next = PlanOffers(analysis, plan: finished, today: today)
        #expect(next.nextPlan?.saysTheSame(as: analysis.recommendedPlan()) == true && next.recommendation == nil)
        #expect(PlanOffers(analysis, plan: finished, today: end) == PlanOffers(), "still its last day")
        // By the last phase, not the first.
        var longer = finished
        longer.phases.append(PlannedPhase(kind: .leanBulk, weeks: 2, start: today))
        #expect(PlanOffers(analysis, plan: longer, today: today) == PlanOffers())
        var empty = finished
        empty.phases = []
        #expect(PlanOffers(analysis, plan: empty, today: today) == PlanOffers())
    }

    @Test func startingAPlanRulesItsOfferOut() throws {
        var offers = PlanOffers(fixture.analysis(), plan: nil, today: today)
        let recommendation = try #require(offers.recommendation)
        offers.dropRuledOut(plan: nil, today: today)
        #expect(offers.recommendation == recommendation, "nothing started yet")
        offers.dropRuledOut(plan: recommendation, today: today)
        #expect(offers == PlanOffers())

        var after = PlanOffers(fixture.analysis(), plan: finished, today: today)
        let next = try #require(after.nextPlan)
        after.dropRuledOut(plan: next, today: today)
        #expect(after == PlanOffers())
        // With the plan gone altogether, there's no finished one for anything to follow.
        var gone = PlanOffers(fixture.analysis(), plan: finished, today: today)
        gone.dropRuledOut(plan: nil, today: today)
        #expect(gone == PlanOffers(), "the recommendation comes with the analysis")
    }

    @Test func aSecondFinishedPlanKeepsTheOffer() throws {
        var offers = PlanOffers(fixture.analysis(), plan: finished, today: today)
        let next = try #require(offers.nextPlan)
        offers.dropRuledOut(plan: fixture.plan(.recomp, from: today.adding(days: -70)), today: today)
        #expect(offers.nextPlan == next)
    }

    @Test func replanWaitsForAnAnalysisOfTheGoalsAsTheyAre() throws {
        let current = fixture.plan(from: fixture.person.cutStart)
        let analysis = fixture.analysis(plan: current)
        let plan = try #require(PlanOffers.replan(current, analysis: analysis, goals: [.leaner]))
        let input = try #require(analysis.managedInput)
        #expect(plan.saysTheSame(as: ManagedPlan.replan(current, input: input)))
        #expect(plan.phases.first?.start == fixture.person.cutStart, "the cut in force carries on")
        #expect(PlanOffers.replan(nil, analysis: analysis, goals: [.leaner])?.phases.first?.start == today, "nothing to carry on")
        #expect(PlanOffers.replan(current, analysis: analysis, goals: [.biggerAndStronger]) == nil)
        #expect(PlanOffers.replan(current, analysis: analysis, goals: nil) == nil)
        #expect(PlanOffers.replan(current, analysis: nil, goals: [.leaner]) == nil)
    }

    /// At ten, and again at two with lunch eaten since: the day's own numbers move and the plan doesn't.
    @Test func twoAnalysesOfOneDaySayTheSame() throws {
        var state = fixture.person.state(today: today, strength: .onPace, checkIns: [])
        state.plan = nil
        let morning = MacroAnalyst.analyse(state)
        let noon = today.date().addingTimeInterval(12 * 3600)
        state.entries.append(
            FoodEntry(
                date: noon, name: "Lunch", amountLabel: "1", nutrients: Nutrients(kcal: 900, protein: 50, carbs: 90, fat: 35), source: .search,
                updatedAt: noon))
        state.now = today.date().addingTimeInterval(14 * 3600)
        let afternoon = MacroAnalyst.analyse(state)
        #expect(morning.todayIntake.kcal == 0 && afternoon.todayIntake.kcal == 900)

        let first = morning.recommendedPlan()
        let second = afternoon.recommendedPlan()
        #expect(first.isManaged && first.id != second.id && first != second)
        #expect(first.saysTheSame(as: second) && second.saysTheSame(as: first))
        // One the person runs has new ids for its phases too.
        let mine = PhasePlanner.recommend(try #require(morning.managedInput).planner)
        let again = PhasePlanner.recommend(try #require(afternoon.managedInput).planner)
        #expect(!mine.isManaged && mine.phases.map(\.id) != again.phases.map(\.id) && mine.saysTheSame(as: again))
        var later = first
        later.created = first.created.addingTimeInterval(3_600)
        later.updatedAt = first.updatedAt.addingTimeInterval(7_200)
        #expect(first.saysTheSame(as: later))
    }

    @Test func anotherRateDoesNot() {
        let plan = fixture.analysis().recommendedPlan()
        let changes: [(String, (inout PhasePlan) -> Void)] = [
            ("rate", { $0.phases[0].ratePerWeek -= 0.0005 }),
            ("kind", { $0.phases[0].kind = .miniCut }),
            ("length", { $0.phases[0].weeks += 1 }),
            ("end", { $0.phases[0].endedEarly = $0.phases[0].end.adding(days: -1) }),
            ("day", { $0.phases[0].start = $0.phases[0].start.adding(days: 1) }),
            ("a phase fewer", { $0.phases.removeLast() }),
            ("a phase more", { $0.phases.append($0.phases[0]) }),
            ("headline", { $0.headline += " " }),
            ("reasons", { $0.reasons.append("") }),
            ("confidence", { $0.confidence = ($0.confidence ?? "") + "." }),
            ("arc", { $0.arc += "." }),
            ("goals", { $0.goals = [.stronger] }),
            ("who runs it", { $0.managed = nil }),
            ("break week", { $0.breakWeek = $0.phases[0].range }),
            (
                "decision",
                { $0.decision = PlanDecision(deload: $0.phases[0].range, outcome: .carryOn, cause: .none, reason: "") }
            ),
        ]
        for (what, change) in changes {
            var other = plan
            change(&other)
            #expect(!plan.saysTheSame(as: other) && !other.saysTheSame(as: plan), "\(what)")
        }
    }
}
