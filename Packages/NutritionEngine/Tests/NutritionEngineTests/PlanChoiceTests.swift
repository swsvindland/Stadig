import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What the person can choose in place of the recommendation, and what the plan says of it.
@Suite("Choosing a phase")
struct PlanChoiceTests {
    let monday = Day(year: 2026, month: 12, day: 7)
    var thursday: Day { monday.adding(days: 3) }

    func recommended(_ headline: String) -> PhasePlan {
        PhasePlan(phases: [], headline: headline, reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
    }

    @Test func aChosenPhaseIsThePersonsPlanMadeForTheirGoals() {
        let phase = PlannedPhase(kind: .cut, weeks: 8, start: monday)
        let plan = PhasePlan.chosen(phase, over: recommended("Bulk."), goals: [.stronger, .leaner])
        #expect(plan.managed == nil && !plan.isManaged, "theirs to run, whatever it was chosen over")
        #expect(plan.goals == [.stronger, .leaner] && plan.phases == [phase])
        #expect(plan.headline == "Cut, your choice." && plan.confidence == nil)
        #expect(plan.arc == "Revisited when the phase ends or the data says to.")
        #expect(plan.reasons.last == "Targets still adapt each week from your logs and weigh-ins.")
        #expect(PhasePlan.chosen(phase, over: nil, goals: nil).goals == nil)
    }

    @Test func aReverseDietRunsSixWeeksAndTheOthersEight() {
        for kind in PhaseKind.allCases {
            let weeks = kind == .reverseDiet ? 6 : kind == .miniCut ? MiniCutChoice.standardWeeks : 8
            let whole = PhasePlan.chosen(kind, over: nil, goals: nil, today: monday)
            #expect(whole.phases.map(\.kind) == [kind] && whole.phases.map(\.weeks) == [weeks], "\(kind)")
            #expect(whole.phases.first?.range == DayRange(monday, monday.adding(days: weeks * 7 - 1)), "\(kind)")
            // From midweek it ends on the nearest Sunday.
            let midweek = PhasePlan.chosen(kind, over: nil, goals: nil, today: thursday).phases.first
            #expect(midweek?.start == thursday && midweek?.end == thursday.adding(days: weeks * 7 - 1).nearestSunday, "\(kind)")
            #expect(midweek?.ratePerWeek == kind.typicalRate, "\(kind)")
        }
        #expect(MiniCutChoice.standardWeeks == 4)
    }

    @Test func theReasonQuotesTheRecommendationAndKeepsItsNames() {
        func reasons(_ headline: String?, from day: Day) -> [String] {
            PhasePlan.chosen(.leanBulk, over: headline.map(recommended), goals: nil, today: day).reasons
        }
        let adapts = "Targets still adapt each week from your logs and weigh-ins."
        #expect(
            reasons("A cut, then maintenance while Stadig Lift deloads.", from: monday) == [
                "You picked this over the recommendation: a cut, then maintenance while Stadig Lift deloads.", adapts,
            ])
        #expect(reasons("A cut", from: monday).first == "You picked this over the recommendation: a cut.", "one full stop, there or not")
        #expect(reasons(nil, from: monday) == ["You picked this over the recommendation.", adapts])
        // From midweek, why it isn't whole weeks comes between them.
        let midweek = reasons(nil, from: thursday)
        #expect(midweek.count == 3 && midweek.last == adapts)
        #expect(midweek[1] == "This lean bulk runs to Sunday, January 31, so the next phase starts on a Monday.")
    }

    @Test func everyPhaseButADietBreakCanBeChosen() {
        var over = recommended("Cut for 8 weeks.")
        over.phases = [
            PlannedPhase(kind: .leanBulk, weeks: 8, start: monday), PlannedPhase(kind: .cut, weeks: 8, start: monday.adding(days: 56)),
        ]
        let choices = PhaseChoice.all(over: over)
        #expect(choices.map(\.kind) == [.cut, .miniCut, .maintenance, .reverseDiet, .recomp, .leanBulk], "in PhaseKind's order")
        #expect(choices.filter(\.isRecommended).map(\.kind) == [.leanBulk], "the first phase's, not a later one's")
        over.phases = []
        #expect(PhaseChoice.all(over: over).allSatisfy { !$0.isRecommended } && PhaseChoice.all(over: over).count == 6)
    }

