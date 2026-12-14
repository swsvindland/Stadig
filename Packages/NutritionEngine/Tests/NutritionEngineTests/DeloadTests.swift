import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Stadig Lift's deload week as a deload here: a cut comes up to maintenance, a lean bulk down to
/// just under it, and the phases already at maintenance hold.
@Suite("Deload weeks")
struct DeloadTests {
    let day = Day(year: 2026, month: 3, day: 2)
    let maintenance = MaintenanceEstimate(kcal: 2600, low: 2450, high: 2750, basis: .data, days: 21, formula: 2600)

    func plan(_ kind: PhaseKind, rate: Double? = nil) -> PhasePlan {
        PhasePlan(
            phases: [PlannedPhase(kind: kind, ratePerWeek: rate, weeks: 10, start: day.adding(days: -14))], headline: "",
            reasons: [], confidence: nil, arc: "")
    }

    func targets(_ plan: PhasePlan, checkIn: CheckIn? = nil, deload: Bool, on today: Day? = nil) -> DailyTargets {
        Targets.today(
            day: today ?? day, assessing: false, plan: plan, override: nil, maintenance: maintenance, checkIn: checkIn, weightKg: 85,
            restingKcal: 1_800, heightCm: 180, waistToHeight: nil, life: LifeModeEffects(), deload: deload)
    }

    @Test("a lean bulk's deload week is just under maintenance, about 0.1% of body weight a week")
    func bulkComesDown() {
        let bulk = plan(.leanBulk, rate: 0.0025)
        let loading = targets(bulk, deload: false)
        #expect(loading.mode == .phase && (loading.kcal ?? 0) > 2600)
        let deload = targets(bulk, deload: true)
        // 2,600 − 0.001 × 85 kg × 7,700 / 7 ≈ 2,506.5, to the nearest 10.
        #expect(deload.mode == .bulkDeload && deload.kcal == 2510, "\(deload)")
        #expect(deload.note.contains("gut") && deload.note.contains("the bulk resumes"))
        // Protein stays up; the calories come off carbs and fat.
        #expect((deload.protein ?? 0) >= (loading.protein ?? 0))
        #expect((deload.carbs ?? 0) < (loading.carbs ?? 0))
    }

    @Test("a cut's deload week is still a diet break at maintenance")
    func cutComesUp() {
        let deload = targets(plan(.cut, rate: -0.005), deload: true)
        #expect(deload.mode == .dietBreak && deload.kcal == 2600)
        let mini = targets(plan(.miniCut, rate: -0.015), deload: true)
        #expect(mini.mode == .dietBreak && mini.kcal == 2600)
    }

