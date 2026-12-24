import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What starting a plan saves: the plan alone, its first targets from today, and the settings with
/// no phase of the person's own over it.
@Suite("Starting a plan")
struct PlanStartTests {
    let person = WeeklyCheckInTests()
    /// A Wednesday, ten days into the person's cut.
    var today: Day { person.cutStart.adding(days: 9) }
    var now: Date { today.date().addingTimeInterval(11 * 3600) }

    func analysis(plan: PhasePlan? = nil, checkIns: [CheckIn] = []) -> MacroAnalysis {
        var state = person.state(today: today, strength: .onPace, checkIns: checkIns)
        state.plan = plan
        return MacroAnalyst.analyse(state)
    }

    /// A plan of one 8-week phase from `start`, last saved long ago.
    func plan(_ kind: PhaseKind = .cut, from start: Day) -> PhasePlan {
        PhasePlan(
            phases: [PlannedPhase(kind: kind, weeks: 8, start: start)], headline: "", reasons: [], confidence: nil, arc: "",
            created: person.start.date(), updatedAt: person.start.date())
    }

    @Test func aFirstPlanStartsToday() throws {
        let analysis = analysis()
        var settings = MacroSettings(onboardedAt: person.start.date(), phaseOverride: .maintenance, updatedAt: person.start.date())
        settings.checkInPutAway = person.cutStart
        let first = plan(from: today)
        let start = PlanStart.make(
            first, fromPlanCheck: false, analysis: analysis, latestWeighIn: nil, storedPlans: [], current: nil, checkIns: [], settings: settings,
            today: today, now: now)

        var stamped = first
        stamped.updatedAt = now
        #expect(start.plan == stamped)
        #expect(start.replacedPlans.isEmpty)

        let checkIn = try #require(start.checkIns.saves.first)
        #expect(start.checkIns.saves.count == 1 && start.checkIns.deletes.isEmpty)
        var expected = CheckIns.start(
            first, today: today, maintenance: analysis.maintenance.kcal, weightKg: try #require(analysis.trend.latest?.trend),
            referenceKg: analysis.referenceKg, restingKcal: analysis.restingKcal)
        expected.updatedAt = now
        #expect(checkIn == expected && checkIn.day == today)
        #expect(CheckInSaves.weekCheckInDay(start.checkIns.saves, today: today) == today)

        var chosen = settings
        chosen.phaseOverride = nil
        chosen.updatedAt = now
        #expect(start.settings == chosen, "nothing else changes: the day put away waits for the save")
    }

    /// For whoever saves a step at a time: from the settings as they are by then, not as they were when the plan was started.
    @Test func theSettingsAreSettledFromWhatTheStoreHas() {
        var settings = MacroSettings(onboardedAt: person.start.date(), phaseOverride: .maintenance, updatedAt: person.start.date())
        settings.showAllMacros = false
        let first = person.checkIn(on: today)
        let week = person.checkIn(on: person.cutStart.adding(days: 7))
        var settled = settings
        settled.phaseOverride = nil
        settled.checkInPutAway = today
        settled.updatedAt = now
        #expect(PlanStart.settled(settings, checkIns: [first, week], today: today, now: now) == settled, "in any order")
        // The store kept its own deletion of the first targets: the week's is the newest still.
        #expect(PlanStart.settled(settings, checkIns: [week], today: today, now: now).checkInPutAway == week.day)
        // Finished the week after the tap, that week's check-in hasn't been seen.
        let since = person.checkIn(on: person.cutStart.adding(days: 14))
        #expect(PlanStart.settled(settings, checkIns: [week, first, since], today: today, now: now).checkInPutAway == today)
    }

    @Test func aSecondPlanReplacesTheFirst() {
        let first = plan(from: person.cutStart)
        let second = plan(.leanBulk, from: today)
        // Saved again under its id, a plan doesn't delete itself.
        let start = PlanStart.make(
            second, fromPlanCheck: false, analysis: analysis(plan: first), latestWeighIn: nil, storedPlans: [second, first], current: first,
            checkIns: [], settings: MacroSettings(), today: today, now: now)
        #expect(start.replacedPlans == [first.id])
        #expect(start.checkIns.saves.first?.madeFor == PhaseStamp(second.phases[0]))
    }

