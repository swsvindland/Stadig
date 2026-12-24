import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The weekly check-in is made on Sunday for the week ahead and dated the Monday its targets start,
/// and the plan is looked at with it: a rule that holds is asked about once a week, not every day it
/// holds.
@Suite("The weekly check-in")
struct WeeklyCheckInTests {
    /// A Monday; the cut starts three weeks on, also a Monday.
    let start = Day(year: 2026, month: 3, day: 2)
    var cutStart: Day { start.adding(days: 21) }

    var cut: PhasePlan {
        PhasePlan(
            phases: [PlannedPhase(kind: .cut, weeks: 12, start: cutStart)], headline: "", reasons: [], confidence: nil, arc: "",
            created: cutStart.date())
    }

    func checkIn(on day: Day, planCheck: String? = nil) -> CheckIn {
        CheckIn(
            id: CheckIn.id(for: day), day: day, expenditure: 2_600, kcal: 2_150, protein: 170, carbs: 220, fat: 70, status: .updated,
            reason: "Maintenance holding at about 2,600 kcal.", planCheck: planCheck, updatedAt: day.date())
    }

    /// Full days at 2,600 kcal through yesterday, weighed each morning at 84 kg, or `gaining` kg a week from there, the cut in force,
    /// and Stadig Lift saying strength is `strength`.
    func state(today: Day, strength: Trajectory, checkIns: [CheckIn], plan: PhasePlan? = nil, gaining: Double = 0) -> MacroState {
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
        let weighIns = DayRange(start, today).days.map {
            WeighIn(date: $0.date().addingTimeInterval(7 * 3600), kg: 84 + gaining / 7 * Double(start.days(until: $0)))
        }
        let lift = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: strength)])
        return MacroState(
            profile: profile(goals: [.leaner]), settings: MacroSettings(assessmentStart: start), entries: entries, weighIns: weighIns,
            dayStatus: statuses, plan: plan ?? cut, lift: lift, checkIns: checkIns, today: today,
            now: today.date().addingTimeInterval(10 * 3600))
    }

    @Test("the next is the Monday nearest a week on, whichever day the last was")
    func nextIsAMonday() {
        for offset in 0..<7 {
            let day = start.adding(days: offset)
            let next = CheckIns.next(after: day)
            #expect(next.weekday == .monday, "after a \(day.weekday)")
            #expect((4...10).contains(day.days(until: next)), "after a \(day.weekday): \(day.days(until: next)) days")
        }
        #expect(CheckIns.next(after: start) == start.adding(days: 7))
        // Started on a Thursday, the first is four days on; on a Friday, ten.
        #expect(CheckIns.next(after: start.adding(days: 3)) == start.adding(days: 7))
        #expect(CheckIns.next(after: start.adding(days: 4)) == start.adding(days: 14))
        #expect(CheckIns.isDue(last: nil, today: start.adding(days: 2)))
    }

    /// Half a year of someone who starts a plan on a Thursday and opens the app on most days, not
    /// all: each check-in is made on the Sunday before the Monday it's due and dated that Monday; a
    /// Sunday missed is made on the Monday, and with both missed, on the first day the app's opened
    /// after, dated that day. The one after is due a Sunday again. Today shows one made on Sunday from
    /// that day through Wednesday.
    @Test("a simulated person checks in on Sundays for the week ahead, and a Sunday missed is made up the next time they open the app")
    func simulatedPerson() throws {
        for seed in [1, 7, 42, 2026] as [UInt64] {
            var rng = SplitMix(seed: seed)
            let started = start.adding(days: 3)
            var checkIns = [checkIn(on: started)]
            // The day each check-in was made, by the day it's dated.
            var madeOn = [started: started]
            var opened: Set<Day> = []
            for day in DayRange(started.adding(days: 1), started.adding(days: 26 * 7)).days where rng.uniform() < 0.75 {
                opened.insert(day)
                let newest = CheckIns.newest(checkIns, today: day)
                if CheckIns.isDue(last: newest, today: day) {
                    let dated = CheckIns.dueDay(last: newest, today: day)
                    checkIns.append(checkIn(on: dated))
                    madeOn[dated] = day
                }
            }
            for (last, next) in zip(checkIns, checkIns.dropFirst()) {
                let monday = CheckIns.next(after: last.day)
                let sunday = monday.adding(days: -1)
                let made = try #require(madeOn[next.day])
                #expect(monday.weekday == .monday, "seed \(seed): after \(last.day)")
                // Made on the first day the app's opened from the Sunday on, and dated Monday unless that's later.
                #expect(made >= sunday && DayRange(sunday, made).days.filter { opened.contains($0) } == [made], "seed \(seed): \(made)")
                #expect(next.day == max(made, monday), "seed \(seed): made \(made), dated \(next.day)")
                if opened.contains(sunday) {
                    #expect(
                        made == sunday && next.day == monday && (4...10).contains(last.day.days(until: next.day)),
                        "seed \(seed): \(last.day) then \(next.day)")
                }
            }
            // A check-in made on Sunday is on Today from then through Wednesday.
            for (index, made) in checkIns.enumerated().dropFirst() where madeOn[made.day] == made.day.adding(days: -1) {
                let then = Array(checkIns.prefix(index + 1))
                for day in DayRange(made.day.adding(days: -1), made.day.adding(days: 2)).days {
                    #expect(
                        CheckIns.shown(then, planCheck: nil, putAway: nil, today: day) == .targets(made, previous: checkIns[index - 1]),
                        "seed \(seed): \(day)")
                }
                #expect(CheckIns.shown(then, planCheck: nil, putAway: nil, today: made.day.adding(days: 3)) == nil, "seed \(seed): Thursday")
            }
            let missed = DayRange(started, started.adding(days: 26 * 7)).days.filter {
                $0.weekday == .sunday && !opened.contains($0) && !opened.contains($0.adding(days: 1))
            }
            let late = checkIns.dropFirst().filter { $0.day.weekday != .monday }
            #expect(late.count <= missed.count, "seed \(seed): \(late.count) late of \(missed.count) weekends missed")
            #expect(checkIns.count >= 24, "seed \(seed): \(checkIns.count) check-ins in half a year")
        }
    }

    @Test("a rule that starts to hold midweek waits for the Monday's check-in")
    func midweekWaits() throws {
        let weekOne = [checkIn(on: cutStart), checkIn(on: cutStart.adding(days: 7))]
        let wednesday = cutStart.adding(days: 9)
        let midweek = MacroAnalyst.analyse(state(today: wednesday, strength: .regressing, checkIns: weekOne))
        #expect(PhasePlanner.check(cut, input: midweek.plannerInput, from: wednesday) != nil, "the rule holds")
        #expect(midweek.dueCheckIn == nil && midweek.planCheck == nil)

        let monday = cutStart.adding(days: 14)
        let checked = MacroAnalyst.analyse(state(today: monday, strength: .regressing, checkIns: weekOne))
        let due = try #require(checked.dueCheckIn)
        #expect(due.day == monday && due.planCheck == "Strength is dropping during the cut, so it ends early with a diet break.")
        let change = try #require(checked.planCheck)
        #expect(change.phases.last?.kind == .dietBreak && change.phases.last?.start == monday)
        #expect(!checked.actions.contains { $0.title == "Plan check" }, "Today shows it with the check-in, not as an action")
        #expect(checked.weekCheckIn == .planCheck(change))

        // With strength holding up, Monday's check-in leaves the plan be, and Today shows the targets.
        let steady = MacroAnalyst.analyse(state(today: monday, strength: .onPace, checkIns: weekOne))
        let plain = try #require(steady.dueCheckIn)
        #expect(plain.planCheck == nil && steady.planCheck == nil)
        #expect(steady.weekCheckIn == .targets(plain, previous: weekOne[1]))
    }

    @Test("Today shows the week's check-in for two days unless it's put away, and never the person's own between two")
    func shownOnToday() {
        let monday = cutStart.adding(days: 14)
        let weeks = [checkIn(on: cutStart), checkIn(on: cutStart.adding(days: 7)), checkIn(on: monday)]
        #expect(CheckIns.shown(weeks, planCheck: nil, putAway: nil, today: monday.adding(days: 2)) == .targets(weeks[2], previous: weeks[1]))
        #expect(CheckIns.shown(weeks, planCheck: nil, putAway: nil, today: monday.adding(days: 3)) == nil, "three days on, it's on Plan")
        #expect(CheckIns.shown(weeks, planCheck: nil, putAway: monday, today: monday) == nil, "put away")
        #expect(CheckIns.shown(weeks, planCheck: nil, putAway: cutStart.adding(days: 7), today: monday) != nil, "last week's put away")
        // A plan started, or the person's own targets set, on Wednesday is their own doing.
        let started = weeks + [checkIn(on: monday.adding(days: 2))]
        #expect(CheckIns.shown(started, planCheck: nil, putAway: nil, today: monday.adding(days: 2)) == nil)
        // Nor are the first targets, with nothing before them.
        #expect(CheckIns.shown([checkIn(on: cutStart)], planCheck: nil, putAway: nil, today: cutStart) == nil)
        // A plan check comes first, put away or not, for as long as it's offered.
        let change = cut
        #expect(CheckIns.shown(weeks, planCheck: change, putAway: monday, today: monday.adding(days: 5)) == .planCheck(change))
    }

    @Test("found on Monday, it's offered through the week as the data has it that day, until it's kept")
    func offeredThroughTheWeek() throws {
        let monday = cutStart.adding(days: 14)
        let flagged = [checkIn(on: cutStart), checkIn(on: cutStart.adding(days: 7)), checkIn(on: monday, planCheck: "Strength is dropping.")]
        let wednesday = monday.adding(days: 2)
        let a = MacroAnalyst.analyse(state(today: wednesday, strength: .regressing, checkIns: flagged))
        let change = try #require(a.planCheck)
        // Found on Monday and used on Wednesday, the diet break starts the Monday after: the week
        // stays the cut's.
        let nextMonday = monday.adding(days: 7)
        #expect(change.phases.last?.kind == .dietBreak && change.phases.last?.start == nextMonday)
        #expect(change.phases.first?.end == monday.adding(days: 6) && change.phases.first?.endedEarly == nil)

        // Gone once the data no longer says so, and once the person keeps their plan.
        #expect(MacroAnalyst.analyse(state(today: wednesday, strength: .onPace, checkIns: flagged)).planCheck == nil)
        var kept = flagged
        kept[2].planCheck = nil
        #expect(MacroAnalyst.analyse(state(today: wednesday, strength: .regressing, checkIns: kept)).planCheck == nil)
    }

    @Test("a plan check used on Sunday starts its change on Monday")
    func usedOnSunday() throws {
        let sunday = cutStart.adding(days: 20)
        let monday = sunday.adding(days: 1)
        let a = MacroAnalyst.analyse(state(today: sunday, strength: .regressing, checkIns: [checkIn(on: cutStart)]))
        let changed = try #require(PhasePlanner.check(cut, input: a.plannerInput, from: monday))
        #expect(changed.phase(on: sunday)?.kind == .cut && changed.phase(on: monday)?.kind == .dietBreak)
        #expect(changed.phases.first?.end == sunday)
        #expect(PhasePlanner.check(changed, input: a.plannerInput, from: monday) == nil)
    }

    /// Weight rising too fast lowers the pace, and the same weeks are further over the lower one. The iPhone's app leaves a used change
    /// on the check-in, so there it's back at once, to lower it again. `PlanEdits.usedPlanCheck` takes it off, which holds until the
    /// next check-in looks.
    @Test("a change that's been used comes straight back while the week's check-in still has it, and doesn't once it's off")
    func usedComesBackUnlessTakenOff() throws {
        let sunday = cutStart.adding(days: 20)
        let last = checkIn(on: cutStart.adding(days: 14))
        let bulk = PhasePlan(
            phases: [PlannedPhase(kind: .leanBulk, ratePerWeek: 0.0025, weeks: 12, start: cutStart)], headline: "", reasons: [],
            confidence: nil, arc: "", created: cutStart.date())
        func analysed(_ checkIns: [CheckIn], _ plan: PhasePlan, today: Day) -> MacroAnalysis {
            MacroAnalyst.analyse(state(today: today, strength: .onPace, checkIns: checkIns, plan: plan, gaining: 0.6))
        }
        func rate(_ plan: PhasePlan) -> Double { plan.phases[0].ratePerWeek }
        let due = try #require(analysed([last], bulk, today: sunday).dueCheckIn)
        let lower = try #require(analysed([last, due], bulk, today: sunday).planCheck)
        #expect(rate(lower) < rate(bulk))
        let used = try #require(PlanEdits.usedPlanCheck([last, due], today: sunday, now: sunday.date().addingTimeInterval(11 * 3600)))
        for today in [sunday, sunday.adding(days: 1), sunday.adding(days: 3)] {
            let back = try #require(analysed([last, due], lower, today: today).planCheck, "\(today)")
            #expect(rate(back) < rate(lower), "\(today)")
            let after = analysed([last, used], lower, today: today)
            #expect(after.planCheck == nil && after.dueCheckIn == nil, "\(today)")
        }
    }

    @Test("used midweek, it waits for the next Monday")
    func changeDayWaits() {
        let monday = cutStart.adding(days: 14)
        #expect(PhasePlanner.changeDay(checkIn: monday, today: monday.adding(days: 2)) == monday.adding(days: 7))
        #expect(PhasePlanner.changeDay(checkIn: monday.adding(days: 7), today: monday.adding(days: 6)) == monday.adding(days: 7))
        // A late check-in, made the day the app was opened, starts its change that day.
        let wednesday = monday.adding(days: 2)
        #expect(PhasePlanner.changeDay(checkIn: wednesday, today: wednesday) == wednesday)
    }

    @Test("a finished plan isn't a plan check: it's a new recommendation, on Plan and Today every day until one's chosen")
    func finishedPlan() throws {
        let short = PhasePlan(
            phases: [PlannedPhase(kind: .cut, weeks: 2, start: cutStart)], headline: "", reasons: [], confidence: nil, arc: "",
            created: cutStart.date())
        let monday = cutStart.adding(days: 21)
        let a = MacroAnalyst.analyse(state(today: monday, strength: .regressing, checkIns: [checkIn(on: cutStart.adding(days: 7))], plan: short))
        #expect(!short.inForce(on: monday) && short.inForce(on: cutStart) && !short.inForce(on: cutStart.adding(days: -1)))
        #expect(PhasePlanner.check(short, input: a.plannerInput, from: monday) == nil)
        #expect(PhasePlanner.review(short, input: a.plannerInput) != nil)
        #expect(a.dueCheckIn != nil && a.dueCheckIn?.planCheck == nil && a.planCheck == nil)
        #expect(a.actions.contains { $0.title == "Plan finished" })
    }

    @Test("a check-in from before the plan check reads as one that found nothing")
    func olderCheckInsDecode() throws {
        let json = """
            {"id":"3B9F6E2C-8A41-4D7E-B5C0-1E6A9D4F2C87","day":"2026-03-02","expenditure":2600,"kcal":2150,"protein":170,
            "carbs":220,"fat":70,"status":"updated","reason":"Maintenance holding.","updatedAt":0}
            """
        let old = try JSONDecoder().decode(CheckIn.self, from: Data(json.utf8))
        #expect(old.planCheck == nil && old.kcal == 2_150)
        let flagged = checkIn(on: start, planCheck: "Strength is dropping.")
        #expect(try JSONDecoder().decode(CheckIn.self, from: JSONEncoder().encode(flagged)).planCheck == "Strength is dropping.")
        // From before check-ins said which phase they were for.
        #expect(old.madeFor == nil)
        var stamped = checkIn(on: start)
        stamped.madeFor = PhaseStamp(cut.phases[0])
        #expect(try JSONDecoder().decode(CheckIn.self, from: JSONEncoder().encode(stamped)).madeFor == PhaseStamp(cut.phases[0]))
    }

    @Test("the day a check-in is dated: the Monday it's due, or the day it's made when that's later")
    func dueDay() {
        let last = checkIn(on: Day(year: 2026, month: 12, day: 7))
        #expect(CheckIns.dueDay(last: last, today: Day(year: 2026, month: 12, day: 13)) == Day(year: 2026, month: 12, day: 14))
        #expect(CheckIns.dueDay(last: last, today: Day(year: 2026, month: 12, day: 14)) == Day(year: 2026, month: 12, day: 14))
        #expect(CheckIns.dueDay(last: last, today: Day(year: 2026, month: 12, day: 16)) == Day(year: 2026, month: 12, day: 16))
        #expect(CheckIns.dueDay(last: nil, today: Day(year: 2026, month: 12, day: 13)) == Day(year: 2026, month: 12, day: 13))

        let sunday = Day(year: 2026, month: 12, day: 13)
        let made = [checkIn(on: sunday.adding(days: -6)), checkIn(on: sunday.adding(days: 1))]
        #expect(CheckIns.newest(made, today: sunday)?.day == sunday.adding(days: 1), "next week's, once it's made on Sunday")
        let later = [checkIn(on: sunday.adding(days: -6)), checkIn(on: sunday.adding(days: 8))]
        #expect(CheckIns.newest(later, today: sunday)?.day == sunday.adding(days: -6))
        #expect(CheckIns.newest([], today: sunday) == nil)
    }

    @Test("a check-in made for another phase only lends its maintenance")
    func madeForAnotherPhase() {
        let reverse = PlannedPhase(kind: .reverseDiet, weeks: 6, start: Day(year: 2026, month: 11, day: 3))
        let newCut = PlannedPhase(kind: .cut, weeks: 12, start: Day(year: 2026, month: 12, day: 14))
        var sunday = checkIn(on: Day(year: 2026, month: 12, day: 14))
        sunday.madeFor = PhaseStamp(reverse)
        #expect(!Targets.belongs(sunday, to: newCut))
        #expect(Targets.belongs(sunday, to: reverse))
        // An older record names no phase: the day alone says.
        sunday.madeFor = nil
        #expect(Targets.belongs(sunday, to: newCut))
        #expect(!Targets.belongs(checkIn(on: Day(year: 2026, month: 12, day: 13)), to: newCut))
        #expect(PhaseStamp(newCut) == PhaseStamp(PlannedPhase(kind: .cut, weeks: 8, start: newCut.start)), "the kind and the start, not the length")
    }

    @Test("a review made for a day is dated that day, and says which phase it was for")
    func reviewOn() {
        let monday = cutStart
        let sunday = monday.adding(days: -1)
        let phase = cut.phases[0]
        let made = CheckIns.review(
            previous: nil, trend: WeightTrend(points: [], noise: 0.6, outliers: []), usable: [:], today: sunday, on: monday, phase: phase,
            weightKg: 84, referenceKg: 84, fallbackExpenditure: 2_600, restingKcal: 1_800)
        #expect(made.id == CheckIn.id(for: monday) && made.day == monday)
        #expect(made.madeFor == PhaseStamp(phase))
        let today = CheckIns.review(
            previous: nil, trend: WeightTrend(points: [], noise: 0.6, outliers: []), usable: [:], today: monday, phase: nil, weightKg: 84,
            referenceKg: 84, fallbackExpenditure: 2_600, restingKcal: 1_800)
        #expect(today.day == monday && today.madeFor == nil, "on its own day by default")
    }

    @Test("due on the Sunday before the Monday nearest a week on, and dated that Monday")
    func dueOnSunday() {
        let last = checkIn(on: Day(year: 2026, month: 12, day: 7))
        #expect(!CheckIns.isDue(last: last, today: Day(year: 2026, month: 12, day: 12)))
        #expect(CheckIns.isDue(last: last, today: Day(year: 2026, month: 12, day: 13)))
        #expect(CheckIns.dueDay(last: last, today: Day(year: 2026, month: 12, day: 13)) == Day(year: 2026, month: 12, day: 14))
        // Not opened until Wednesday: dated Wednesday, and the next is due the Sunday after.
        #expect(CheckIns.isDue(last: checkIn(on: Day(year: 2026, month: 12, day: 16)), today: Day(year: 2026, month: 12, day: 20)))
        #expect(!CheckIns.isDue(last: checkIn(on: Day(year: 2026, month: 12, day: 16)), today: Day(year: 2026, month: 12, day: 19)))
        // Made on Sunday and dated Monday, it isn't due again on Monday.
        #expect(!CheckIns.isDue(last: checkIn(on: Day(year: 2026, month: 12, day: 14)), today: Day(year: 2026, month: 12, day: 14)))
    }

    @Test("on Sunday, next week's check-in is made, dated Monday, and today keeps this week's numbers")
    func sundayForTheWeekAhead() throws {
        let sunday = Day(year: 2026, month: 12, day: 13)
        let monday = sunday.adding(days: 1)
        // The person's own cut, not a managed one, running since a Monday in November.
        let begun = Day(year: 2026, month: 11, day: 16)
        let own = PhasePlan(
            phases: [PlannedPhase(kind: .cut, weeks: 12, start: begun)], headline: "", reasons: [], confidence: nil, arc: "", created: begun.date())
        let last = checkIn(on: Day(year: 2026, month: 12, day: 7))
        let a = MacroAnalyst.analyse(state(today: sunday, strength: .onPace, checkIns: [last], plan: own))
        let due = try #require(a.dueCheckIn)
        #expect(due.day == monday && due.id == CheckIn.id(for: monday) && due.madeFor == PhaseStamp(own.phases[0]))
        #expect(due.kcal != last.kcal, "the week moved the numbers, so it's plain which day has which")
        #expect(a.checkIn == last && a.checkInToday == last)
        #expect(a.targets.kcal == last.kcal && a.planNumbers.kcal == last.kcal)
        let next = try #require(a.nextWeek)
        #expect(next.day == monday && next.targets.kcal == due.kcal && next.targets.mode == .phase)
        #expect(next.phase == nil, "the same cut runs on")
        #expect(a.weekCheckIn == .targets(due, previous: last))

        // Saved, as the app does: nothing more to make, and the same week ahead.
        let saved = MacroAnalyst.analyse(state(today: sunday, strength: .onPace, checkIns: [last, due], plan: own))
        #expect(saved.dueCheckIn == nil)
        #expect(saved.nextWeek == a.nextWeek)
        #expect(saved.targets.kcal == last.kcal && saved.checkIn == last && saved.checkInToday == last)
        #expect(saved.weekCheckIn == .targets(due, previous: last))

        // On Monday it's in force, and there's no week ahead to show.
        let mondays = MacroAnalyst.analyse(state(today: monday, strength: .onPace, checkIns: [last, due], plan: own))
        #expect(mondays.dueCheckIn == nil && mondays.nextWeek == nil)
        #expect(mondays.checkInToday == due && mondays.targets.kcal == due.kcal)
    }

    @Test("a deload starting Monday shows on Sunday the numbers Monday gets, and today's rest on today's check-in")
    func deloadFromMonday() throws {
        let sunday = Day(year: 2026, month: 12, day: 13)
        let monday = sunday.adding(days: 1)
        let begun = Day(year: 2026, month: 11, day: 16)
        let own = PhasePlan(
            phases: [PlannedPhase(kind: .cut, weeks: 12, start: begun)], headline: "", reasons: [], confidence: nil, arc: "", created: begun.date())
        // Last week's maintenance was an overestimate, so this week's comes down.
        var last = checkIn(on: Day(year: 2026, month: 12, day: 7))
        last.expenditure = 2_800
        var sundays = state(today: sunday, strength: .onPace, checkIns: [last], plan: own)
        sundays.calendar = SystemCalendar(
            currentBlock: nil, deloads: [DayRange(monday, monday.adding(days: 6))], checkIns: [], updated: sunday.date(), publishedBy: .liftTrack)
        let a = MacroAnalyst.analyse(sundays)
        let due = try #require(a.dueCheckIn)
        #expect(due.expenditure < last.expenditure)
        let deload = try #require(a.deload)
        #expect(deload.days.start == monday && deload.targets.mode == .dietBreak)
        #expect(deload.targets.kcal == (due.expenditure / 10).rounded() * 10, "Monday's maintenance, not last week's")
        #expect(deload.targets == a.nextWeek?.targets)
        #expect(a.targets.mode == .phase && a.targets.kcal == last.kcal, "today is still the cut's")
        // What today's numbers rest on is today's check-in: the pace the cut delivers, and the
        // maintenance own targets set today carry.
        #expect(a.deliveredRate == Targets.deliveredRate(kcal: last.kcal, maintenance: last.expenditure, weightKg: a.plannerInput.weightKg))
        let set = OwnTargets.record(MacroTargets(kcal: 2_000, protein: 170, carbs: 200, fat: 60), a, today: sunday)
        #expect(set.day == sunday && set.expenditure == last.expenditure)
    }

    @Test("a week sized once, as a meal plan is, gets the targets most of its days share, the earliest on a tie")
    func mostShared() {
        let deload = DailyTargets(mode: .dietBreak, kcal: 2_600, protein: 170, carbs: 330, fat: 80, note: "Deload week; the cut starts next week.")
        let cut = DailyTargets(mode: .phase, kcal: 2_150, protein: 170, carbs: 230, fat: 70, note: "In a cut.")
        // The owner's week from Monday: the last two days of a deload off the weeks, then the cut.
        #expect(DailyTargets.mostShared([deload, deload, cut, cut, cut, cut, cut]) == cut)
        #expect(DailyTargets.mostShared([deload, deload, deload, cut, cut, cut]) == deload)
        #expect(DailyTargets.mostShared([cut, cut, cut, deload, deload, deload]) == cut)
        // The same numbers are the same targets to cook for, whatever the day's note says.
        var lastDay = deload
        lastDay.note = "Deload week."
        #expect(DailyTargets.mostShared([cut, deload, lastDay, cut, deload]) == deload)
        #expect(DailyTargets.mostShared([]) == nil)
    }

    @Test("the plan check is found and started from the check-in's day: made on Sunday, on Monday, or late midweek")
    func planCheckFromItsDay() throws {
        let begun = Day(year: 2026, month: 11, day: 16)
        let own = PhasePlan(
            phases: [PlannedPhase(kind: .cut, weeks: 12, start: begun)], headline: "", reasons: [], confidence: nil, arc: "", created: begun.date())
        let last = checkIn(on: Day(year: 2026, month: 12, day: 7))
        let sunday = Day(year: 2026, month: 12, day: 13)
        // Made on Sunday it's Monday's; on Monday, Monday's; not opened until Wednesday, Wednesday's.
        for (today, dated) in [
            (sunday, sunday.adding(days: 1)), (sunday.adding(days: 1), sunday.adding(days: 1)), (sunday.adding(days: 3), sunday.adding(days: 3)),
        ] {
            let a = MacroAnalyst.analyse(state(today: today, strength: .regressing, checkIns: [last], plan: own))
            let due = try #require(a.dueCheckIn, "\(today)")
            #expect(due.day == dated && due.planCheck == "Strength is dropping during the cut, so it ends early with a diet break.", "\(today)")
            // Offered as a change from the same day the check-in found it for.
            let change = try #require(a.planCheck, "\(today)")
            #expect(change.phase(on: dated)?.kind == .dietBreak && change.phase(on: dated)?.start == dated, "\(today)")
            #expect(change.phases.first?.end == dated.adding(days: -1), "\(today)")
            #expect(a.targets.kcal == (dated == today ? due.kcal : last.kcal), "\(today)")
            // Saved, the same change from the same day (a new phase's id is new each time it's worked out).
            let saved = MacroAnalyst.analyse(state(today: today, strength: .regressing, checkIns: [last, due], plan: own))
            #expect(saved.dueCheckIn == nil, "\(today)")
            #expect(saved.planCheck?.phases.map(\.range) == change.phases.map(\.range), "\(today)")
            #expect(saved.planCheck?.phases.map(\.kind) == change.phases.map(\.kind), "\(today)")
        }
    }
}