    /// A phase of `kind` ended by the decision made for the deload `week` (unless given, Saturday to
    /// Friday, running on `day`): on the Sunday nearest the week's end (`ManagedPlan.landing`), with
    /// `next` from the Monday after.
    func ending(_ kind: PhaseKind, then next: PhaseKind?, decision: PlanDecision.Outcome? = nil, week: DayRange? = nil) -> PhasePlan {
        let week = week ?? DayRange(day.adding(days: -2), day.adding(days: 4))
        let first = PlannedPhase(kind: kind, ratePerWeek: kind.typicalRate, weeks: 5, start: ManagedPlan.landing(after: week).adding(days: -35))
        let after = next.map { [PlannedPhase(kind: $0, ratePerWeek: $0.typicalRate, weeks: 5, start: first.end.adding(days: 1))] } ?? []
        return PhasePlan(
            phases: [first] + after, headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner],
            decision: decision.map { PlanDecision(deload: week, outcome: $0, cause: $0 == .finish ? .finishLine : .none, reason: "") })
    }

    let deloadLead = "Deload week, so calories go back to maintenance. A stalled scale now is water and expected"

    @Test("a cut's deload note says the cut resumes when it runs on past the week")
    func cutResumes() {
        #expect(targets(plan(.cut, rate: -0.005), deload: true).note == "\(deloadLead); the cut resumes next week.")
        #expect(targets(plan(.miniCut, rate: -0.015), deload: true).note == "\(deloadLead); the mini-cut resumes next week.")
    }

    @Test("a cut ending at its deload says what follows: a slow gain, the finish, or nothing", arguments: [PhaseKind.leanBulk, .reverseDiet])
    func cutEndsForASlowGain(next: PhaseKind) {
        let note = targets(ending(.cut, then: next, decision: .slowGain), deload: true).note
        #expect(note == "\(deloadLead); then a slow gain starts.")
        #expect(!note.contains("resumes"))
    }

    @Test("a cut ending at the finish line says maintenance follows, and why")
    func cutEndsAtTheFinish() {
        #expect(
            targets(ending(.cut, then: .maintenance, decision: .finish), deload: true).note
                == "\(deloadLead); then maintenance: you've reached your finish line.")
        // Maintenance after a cut the person chose, with no finish to speak of.
        #expect(targets(ending(.cut, then: .maintenance), deload: true).note == "\(deloadLead); then maintenance.")
    }

    @Test("a finish decided for a deload that runs on past the cut's end still says it's the finish line")
    func finishBeforeTheDeloadEnds() {
        // Wednesday to Tuesday, off the weeks: the decision ends the cut on the Sunday, the 8th, two
        // days before the deload does.
        let week = DayRange(day.adding(days: 2), day.adding(days: 8))
        let plan = ending(.cut, then: .maintenance, decision: .finish, week: week)
        #expect(plan.phases.first?.end == Day(year: 2026, month: 3, day: 8) && plan.decision?.deload.end == Day(year: 2026, month: 3, day: 10))
        #expect(targets(plan, deload: true, on: week.start).note == "\(deloadLead); then maintenance: you've reached your finish line.")
    }

    @Test("a cut ending with nothing after it says nothing about next week")
    func cutEndsTheLastPhase() {
        #expect(targets(ending(.cut, then: nil), deload: true).note == "\(deloadLead).")
    }

    @Test("a lean bulk's deload says the cut starts next week when the slow gain ends there")
    func slowGainEnds() {
        let lead = "Deload week, so calories come down to just under maintenance and your gut gets a rest. A dip on the scale is food and water"
        #expect(targets(ending(.leanBulk, then: .cut, decision: .cutAgain), deload: true).note == "\(lead); the cut starts next week.")
        #expect(targets(ending(.leanBulk, then: .miniCut, decision: .cutAgain), deload: true).note == "\(lead); the mini-cut starts next week.")
        #expect(
            targets(ending(.leanBulk, then: .maintenance, decision: .finish), deload: true).note
                == "\(lead); then maintenance: you've reached your finish line.")
        #expect(targets(plan(.leanBulk, rate: 0.0025), deload: true).note == "\(lead); the bulk resumes next week.")
    }

    @Test("a break week after a No says the cut, or mini-cut, carries on to its next decision")
    func breakWeekNote() {
        for (kind, word) in [(PhaseKind.cut, "cut"), (.miniCut, "mini-cut")] {
            var breaking = plan(kind, rate: kind.typicalRate)
            breaking.managed = true
            breaking.breakWeek = DayRange(day, day.adding(days: 6))
            let note = targets(breaking, deload: false).note
            #expect(
                note
                    == "A week at maintenance, since you said you couldn't keep going. The \(word) carries on to its next decision, then a slow gain."
            )
        }
    }

    @Test(
        "the phases already at maintenance, and a reverse diet climbing back to it, keep their numbers",
        arguments: [PhaseKind.maintenance, .recomp, .dietBreak, .reverseDiet])
    func atMaintenanceHolds(kind: PhaseKind) {
        let p = plan(kind)
        #expect(targets(p, deload: true) == targets(p, deload: false))
    }

    @Test("a bulk held under maintenance by the check-in's cap isn't raised by its deload")
    func neverMoreThanTheBulk() {
        // Maintenance learned higher than the bulk's calories have caught up with.
        let capped = CheckIn(
            day: day.adding(days: -3), expenditure: 2900, kcal: 2700, protein: 145, carbs: 380, fat: 80, status: .updated, reason: "")
        let deload = targets(plan(.leanBulk, rate: 0.0025), checkIn: capped, deload: true)
        #expect(deload.mode == .bulkDeload && deload.kcal == 2700, "\(deload)")
    }

    @Test("the deload running today comes before a later one, and one that's over is gone")
    func whichDeload() {
        let past = DayRange(day.adding(days: -20), day.adding(days: -14))
        let now = DayRange(day.adding(days: -2), day.adding(days: 4))
        let later = DayRange(day.adding(days: 40), day.adding(days: 46))
        let calendar = SystemCalendar(currentBlock: nil, deloads: [later, past, now], checkIns: [], publishedBy: .liftTrack)
        #expect(DeloadWeek.days(in: calendar, today: day) == now)
        #expect(DeloadWeek.days(in: calendar, today: day.adding(days: 5)) == later)
        #expect(DeloadWeek.days(in: calendar, today: day.adding(days: 47)) == nil)
        #expect(DeloadWeek.days(in: nil, today: day) == nil)
    }
}

