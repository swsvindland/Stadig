import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The weekly analysis running a managed plan: Monday's check-in paced by the waist and keeping the
/// tape, the deload's decision shown while it runs, the week's questions, and the goals the plan was
/// made for against the person's now.
@Suite("The analysis runs the managed plan")
struct ManagedAnalysisTests {
    /// A Monday; the cut starts three weeks on, also a Monday.
    let start = Day(year: 2026, month: 3, day: 2)
    var cutStart: Day { start.adding(days: 21) }
    /// The Saturday Stadig Lift's latest tape was taken.
    var tapeDay: Day { cutStart.adding(days: 12) }

    /// A managed plan of one 12-week phase from `cutStart`, made for `goals`.
    func managed(_ kind: PhaseKind = .cut, rate: Double = -0.005, goals: [OutcomeGoal]? = [.leaner], decision: PlanDecision? = nil) -> PhasePlan {
        PhasePlan(
            phases: [PlannedPhase(id: PlannedPhase.stableID(start: cutStart), kind: kind, ratePerWeek: rate, weeks: 12, start: cutStart)],
            headline: "", reasons: [], confidence: nil, arc: "", created: cutStart.date(), updatedAt: cutStart.date(), managed: true,
            goals: goals, decision: decision)
    }

    /// The plan's check-in: 2,150 kcal on a maintenance of 2,600.
    func checkIn(on day: Day, answers: WeekAnswers? = nil) -> CheckIn {
        CheckIn(
            id: CheckIn.id(for: day), day: day, expenditure: 2_600, kcal: 2_150, protein: 170, carbs: 220, fat: 70, status: .updated,
            reason: "Maintenance holding at about 2,600 kcal.", answers: answers, updatedAt: day.date())
    }

    /// The person's own targets at maintenance, with the plan's 2,150 kcal carried under them.
    func own(on day: Day, answers: WeekAnswers? = nil) -> CheckIn {
        CheckIn(
            id: CheckIn.id(for: day), day: day, expenditure: 2_600, kcal: 2_600, protein: 170, carbs: 330, fat: 80, status: .manual,
            reason: "Set by you.", plan: MacroTargets(kcal: 2_150, protein: 170, carbs: 220, fat: 70), answers: answers,
            updatedAt: day.date())
    }

    /// The cut's Monday check-ins before `day`.
    func weekly(before day: Day) -> [CheckIn] {
        stride(from: 0, to: cutStart.days(until: day), by: 7).map { checkIn(on: cutStart.adding(days: $0)) }
    }

