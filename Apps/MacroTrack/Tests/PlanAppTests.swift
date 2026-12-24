import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What Plan's screens decide, through the app model: the recommendation held still while it's on
/// screen, a phase chosen over it, the finish line typed in the sheet, a mini-cut's lengths and the
/// line under Replan's headline. The rules are NutritionEngine's (`FinishLineTests`, `MiniCutTests`).
@MainActor
struct PlanAppTests {
    @Test("The recommendation is worked out once for each analysis: two reads are one plan, ids and all")
    func recommendationHeld() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let first = try #require(model.recommendation)
        #expect(model.recommendation == first)
        #expect(model.recommendation?.id == first.id && model.recommendation?.phases.map(\.id) == first.phases.map(\.id))
        #expect(model.nextPlan == nil, "no plan to have finished")

        model.start(first)
        #expect(model.plan?.id == first.id, "the plan started is the one on screen")
        #expect(model.recommendation == nil)
    }

    @Test("What follows a finished plan is held the same way")
    func nextPlanHeld() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let today = model.today
        model.start(
            PhasePlan(
                phases: [PlannedPhase(kind: .maintenance, weeks: 2, start: today.adding(days: -30))], headline: "Done", reasons: [],
                confidence: nil, arc: ""))
        let next = try #require(model.nextPlan)
        #expect(model.nextPlan == next)
        #expect(model.nextPlan?.id == next.id && model.nextPlan?.phases.map(\.id) == next.phases.map(\.id))
        #expect(model.recommendation == nil, "there's a plan")
    }

    @Test("A phase chosen over the recommendation is the person's plan, made for their goals")
    func chosenPhase() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        let recommended = try #require(model.recommendation)
        #expect(recommended.isManaged, "Leaner is among the sample person's goals")
        model.start(recommended)

        model.choose(.leanBulk, over: recommended)
        let chosen = try #require(model.plan)
        #expect(chosen.managed == nil && chosen.goals == model.profile?.goals)
        // Eight weeks from today, ended on the nearest Sunday: whole weeks rounded up, nine from a Friday to a Sunday.
        let bulkEnd = model.today.adding(days: 8 * 7 - 1).nearestSunday
        #expect(chosen.phases.map(\.kind) == [.leanBulk] && chosen.phases.first?.start == model.today)
        #expect(chosen.phases.first?.end == bulkEnd && chosen.phases.first?.end.weekday == .sunday)
        #expect(chosen.phases.first?.weeks == (model.today.days(until: bulkEnd) + 7) / 7)
        #expect(chosen.headline == "Lean bulk, your choice.")
        #expect(chosen.reasons.first?.hasPrefix("You picked this over the recommendation: ") == true)
        #expect(environment.store.all(PhasePlan.self).map(\.id) == [chosen.id], "in place of the managed plan")

        model.choose(.miniCut, over: nil)
        let miniEnd = model.today.adding(days: MiniCutChoice.standardWeeks * 7 - 1).nearestSunday
        #expect(model.plan?.phases.first?.end == miniEnd && model.plan?.phases.first?.weeks == (model.today.days(until: miniEnd) + 7) / 7)
        #expect(model.plan?.managed == nil && model.plan?.goals == model.profile?.goals)
    }

    @Test("A mini-cut by its length is built as any chosen phase is")
    func miniCutChosen() throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let recommended = try #require(model.recommendation)
        let choice = try #require(MiniCutChoice.all(today: model.today, trip: nil).first { $0.weeks == 3 })

        model.startMiniCut(choice.range, over: recommended)
        let plan = try #require(model.plan)
        let phase = try #require(plan.phases.first)
        #expect(plan.phases.count == 1 && phase.kind == .miniCut)
        // Three weeks from today, ended on the nearest Sunday: the phase covers exactly the choice's range.
        #expect(choice.range.end == model.today.adding(days: 20).nearestSunday && choice.range.end.weekday == .sunday)
        #expect(phase.start == model.today && phase.end == choice.range.end)
        #expect(phase.weeks == (choice.range.count + 6) / 7)
        let built = PhasePlan.chosen(phase, over: recommended, goals: model.profile?.goals)
        #expect(plan.headline == built.headline && plan.reasons == built.reasons && plan.arc == built.arc)
        #expect(plan.managed == nil && plan.goals == model.profile?.goals)
    }

    @Test("Two to six weeks, four chosen, each from today; until the trip first and chosen when there's one")
    func miniCutLengths() throws {
        let today = Day(year: 2026, month: 12, day: 7)
        let lengths = MiniCutChoice.all(today: today, trip: nil)
        #expect(lengths.map(\.id) == ["weeks.2", "weeks.3", "weeks.4", "weeks.5", "weeks.6"])
        #expect(lengths.map(\.label) == ["2 weeks", "3 weeks", "4 weeks", "5 weeks", "6 weeks"])
        // From a Monday, each runs its whole weeks and ends on a Sunday.
        #expect(lengths.allSatisfy { $0.range == DayRange(today, today.adding(days: $0.weeks * 7 - 1).nearestSunday) })
        #expect(lengths.allSatisfy { $0.range.end == today.adding(days: $0.weeks * 7 - 1) && $0.range.end.weekday == .sunday })
        #expect(MiniCutChoice.standard(in: lengths)?.id == "weeks.4")

        // A trip 20 days out: the mini-cut runs to the day before, three weeks rounded up.
        let trip = DayRange(today, today.adding(days: 19))
        let choices = MiniCutChoice.all(today: today, trip: trip)
        #expect(choices.map(\.id) == ["trip", "weeks.2", "weeks.3", "weeks.4", "weeks.5", "weeks.6"])
        let first = try #require(choices.first)
        #expect(first.label == "Until your trip · 3 weeks" && first.range == trip && first.isTrip)
        #expect(MiniCutChoice.standard(in: choices)?.id == "trip")
        #expect(MiniCutLength.dates(first) == "From today to \(Format.day(today.adding(days: 19))), the day before your trip.")
    }

    @Test("The default typed back in the finish line sheet stays the default, in inches too")
    func finishLineTyped() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        #expect(model.leanerFinishWaist == FinishWaist(value: 83, unit: .cm, isDefault: true))
        model.setFinishLine(typed: 83)
        #expect(model.settings.finishWaistCm == nil)
        model.setFinishLine(typed: 86)
        #expect(model.settings.finishWaistCm == 86 && model.leanerFinishWaist?.isDefault == false)

        var profile = try #require(model.profile)
        profile.units = UnitPreference(weight: .lb, length: .inch)
        model.save(profile: profile)
        // 83 cm is shown as 32.75 inches; typed back, it's 83.185 cm, which mustn't be kept as theirs.
        let shown = try #require(model.defaultFinishWaist)
        #expect(shown == FinishWaist(value: 32.75, unit: .inch, isDefault: true))
        model.setFinishLine(typed: shown.value)
        #expect(model.settings.finishWaistCm == nil && model.leanerFinishWaist?.isDefault == true)
        #expect(environment.model().settings.finishWaistCm == nil)
        model.setFinishLine(typed: 33)
        #expect(model.settings.finishWaistCm == 33 * 2.54)
        #expect(model.leanerFinishWaist == FinishWaist(value: 33, unit: .inch, isDefault: false))

        // Without Leaner among the goals, Plan has no finish line to show.
        profile.goals = [.stronger]
        model.save(profile: profile)
        #expect(model.leanerFinishWaist == nil && model.defaultFinishWaist != nil)
    }

    @Test("Replan says which goals it plans for")
    func replanLine() {
        func plan(_ goals: [OutcomeGoal]?) -> PhasePlan {
            PhasePlan(phases: [], headline: "", reasons: [], confidence: nil, arc: "", goals: goals)
        }
        #expect(plan([.biggerAndStronger]).replanLine == "For Bigger and stronger, from today.")
        #expect(plan([.leaner, .biggerAndStronger]).replanLine == "For Leaner and Bigger and stronger, from today.")
        #expect(plan([]).replanLine == "From today, before any goals are chosen.")
        #expect(plan(nil).replanLine == "From today, before any goals are chosen.")
    }
}