    @Test func aPlanChecksChangeWaitsForMonday() {
        let current = plan(from: person.cutStart)
        // The same cut today, with another phase after it.
        var updated = current
        updated.id = UUID()
        updated.phases.append(PlannedPhase(kind: .reverseDiet, weeks: 4, start: current.phases[0].end.adding(days: 1)))
        let week = person.checkIn(on: person.cutStart.adding(days: 7))
        let analysis = analysis(plan: current, checkIns: [week])
        func start(_ plan: PhasePlan, fromPlanCheck: Bool) -> PlanStart {
            PlanStart.make(
                plan, fromPlanCheck: fromPlanCheck, analysis: analysis, latestWeighIn: nil, storedPlans: [current], current: current,
                checkIns: [week], settings: MacroSettings(), today: today, now: now)
        }
        let waiting = start(updated, fromPlanCheck: true)
        #expect(waiting.checkIns.saves.isEmpty && waiting.checkIns.deletes.isEmpty)
        #expect(waiting.replacedPlans == [current.id])
        #expect(CheckInSaves.weekCheckInDay([week], today: today) == week.day, "the week's check-in has been seen to")

        // The same plan chosen any other way starts today, though today's phase carries on.
        #expect(start(updated, fromPlanCheck: false).checkIns.saves.map(\.day) == [today])
        // And a plan check whose change is today's phase does too.
        #expect(start(plan(.maintenance, from: today), fromPlanCheck: true).checkIns.saves.map(\.day) == [today])
    }

    @Test func aPlanCheckChangesTodayOnlyWithAnotherPhaseToday() {
        let current = plan(from: person.cutStart)
        func changes(_ plan: PhasePlan, fromPlanCheck: Bool, current: PhasePlan?) -> Bool {
            PlanStart.changesToday(plan, fromPlanCheck: fromPlanCheck, current: current, today: today)
        }
        // The change waits for Monday: today's phase is still the one in force, whatever its rate has become.
        var check = current
        check.phases[0].ratePerWeek = -0.004
        check.phases.append(PlannedPhase(kind: .dietBreak, weeks: 2, start: current.phases[0].end.adding(days: 1)))
        #expect(!changes(check, fromPlanCheck: true, current: current))
        // Its Monday is today.
        var due = current
        due.phases = [PlannedPhase(kind: .dietBreak, weeks: 2, start: today)]
        #expect(changes(due, fromPlanCheck: true, current: current))
        // Anything else chosen starts from today, a cut carried on under its id too.
        #expect(changes(current, fromPlanCheck: false, current: current) && changes(check, fromPlanCheck: false, current: nil))
    }

    @Test func todaysCheckInKeepsItsAnswersAndGivesWay() {
        let answers = WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes)
        var old = person.checkIn(on: today)
        old.id = UUID()
        old.answers = answers
        let start = PlanStart.make(
            plan(from: today), fromPlanCheck: false, analysis: analysis(), latestWeighIn: nil, storedPlans: [], current: nil, checkIns: [old],
            settings: MacroSettings(), today: today, now: now)
        #expect(start.checkIns.deletes == [old.id])
        #expect(start.checkIns.saves.map(\.answers) == [answers])
    }

    @Test func withoutATrendTheLatestWeighInSetsTheCalories() {
        var untrended = analysis()
        untrended.trend = Weight.trend([], through: today)
        func kcal(_ weighIn: WeighIn?) -> Double? {
            PlanStart.make(
                plan(from: today), fromPlanCheck: false, analysis: untrended, latestWeighIn: weighIn, storedPlans: [], current: nil,
                checkIns: [], settings: MacroSettings(), today: today, now: now
            ).checkIns.saves.first?.kcal
        }
        func expected(_ kg: Double) -> Double {
            CheckIns.start(
                plan(from: today), today: today, maintenance: untrended.maintenance.kcal, weightKg: kg, referenceKg: untrended.referenceKg,
                restingKcal: untrended.restingKcal
            ).kcal
        }
        #expect(expected(60) != expected(80))
        #expect(kcal(WeighIn(date: now, kg: 60)) == expected(60))
        #expect(kcal(nil) == expected(80))
    }

    // MARK: The recommendation

    @Test func leanerIsAPlanMacroRuns() throws {
        // The person's goal is Leaner.
        let leaner = analysis()
        let input = try #require(leaner.managedInput)
        let recommended = leaner.recommendedPlan()
        #expect(recommended.isManaged)
        #expect(recommended.phases.map(\.kind) == ManagedPlan.recommend(input).phases.map(\.kind))

        var without = leaner
        without.managedInput = nil
        #expect(without.recommendedPlan().phases.map(\.kind) == PhasePlanner.recommend(leaner.plannerInput).phases.map(\.kind))
    }
}