/// The analysis's deload week, for Plan: the one coming with the targets it will have, or the one
/// running with today's.
@Suite("Deload weeks in the analysis")
struct DeloadAnalysisTests {
    let start = Day(year: 2026, month: 3, day: 2)
    var today: Day { start.adding(days: 35) }

    /// Full days at 2,600 kcal and 140 g protein, weighed each morning at 84 kg, with `kind` from
    /// week four, or still in the assessment.
    func state(_ kind: PhaseKind?, deload: DayRange?) -> MacroState {
        var entries: [FoodEntry] = []
        var statuses: [DayStatus] = []
        for day in DayRange(start, today.adding(days: -1)).days {
            for meal in [8.0, 12, 15, 19] {
                let date = day.date().addingTimeInterval(meal * 3600)
                entries.append(
                    FoodEntry(
                        date: date, name: "Meal", amountLabel: "1", nutrients: Nutrients(kcal: 650, protein: 35, carbs: 70, fat: 22),
                        source: .search, updatedAt: date))
            }
            statuses.append(DayStatus(day: day, state: .complete))
        }
        let weighIns = DayRange(start, today).days.map { WeighIn(date: $0.date().addingTimeInterval(7 * 3600), kg: 84) }
        let plan = kind.map {
            PhasePlan(
                phases: [PlannedPhase(kind: $0, weeks: 12, start: start.adding(days: 21))], headline: "", reasons: [],
                confidence: nil, arc: "", created: start.adding(days: 21).date())
        }
        let calendar = deload.map { SystemCalendar(currentBlock: nil, deloads: [$0], checkIns: [], publishedBy: .liftTrack) }
        return MacroState(
            profile: profile(), settings: MacroSettings(assessmentStart: start), entries: entries, weighIns: weighIns,
            dayStatus: statuses, plan: plan, calendar: calendar, today: today, now: today.date().addingTimeInterval(10 * 3600))
    }

    @Test("a deload coming in a cut: today is the cut, the week ahead is at maintenance")
    func comingInACut() throws {
        let week = DayRange(today.adding(days: 3), today.adding(days: 9))
        let a = MacroAnalyst.analyse(state(.cut, deload: week))
        #expect(a.targets.mode == .phase)
        let deload = try #require(a.deload)
        #expect(deload.days == week && deload.targets.mode == .dietBreak && deload.changesCalories)
        #expect((deload.targets.kcal ?? 0) > (a.targets.kcal ?? .infinity))
        #expect(deload.line == "Calories up to maintenance for the week")
    }

    @Test("a deload running in a lean bulk: its targets are today's, just under maintenance")
    func runningInABulk() throws {
        let a = MacroAnalyst.analyse(state(.leanBulk, deload: DayRange(today.adding(days: -2), today.adding(days: 4))))
        let deload = try #require(a.deload)
        #expect(a.targets.mode == .bulkDeload && deload.targets == a.targets)
        #expect((a.targets.kcal ?? .infinity) < a.planNumbers.kcal, "the bulk's own calories are above: \(a.planNumbers)")
        #expect(deload.line == "Just under maintenance: a rest for your gut")
    }

    @Test("in maintenance the deload is shown and changes nothing")
    func atMaintenance() throws {
        let deload = try #require(MacroAnalyst.analyse(state(.maintenance, deload: DayRange(today.adding(days: 3), today.adding(days: 9)))).deload)
        #expect(deload.targets.mode == .phase && !deload.changesCalories)
        #expect(deload.line == "Already about maintenance, so targets hold")
    }