    @Test func onlyAMiniCutAsksForItsLength() {
        #expect(PhaseChoice.all(over: recommended("Cut for 8 weeks.")).filter(\.asksLength).map(\.kind) == [.miniCut])
    }

    @Test func theTripComesFirstAndIsChosen() {
        let trip = DayRange(monday, monday.adding(days: 19))
        let choices = MiniCutChoice.all(today: monday, trip: trip)
        #expect(choices.map(\.id) == ["trip", "weeks.2", "weeks.3", "weeks.4", "weeks.5", "weeks.6"])
        #expect(choices[0].label == "Until your trip · 3 weeks" && choices[0].weeks == 3 && choices[0].range == trip)
        #expect(choices.map(\.isTrip) == [true, false, false, false, false, false])
        #expect(MiniCutChoice.standard(in: choices) == choices[0])
        // Even one as long as the weeks usually chosen.
        let four = MiniCutChoice.all(today: monday, trip: DayRange(monday, monday.adding(days: 27)))
        #expect(MiniCutChoice.standard(in: Array(four.reversed()))?.id == MiniCutChoice.tripID, "wherever it is in the list")
    }

    @Test func withoutATripFourWeeksAreChosen() {
        let choices = MiniCutChoice.all(today: monday, trip: nil)
        #expect(choices.map(\.label) == ["2 weeks", "3 weeks", "4 weeks", "5 weeks", "6 weeks"])
        #expect(MiniCutChoice.standard(in: choices)?.id == "weeks.4")
        #expect(MiniCutChoice.standard(in: []) == nil)
    }

    @Test func everyLengthEndsOnASundayButTheTrips() {
        for offset in 0..<7 {
            let today = monday.adding(days: offset)
            let trip = DayRange(today, monday.adding(days: 22))
            for choice in MiniCutChoice.all(today: today, trip: trip) {
                #expect(choice.range.start == today)
                if choice.isTrip {
                    #expect(choice.range == trip && choice.range.end.weekday == .tuesday)
                } else {
                    #expect(choice.range.end == today.adding(days: choice.weeks * 7 - 1).nearestSunday, "\(choice.id) from \(today)")
                    #expect(choice.range.end.weekday == .sunday)
                }
            }
        }
    }

    @Test func replanSaysWhichGoals() {
        func line(_ goals: [OutcomeGoal]?) -> String {
            PhasePlan(phases: [], headline: "", reasons: [], confidence: nil, arc: "", goals: goals).replanLine
        }
        #expect(line([.leaner, .biggerAndStronger]) == "For Leaner and Bigger and stronger, from today.")
        #expect(line([.stronger]) == "For Stronger, from today.")
        #expect(line([]) == "From today, before any goals are chosen.")
        #expect(line(nil) == "From today, before any goals are chosen.")
    }

    @Test func aDecisionOffersKeepCuttingAChangeOfGoalOrALook() {
        func offer(_ outcome: PlanDecision.Outcome, _ cause: PlanDecision.Cause, kept: Bool = false, declined: Bool? = nil) -> DecisionOffer {
            DecisionOffer(
                PlanDecision(
                    deload: DayRange(monday, monday.adding(days: 6)), outcome: outcome, cause: cause, reason: "", keptCutting: kept,
                    offerDeclined: declined))
        }
        #expect(offer(.slowGain, .strength) == .keepCutting)
        #expect(offer(.carryOn, .strength, kept: true) == .seePlan)
        #expect(offer(.slowGain, .hunger) == .seePlan, "what they said isn't overruled")
        #expect(offer(.finish, .finishLine) == .changeGoal && offer(.finish, .finishLine, declined: false) == .changeGoal)
        #expect(offer(.finish, .finishLine, declined: true) == .seePlan)
    }
}