    /// `WeeklyCheckInTests`' person: full days at 2,600 kcal through yesterday, weighed each morning
    /// at 84 kg, 180 cm. Stadig Lift says strength is `strength` and has a `waist` tape from
    /// `tapeDay`, and a `deload` on its calendar.
    func state(
        today: Day, strength: Trajectory = .onPace, checkIns: [CheckIn], plan: PhasePlan?, goals: [OutcomeGoal] = [.leaner],
        waist: Double? = 92, deload: DayRange? = nil
    ) -> MacroState {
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
        let lift = AppSummary(
            app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: strength)],
            measurements: waist.map { BodyMeasurements(day: tapeDay, waistCm: $0) })
        let calendar = deload.map { SystemCalendar(currentBlock: nil, deloads: [$0], checkIns: [], updated: start.date(), publishedBy: .liftTrack) }
        return MacroState(
            profile: profile(goals: goals), settings: MacroSettings(assessmentStart: start), entries: entries, weighIns: weighIns,
            dayStatus: statuses, plan: plan, calendar: calendar, lift: lift, checkIns: checkIns, today: today,
            now: today.date().addingTimeInterval(10 * 3600))
    }

    @Test("Monday's check-in in a managed cut keeps the tape and steps toward the waist's pace")
    func checkInPace() throws {
        let monday = cutStart.adding(days: 14)
        let a = MacroAnalyst.analyse(state(today: monday, checkIns: weekly(before: monday), plan: managed()))
        let due = try #require(a.dueCheckIn)
        #expect(due.waist == TapeReading(cm: 92, day: tapeDay))
        // 9 cm over a finish line of 83 cm at 180 cm is half of "far": 0.75% a week.
        #expect(a.finishLine == FinishLine(measure: .waist(cm: 83), isDefault: true, toGo: 9, stale: false))
        let update = try #require(a.managedUpdate)
        #expect(update.phases.first?.ratePerWeek == -0.0075)
        #expect(update.id == a.plan?.id)
        // The calories head for 0.75% (1,910 kcal) a step at a time, from last week's 2,150.
        #expect(due.kcal == 2_000)
        let delivered = try #require(a.deliveredRate)
        #expect(abs(delivered - (2_000 - 2_600) * 7 / Energy.kcalPerKg / 84) < 1e-12)
        // The tape's own day goes with it, so a check-in carrying it isn't counted as a second reading.
        let input = try #require(a.managedInput)
        #expect(input.waistDay == tapeDay && input.planner.waistCm == 92)
        #expect(input.checkIns.last == due)
    }

    @Test("Strength falling in a managed cut waits for the deload")
    func noPlanCheck() throws {
        let monday = cutStart.adding(days: 14)
        let before = weekly(before: monday)
        let a = MacroAnalyst.analyse(state(today: monday, strength: .regressing, checkIns: before, plan: managed()))
        let due = try #require(a.dueCheckIn)
        #expect(due.planCheck == nil && a.planCheck == nil)
        #expect(a.weekCheckIn == .targets(due, previous: before.last))
        #expect(a.managedUpdate?.decision == nil && a.decision == nil)
    }

    @Test("The deload shows what comes after it, and not once it's over")
    func decisionShown() throws {
        let monday = cutStart.adding(days: 28)
        let deload = DayRange(monday, monday.adding(days: 6))
        let before = weekly(before: monday)
        let first = MacroAnalyst.analyse(state(today: monday, checkIns: before, plan: managed(), deload: deload))
        let decided = try #require(first.managedUpdate)
        let decision = try #require(first.decision)
        #expect(decision == decided.decision && decision.deload == deload)
        #expect(decision.outcome == .carryOn && decision.reason == "After this deload: another block of cutting.")
        // Saved with the day's check-in, as the app does: decided once, and shown through the week.
        let saved = before + [try #require(first.dueCheckIn)]
        let sunday = MacroAnalyst.analyse(state(today: deload.end, checkIns: saved, plan: decided, deload: deload))
        #expect(sunday.managedUpdate == nil && sunday.decision == decision)
        let after = MacroAnalyst.analyse(state(today: deload.end.adding(days: 1), checkIns: saved, plan: decided, deload: deload))
        #expect(after.decision == nil)
    }

    @Test("The finish stays on offer past its week, until it's declined or Leaner leaves the goals")
    func finishOffer() {
        let week = DayRange(cutStart.adding(days: 28), cutStart.adding(days: 34))
        let finish = PlanDecision(
            deload: week, outcome: .finish, cause: .finishLine, reason: "After this deload: 10 weeks of maintenance. You've reached your finish line."
        )
        let later = cutStart.adding(days: 50)
        func decision(_ made: PlanDecision, _ kind: PhaseKind = .maintenance, goals: [OutcomeGoal] = [.leaner]) -> PlanDecision? {
            MacroAnalyst.analyse(
                state(today: later, checkIns: weekly(before: later), plan: managed(kind, rate: 0, decision: made), goals: goals)
            ).decision
        }
        #expect(decision(finish) == finish)
        var declined = finish
        declined.offerDeclined = true
        #expect(decision(declined) == nil)
        #expect(decision(finish, goals: [.biggerAndStronger]) == nil)
        // Any other decision is said only in its week.
        var carryOn = finish
        carryOn.outcome = .carryOn
        #expect(decision(carryOn, .cut) == nil)
    }

    @Test("The questions are asked in a cut, not in a bulk")
    func asks() {
        let monday = cutStart.adding(days: 14)
        func analysed(_ plan: PhasePlan?, on day: Day? = nil) -> MacroAnalysis {
            let today = day ?? monday
            return MacroAnalyst.analyse(state(today: today, checkIns: weekly(before: today), plan: plan))
        }
        #expect(analysed(managed()).asksHowItFelt)
        #expect(analysed(managed(.miniCut, rate: -0.015)).asksHowItFelt)
        let bulk = analysed(managed(.leanBulk, rate: 0.0025))
        #expect(!bulk.asksHowItFelt && bulk.deliveredRate == nil)
        // A mini-cut the person chose asks too: its answers count once Replan carries it on.
        var chosen = managed(.miniCut, rate: -0.015)
        chosen.managed = nil
        #expect(analysed(chosen).asksHowItFelt)
        #expect(!analysed(managed(), on: cutStart.adding(days: 84)).asksHowItFelt, "the cut is over")
        #expect(!analysed(nil).asksHowItFelt, "the assessment")
    }

    @Test("A plan made for Leaner, with the goals now Stronger, says so")
    func goals() throws {
        let monday = cutStart.adding(days: 14)
        let before = weekly(before: monday)
        let a = MacroAnalyst.analyse(state(today: monday, checkIns: before, plan: managed(), goals: [.stronger]))
        let change = try #require(a.goalsChange)
        #expect(change.planned == [.leaner] && change.now == [.stronger])
        #expect(change.text == "Planned for Leaner; your goals are now Stronger.")
        #expect(a.finishLine == nil, "no finish line without Leaner")
        // The same goals in another order are the same goals.
        let same = MacroAnalyst.analyse(
            state(today: monday, checkIns: before, plan: managed(goals: [.stronger, .leaner]), goals: [.leaner, .stronger]))
        #expect(same.goalsChange == nil)
        // A plan from before plans kept their goals has nothing to compare.
        #expect(MacroAnalyst.analyse(state(today: monday, checkIns: before, plan: managed(goals: nil), goals: [.stronger])).goalsChange == nil)
        #expect(
            GoalsChange(planned: [.leaner], now: [.leaner, .stronger, .fitter])?.text
                == "Planned for Leaner; your goals are now Leaner, Stronger and Fitter.")
        #expect(GoalsChange(planned: [.leaner, .fitter], now: [.fitter])?.text == "Planned for Leaner and Fitter; your goals are now Fitter.")
    }

    @Test("On the person's own targets, a managed cut still decides at the deload")
    func ownTargets() throws {
        let monday = cutStart.adding(days: 28)
        let deload = DayRange(monday, monday.adding(days: 6))
        let checkIns =
            [checkIn(on: cutStart), own(on: cutStart.adding(days: 7)), own(on: cutStart.adding(days: 14))]
            + [own(on: cutStart.adding(days: 21), answers: WeekAnswers(keepGoing: .no))]
        let a = MacroAnalyst.analyse(state(today: monday, checkIns: checkIns, plan: managed(), deload: deload))
        #expect(a.dueCheckIn?.isOwn == true && a.targets.mode == .own)
        let update = try #require(a.managedUpdate)
        let decision = try #require(update.decision)
        #expect(decision.outcome == .slowGain && decision.cause == .keepGoing)
        #expect(update.phases.first?.end == deload.end)
        #expect(update.phases.dropFirst().first?.kind == .leanBulk && update.phases.dropFirst().first?.start == deload.end.adding(days: 1))
        #expect(a.decision == decision)
    }

    @Test("A No far from the deload is a week at maintenance once the plan's saved")
    func breakWeek() throws {
        let monday = cutStart.adding(days: 14)
        let deload = DayRange(cutStart.adding(days: 35), cutStart.adding(days: 41))
        let answered = weekly(before: monday) + [checkIn(on: monday, answers: WeekAnswers(keepGoing: .no))]
        let a = MacroAnalyst.analyse(state(today: monday, checkIns: answered, plan: managed(), deload: deload))
        let update = try #require(a.managedUpdate)
        #expect(update.breakWeek == DayRange(monday, monday.adding(days: 6)))
        // The day's targets come from the plan as it's stored, so they follow once the app saves it.
        #expect(a.targets.mode == .phase)
        let saved = MacroAnalyst.analyse(state(today: monday.adding(days: 2), checkIns: answered, plan: update, deload: deload))
        #expect(saved.targets.mode == .dietBreak && saved.targets.kcal == 2_600)
        #expect(saved.managedUpdate == nil && saved.asksHowItFelt)
    }

    @Test("Before a plan, the recommendation has what the managed plan reads, and the diet history comes from the check-ins")
    func beforeAPlan() throws {
        let a = MacroAnalyst.analyse(state(today: cutStart, checkIns: [], plan: nil))
        let input = try #require(a.managedInput)
        #expect(input.waistDay == tapeDay && input.restingKcal == a.restingKcal)
        #expect(a.managedUpdate == nil && a.decision == nil && a.goalsChange == nil)
        #expect(a.finishLine?.toGo == 9)
        // Nine weeks of a cut on the check-ins is a recent cut, whatever setup was told.
        let monday = cutStart.adding(days: 63)
        let cutting = MacroAnalyst.analyse(state(today: monday, checkIns: weekly(before: monday), plan: managed()))
        #expect(cutting.plannerInput.history == .recentCut && cutting.managedInput?.planner.history == .recentCut)
    }

    /// The owner's December: Sunday the 13th, and Monday the 14th.
    var sunday: Day { Day(year: 2026, month: 12, day: 13) }
    var monday: Day { sunday.adding(days: 1) }

    /// A managed reverse diet from Tuesday, November 3, to `reverseEnd`, then `next` from the Monday
    /// after, with the id a managed plan gives a phase from its start.
    func owners(reverseEnd: Day? = nil, then next: PhaseKind = .cut) -> PhasePlan {
        let end = reverseEnd ?? sunday
        let reverse = ManagedPlan.phase(.reverseDiet, rate: ManagedPlan.reverseRate, from: Day(year: 2026, month: 11, day: 3), through: end)
        let after = PlannedPhase(
            id: PlannedPhase.stableID(start: end.adding(days: 1)), kind: next, ratePerWeek: next == .cut ? -0.0075 : 0.0025, weeks: 15,
            start: end.adding(days: 1))
        return PhasePlan(
            phases: [reverse, after], headline: "", reasons: [], confidence: nil, arc: "", created: reverse.start.date(),
            updatedAt: reverse.start.date(), managed: true, goals: [.leaner])
    }

    /// Next week's check-in as Sunday morning made it for `phase`, answered at 11 that day.
    func madeSunday(for phase: PlannedPhase?) -> CheckIn {
        var made = checkIn(on: monday, answers: WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes))
        made.madeFor = phase.map(PhaseStamp.init)
        made.updatedAt = sunday.date().addingTimeInterval(11 * 3600)
        return made
    }

    @Test("next week's check-in is made again when Monday's phase changes, its answers kept")
    func madeAgain() throws {
        let lastWeek = checkIn(on: sunday.adding(days: -6))
        // Made for the reverse diet, then the plan changed to start the cut on Monday (Replan, say).
        let plan = owners()
        let saved = madeSunday(for: plan.phases[0])
        let a = MacroAnalyst.analyse(state(today: sunday, checkIns: [lastWeek, saved], plan: plan))
        let remade = try #require(a.dueCheckIn)
        #expect(remade.id == CheckIn.id(for: monday) && remade.day == monday)
        #expect(remade.madeFor == PhaseStamp(plan.phases[1]))
        #expect(remade.answers == saved.answers && remade.waist == saved.waist)
        #expect(remade.updatedAt == saved.updatedAt.addingTimeInterval(0.001), "it wins over the copy it replaces, on every device")
        #expect(a.checkInToday == lastWeek && a.targets.kcal == lastWeek.kcal, "today stays on this week's")
        #expect(a.nextWeek?.phase?.kind == .cut && a.nextWeek?.targets.kcal == remade.kcal)
        #expect(a.weekCheckIn == .targets(remade, previous: lastWeek))
        // Saved, it's made for Monday's phase, so there's nothing more to make.
        let again = MacroAnalyst.analyse(state(today: sunday, checkIns: [lastWeek, saved, remade], plan: plan))
        #expect(again.dueCheckIn == nil && again.nextWeek == a.nextWeek)
        // A record from before check-ins said which phase they were for is left alone.
        let older = MacroAnalyst.analyse(state(today: sunday, checkIns: [lastWeek, madeSunday(for: nil)], plan: plan))
        #expect(older.dueCheckIn == nil)

        // The same start with another kind (a managed phase's id comes from its start, so the two
        // share one): made again for the kind Monday has now.
        let bulk = owners(then: .leanBulk)
        #expect(bulk.phases[1].id == plan.phases[1].id)
        let kind = MacroAnalyst.analyse(state(today: sunday, checkIns: [lastWeek, madeSunday(for: plan.phases[1])], plan: bulk))
        #expect(kind.dueCheckIn?.madeFor == PhaseStamp(bulk.phases[1]) && kind.dueCheckIn?.day == monday)

        // A cut whose start moved a week later: Monday is the reverse diet's again.
        let later = owners(reverseEnd: sunday.adding(days: 7))
        let moved = MacroAnalyst.analyse(state(today: sunday, checkIns: [lastWeek, madeSunday(for: plan.phases[1])], plan: later))
        #expect(moved.dueCheckIn?.madeFor == PhaseStamp(later.phases[0]) && moved.nextWeek?.phase == nil)

        // On Monday, one dated today whose phase changed isn't made again: it lends its maintenance,
        // and the day's calories are the cut's own.
        let stale = madeSunday(for: plan.phases[0])
        let mondays = MacroAnalyst.analyse(state(today: monday, checkIns: [lastWeek, stale], plan: plan))
        #expect(mondays.dueCheckIn == nil && mondays.checkInToday == stale)
        let cut = try #require(mondays.phase)
        #expect(cut.kind == .cut)
        #expect(
            mondays.targets.kcal
                == Targets.calories(
                    maintenance: stale.expenditure, phase: cut, weightKg: mondays.plannerInput.weightKg, restingKcal: mondays.restingKcal))
        #expect(mondays.targets.kcal != stale.kcal)
    }

    @Test("two devices make the same Sunday check-in")
    func twoDevices() throws {
        let lastWeek = checkIn(on: sunday.adding(days: -6))
        let phone = state(today: sunday, checkIns: [lastWeek], plan: owners())
        // The Mac opens it in the evening.
        var mac = phone
        mac.now = sunday.date().addingTimeInterval(20 * 3600)
        let one = try #require(MacroAnalyst.analyse(phone).dueCheckIn)
        let two = try #require(MacroAnalyst.analyse(mac).dueCheckIn)
        #expect(one.day == monday && one.id == CheckIn.id(for: monday) && one.madeFor == PhaseStamp(owners().phases[1]))
        #expect(one == two, "the id, the day, the numbers, the phase and the stamp")
        #expect(one.updatedAt == sunday.date())
        // And made again for a changed Monday, the same on both.
        let saved = madeSunday(for: owners().phases[0])
        var phoneAgain = phone
        phoneAgain.checkIns.append(saved)
        var macAgain = mac
        macAgain.checkIns.append(saved)
        let remade = try #require(MacroAnalyst.analyse(phoneAgain).dueCheckIn)
        #expect(remade == MacroAnalyst.analyse(macAgain).dueCheckIn)
        #expect(remade.updatedAt == saved.updatedAt.addingTimeInterval(0.001))
    }
}