    @Test("no deload without a plan, or with none on Stadig Lift's calendar")
    func none() {
        let week = DayRange(today.adding(days: 3), today.adding(days: 9))
        #expect(MacroAnalyst.analyse(state(nil, deload: week)).deload == nil)
        #expect(MacroAnalyst.analyse(state(.cut, deload: nil)).deload == nil)
    }
}

/// A lean bulk walked through two of Stadig Lift's blocks, six loading weeks and a deload each,
/// eating each day's targets and checking in weekly: the deload weeks come in just under
/// maintenance, the bulk carries on after each, and the weight still climbs.
@Suite("A simulated bulk through deloads")
struct SimulatedBulkDeloadTests {
    @Test func bulkThroughDeloads() throws {
        let eater = SimulatedEater(maintenance: 2600, startKg: 80, logging: 0.9)
        let planStart = eater.start.adding(days: 21)
        let plan = PhasePlan(
            phases: [PlannedPhase(kind: .leanBulk, ratePerWeek: 0.0025, weeks: 16, start: planStart)], headline: "", reasons: [],
            confidence: nil, arc: "")
        let deloads = [
            DayRange(planStart.adding(days: 42), planStart.adding(days: 48)), DayRange(planStart.adding(days: 91), planStart.adding(days: 97)),
        ]
        let calendar = SystemCalendar(currentBlock: nil, deloads: deloads, checkIns: [], publishedBy: .liftTrack)
        let estimate = MaintenanceEstimate(kcal: 2600, low: 2450, high: 2750, basis: .data, days: 21, formula: 2600)
        var checkIns = [CheckIns.start(plan, today: planStart, maintenance: 2600, weightKg: 80, referenceKg: 80, restingKcal: 1_800)]

        func targets(on day: Day) -> DailyTargets? {
            guard day >= planStart else { return nil }
            return Targets.today(
                day: day, assessing: false, plan: plan, override: nil, maintenance: estimate, checkIn: checkIns.last { $0.day <= day },
                weightKg: 80, restingKcal: 1_800, heightCm: 180, waistToHeight: nil, life: LifeModeEffects(), deload: calendar.isDeload(day))
        }
        // Re-run from the start each week (it's seeded, so the days before come out the same), so
        // what's eaten follows the check-ins made so far.
        func run(days: Int) -> SimulatedEater.Run { eater.run(days: days) { _, day in targets(on: day)?.kcal ?? 2600 } }
        for week in 1...14 {
            let day = planStart.adding(weeks: week)
            let so = run(days: eater.start.days(until: day))
            let trend = Weight.trend(so.weighIns, through: day.adding(days: -1))
            checkIns.append(
                CheckIns.review(
                    previous: checkIns.last, trend: trend, usable: usable(so), today: day, phase: plan.phase(on: day),
                    weightKg: trend.latest?.trend ?? 80, referenceKg: 80, fallbackExpenditure: 2600, restingKcal: 1_800))
        }
        let whole = run(days: eater.start.days(until: planStart.adding(weeks: 14)))

        for range in deloads {
            for day in range.days {
                let t = try #require(targets(on: day))
                let expenditure = try #require(checkIns.last { $0.day <= day }?.expenditure)
                #expect(t.mode == .bulkDeload, "\(day.iso)")
                #expect((t.kcal ?? 0) < expenditure && (t.kcal ?? 0) > expenditure - 150, "\(day.iso): \(t.kcal ?? 0) against \(expenditure)")
            }
            // The week after is the bulk again, above maintenance.
            let after = try #require(targets(on: range.end.adding(days: 1)))
            let expenditure = try #require(checkIns.last { $0.day <= range.end.adding(days: 1) }?.expenditure)
            #expect(after.mode == .phase && (after.kcal ?? 0) > expenditure, "\(after.kcal ?? 0) against \(expenditure)")
        }
        // The estimate isn't thrown by the lighter weeks.
        for checkIn in checkIns { #expect(abs(checkIn.expenditure - 2600) <= 250, "\(checkIn.day.iso): \(checkIn.expenditure)") }
        // Fourteen weeks at about 0.25% a week, two of them a little under: still well up.
        let gained = try #require(whole.trueKg[planStart.adding(weeks: 14).adding(days: -1)]) - 80
        #expect(gained > 1.5 && gained < 3.5, "\(gained) kg")
    }
}
