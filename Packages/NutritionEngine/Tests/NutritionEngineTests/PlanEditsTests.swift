import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What each change to a plan or its week's check-in saves.
@Suite("Changing a plan")
struct PlanEditsTests {
    /// A managed cut on the first day of its deload.
    let cut = ManagedDecisionTests()
    var today: Day { cut.day(28) }
    var now: Date { today.date().addingTimeInterval(11 * 3600) }
    /// On another device's clock, two hours ahead of this one's.
    var ahead: Date { now.addingTimeInterval(7_200) }
    var justAfter: Date { ahead.addingTimeInterval(0.001) }

    /// The cut as the data ended it, with strength falling: Keep cutting is offered.
    func ended() throws -> (plan: PhasePlan, input: ManagedInput) {
        let input = cut.input(strength: .regressing)
        return (try #require(ManagedPlan.update(cut.plan, input: input)), input)
    }

    /// The cut at its finish line: Change goal is offered.
    func atTheLine() throws -> PhasePlan {
        let decided = try #require(ManagedPlan.update(cut.plan, input: cut.input(checkIns: cut.weekly(through: 28, waists: [21: 82.5]), waist: 82)))
        #expect(decided.decision?.outcome == .finish)
        return decided
    }

    func stamped(_ plan: PhasePlan, _ date: Date) -> PhasePlan {
        var plan = plan
        plan.updatedAt = date
        return plan
    }

    @Test func everyEditIsLaterThanACopyStampedAhead() throws {
        #expect(PlanEdits.stamp(now, after: ahead) == justAfter)
        #expect(PlanEdits.stamp(now, after: now.addingTimeInterval(-60)) == now)
        #expect(PlanEdits.stamp(now, after: now) == now.addingTimeInterval(0.001), "a save in the same moment is still later")
        #expect(PlanEdits.stamp(now, after: nil) == now, "nothing stored")

        let (offered, input) = try ended()
        #expect(PlanEdits.keptCutting(stamped(offered, ahead), input: input, now: now)?.updatedAt == justAfter)
        #expect(PlanEdits.declinedFinish(stamped(try atTheLine(), ahead), now: now)?.updatedAt == justAfter)
        var week = cut.checkIn(28)
        week.planCheck = "Take a break."
        week.updatedAt = ahead
        #expect(PlanEdits.keptPlan([week], today: today, now: now)?.updatedAt == justAfter)
        #expect(PlanEdits.answered(cut.saidNo, [week], today: today, now: now)?.updatedAt == justAfter)
        #expect(PlanEdits.saved(cut.plan, over: stamped(cut.plan, ahead), now: now) == stamped(cut.plan, justAfter), "its stamp and nothing else")
    }

    /// The engine stamps a plan it changes with the device's clock; what's saved has the caller's.
    @Test func anEditOverAnOlderCopyIsStampedNow() throws {
        let (offered, input) = try ended()
        let kept = try #require(PlanEdits.keptCutting(stamped(offered, now.addingTimeInterval(-60)), input: input, now: now))
        #expect(kept.updatedAt == now && kept.id == offered.id && kept.created == offered.created)
    }

    @Test func keepCuttingOnlyWhileItsWeekRuns() throws {
        let (offered, input) = try ended()
        let kept = try #require(PlanEdits.keptCutting(offered, input: input, now: now))
        #expect(kept.decision?.keptCutting == true && kept.decision?.outcome == .carryOn)
        #expect(kept.phases == ManagedPlan.keepCutting(offered, input: input)?.phases)
        #expect(PlanEdits.keptCutting(offered, input: cut.input(today: 34, strength: .regressing), now: now) != nil, "to its last day")
        #expect(PlanEdits.keptCutting(offered, input: cut.input(today: 35, strength: .regressing), now: now) == nil)
        #expect(PlanEdits.keptCutting(kept, input: input, now: now) == nil, "kept already")
        #expect(PlanEdits.keptCutting(cut.plan, input: input, now: now) == nil, "nothing decided")
        #expect(PlanEdits.keptCutting(nil, input: input, now: now) == nil && PlanEdits.keptCutting(offered, input: nil, now: now) == nil)
    }

    @Test func notNowOnlyAtTheFinishLine() throws {
        let line = try atTheLine()
        var expected = stamped(line, now)
        expected.decision?.offerDeclined = true
        #expect(PlanEdits.declinedFinish(line, now: now) == expected, "the offer goes and the rest stands")
        #expect(PlanEdits.declinedFinish(try ended().plan, now: now) == nil)
        #expect(PlanEdits.declinedFinish(cut.plan, now: now) == nil && PlanEdits.declinedFinish(nil, now: now) == nil)
    }

    @Test func keepingThePlanTakesTheChangeOffTheNewestCheckIn() throws {
        var older = cut.checkIn(21)
        older.planCheck = "Last week's."
        var newest = cut.checkIn(28, answers: cut.saidNo, waist: 90)
        newest.planCheck = "Take a break."
        var expected = newest
        expected.planCheck = nil
        expected.updatedAt = now
        #expect(PlanEdits.keptPlan([older, newest], today: today, now: now) == expected, "its targets, answers and tape as they were")
        #expect(PlanEdits.keptPlan([older, expected], today: today, now: now) == nil, "last week's isn't asked about")
        #expect(PlanEdits.keptPlan([], today: today, now: now) == nil)
        // Made on Sunday and dated Monday, it's the newest already; one further off isn't.
        #expect(PlanEdits.keptPlan([older, newest], today: cut.day(27), now: now)?.id == newest.id)
        #expect(PlanEdits.keptPlan([older, newest], today: cut.day(26), now: now)?.id == older.id)
    }

    /// The change the week's check-in found has been used, midweek: it's off that check-in, and nothing else on it moves.
    @Test func aUsedPlanCheckComesOffTheWeeksCheckIn() throws {
        var older = cut.checkIn(21)
        older.planCheck = "Last week's."
        var week = cut.checkIn(28, answers: cut.saidNo, waist: 90)
        week.planCheck = "Slow the gain."
        week.updatedAt = ahead
        let wednesday = cut.day(30)
        var expected = week
        expected.planCheck = nil
        expected.updatedAt = justAfter
        #expect(PlanEdits.usedPlanCheck([older, week], today: wednesday, now: now) == expected)
        #expect(PlanEdits.usedPlanCheck([older, expected], today: wednesday, now: now) == nil, "used once")
        // On Sunday next week's is made, and it's the one the change was found by.
        var next = cut.checkIn(35)
        next.planCheck = "Slow the gain."
        #expect(PlanEdits.usedPlanCheck([older, week, next], today: cut.day(34), now: now)?.id == next.id)
        #expect(PlanEdits.usedPlanCheck([older, week, next], today: cut.day(33), now: now)?.id == week.id, "on Saturday this week's is")
    }

    /// Used on the Monday it starts, the plan's first targets have already taken the check-in's place, and the check with it.
    @Test func firstTargetsTakeThePlanCheckWithThem() throws {
        var week = cut.checkIn(28, answers: cut.saidNo)
        week.planCheck = "Take a break."
        let saves = CheckInSaves.forItsDay(cut.checkIn(28), stored: [week])
        #expect(PlanEdits.usedPlanCheck([week], today: today, now: now) != nil)
        #expect(PlanEdits.usedPlanCheck(saves.saves, today: today, now: now) == nil)
        #expect(saves.saves.first?.answers == cut.saidNo)
    }

    @Test func onSundayAnAnswerGoesOnNextWeeksCheckIn() throws {
        let last = cut.checkIn(21)
        let next = cut.checkIn(28)
        let said = WeekAnswers(hunger: .aLot)
        var expected = next
        expected.answers = said
        // The stored copy is stamped at the start of its own Monday, ahead of Sunday's clock.
        let sunday = cut.day(27).date().addingTimeInterval(18 * 3600)
        expected.updatedAt = next.updatedAt.addingTimeInterval(0.001)
        #expect(PlanEdits.answered(said, [last, next], today: cut.day(27), now: sunday) == expected)
        #expect(PlanEdits.answered(said, [last, next], today: cut.day(26), now: sunday)?.id == last.id, "on Saturday it's this week's")
        #expect(PlanEdits.answered(said, [], today: today, now: now) == nil)
        // Taking the last answer back leaves none.
        #expect(PlanEdits.answered(WeekAnswers(), [expected], today: today, now: now)?.answers == WeekAnswers())
    }

    /// Whichever of the three is still to answer keeps it on Today; what they said doesn't.
    @Test func onlyAllThreeAnswersPutTheCheckInAway() throws {
        let all = WeekAnswers(hunger: .aLot, tiredness: .wipedOut, keepGoing: .no)
        func putAway(_ answers: WeekAnswers) throws -> Day? {
            PlanEdits.putAway(answered: try #require(PlanEdits.answered(answers, [cut.checkIn(21), cut.checkIn(28)], today: cut.day(27), now: now)))
        }
        #expect(try putAway(all) == cut.day(28), "its own day, which on Sunday is the Monday it's dated")
        #expect(try putAway(WeekAnswers(hunger: .notReally, tiredness: .fine, keepGoing: .yes)) == cut.day(28))
        for missing in [
            WeekAnswers(tiredness: .fine, keepGoing: .no), WeekAnswers(hunger: .aLot, keepGoing: .no), WeekAnswers(hunger: .aLot, tiredness: .fine),
            WeekAnswers(),
        ] {
            #expect(try putAway(missing) == nil)
        }
        #expect(PlanEdits.putAway(answered: cut.checkIn(28)) == nil, "nobody was asked")
    }

    @Test func theDecisionStaysOnPlanAfterNotNow() throws {
        let line = try atTheLine()
        let decision = try #require(line.decision)
        #expect(PlanEdits.decision(of: line, today: today) == decision)
        let declined = try #require(PlanEdits.declinedFinish(line, now: now))
        #expect(PlanEdits.decision(of: declined, today: today)?.offerDeclined == true)
        #expect(PlanEdits.decision(of: declined, today: decision.deload.end) != nil, "to the week's last day")
        #expect(PlanEdits.decision(of: declined, today: decision.deload.end.adding(days: 1)) == nil)
        #expect(PlanEdits.decision(of: cut.plan, today: today) == nil && PlanEdits.decision(of: nil, today: today) == nil)
    }

    @Test func aGoalsChangeIsOnlyForThePlanItWasFoundOn() throws {
        let fixture = PlanStartTests()
        var plan = fixture.plan(from: fixture.person.cutStart)
        plan.goals = [.stronger]
        let analysis = fixture.analysis(plan: plan)
        let change = try #require(analysis.goalsChange)
        #expect(change.planned == [.stronger] && change.now == [.leaner])
        #expect(PlanEdits.goalsChange(analysis, plan: plan, nextPlan: nil) == change)
        // One started since, for the goals as they are, before its own analysis lands.
        var started = plan
        started.goals = [.leaner]
        #expect(PlanEdits.goalsChange(analysis, plan: started, nextPlan: nil) == nil)
        #expect(PlanEdits.goalsChange(analysis, plan: plan, nextPlan: started) == nil, "Plan finished offers the plan for them")
        #expect(PlanEdits.goalsChange(analysis, plan: nil, nextPlan: nil) == nil && PlanEdits.goalsChange(nil, plan: plan, nextPlan: nil) == nil)
        #expect(PlanEdits.goalsChange(fixture.analysis(), plan: nil, nextPlan: nil) == nil)
    }

    @Test func afterTheFinishLineLeanerGivesWay() {
        func after(_ goals: [OutcomeGoal]) -> [OutcomeGoal] { PlanEdits.afterFinish(profile(goals: goals)).goals }
        #expect(after([.leaner]) == [.biggerAndStronger])
        #expect(after([.fitter, .leaner, .healthier]) == [.fitter, .biggerAndStronger, .healthier], "in its place")
        #expect(after([.biggerAndStronger, .leaner]) == [.biggerAndStronger], "each goal once")
        let before = profile(goals: [.leaner])
        var expected = before
        expected.goals = [.biggerAndStronger]
        #expect(PlanEdits.afterFinish(before) == expected, "its stamp included: whoever saves it sets that")
    }
}
