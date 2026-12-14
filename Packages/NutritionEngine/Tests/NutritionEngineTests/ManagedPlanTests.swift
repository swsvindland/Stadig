import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The plan Stadig Macro runs for Leaner: cuts paced by the distance to the finish line, slow gains
/// between them, maintenance at the end, and Replan partway through.
@Suite("The managed plan")
struct ManagedPlanTests {
    /// A Monday.
    let today = Day(year: 2026, month: 12, day: 7)

    /// Male, 180 cm, 35, 100 kg, maintenance measured at 2,800 kcal and resting burn 1,955. The
    /// default finish line at 180 cm is 83 cm.
    func input(
        waist: Double? = 92, goals: [OutcomeGoal] = [.leaner], history: DietHistory = .none, deloads: [DayRange] = [],
        checkIns: [CheckIn] = [], strength: Trajectory? = nil, physique: PhysiqueDirection? = nil,
        experience: TrainingExperience = .intermediate, restingKcal: Double = 1955, on today: Day? = nil
    ) -> ManagedInput {
        let today = today ?? self.today
        let profile = SharedProfile(
            goals: goals, experience: experience, sex: .male, birthYear: 1991, heightCm: 180,
            units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack)
        let planner = PlannerInput(
            profile: profile, history: history, today: today, weightKg: 100, weeklyChange: nil,
            maintenance: MaintenanceEstimate(kcal: 2800, low: 2650, high: 2950, basis: .data, days: 28, formula: 2800),
            waistCm: waist, strengthTrend: strength, physique: physique)
        return ManagedInput(
            planner: planner, checkIns: checkIns, deloads: deloads, waistDay: waist == nil ? nil : today, restingKcal: restingKcal)
    }

    func checkIn(on day: Day, kcal: Double) -> CheckIn {
        CheckIn(
            id: CheckIn.id(for: day), day: day, expenditure: 2800, kcal: kcal, protein: 200, carbs: 200, fat: 70, status: .updated,
            reason: "", updatedAt: day.date())
    }

    /// Each phase starts the day after the one before.
    func contiguous(_ plan: PhasePlan) -> Bool {
        zip(plan.phases, plan.phases.dropFirst()).allSatisfy { $0.end.adding(days: 1) == $1.start }
    }

    /// Two plans that say the same thing, whatever their ids and dates.
    func same(_ a: PhasePlan, _ b: PhasePlan) -> Bool {
        a.phases.map(\.kind) == b.phases.map(\.kind) && a.phases.map(\.weeks) == b.phases.map(\.weeks)
            && a.phases.map(\.ratePerWeek) == b.phases.map(\.ratePerWeek) && a.headline == b.headline && a.reasons == b.reasons
    }

    @Test("A 92 cm waist plans three cut blocks at 0.75%, then two blocks of maintenance")
    func ninetyTwo() {
        let plan = ManagedPlan.recommend(input(waist: 92))
        #expect(plan.phases.map(\.kind) == [.cut, .maintenance])
        #expect(plan.phases.map(\.weeks) == [15, 10])
        #expect(plan.phases.first?.ratePerWeek == -0.0075)
        #expect(plan.phases.first?.start == today)
        #expect(contiguous(plan))
        #expect(plan.isManaged)
        #expect(plan.goals == [.leaner])
        #expect(plan.headline.contains("0.75% a week"))
    }

    @Test("A 100 cm waist plans three cut blocks, a slow gain, two more and maintenance")
    func hundred() {
        let plan = ManagedPlan.recommend(input(waist: 100))
        #expect(plan.phases.map(\.kind) == [.cut, .leanBulk, .cut, .maintenance])
        // 0.95% is asked for, but resting burn holds the cut at 1,960 kcal, about 0.76% a week:
        // 15 weeks close 11.45 of the 17 kg. The 5.55 kg left and the mini-cut's half-kilogram
        // margin are more than its five losing weeks at 1.12% close, so a second cut, at 0.65% for
        // what's left, takes two blocks.
        #expect(plan.phases.map(\.weeks) == [15, 5, 10, 10])
        let rates = [-0.0095, 0.0025, -0.0065, 0]
        #expect(zip(plan.phases.map(\.ratePerWeek), rates).allSatisfy { abs($0 - $1) < 1e-9 })
        #expect(contiguous(plan))
        #expect(plan.isManaged)
    }

    @Test("Close to the line, a mini-cut first")
    func closeToTheLine() {
        let plan = ManagedPlan.recommend(input(waist: 86))
        #expect(plan.phases.map(\.kind) == [.miniCut, .maintenance])
        // 3 kg, and half a kilogram to spare, at 1.12% a week takes four weeks of it, and a fifth at
        // maintenance ends it.
        #expect(plan.phases.map(\.weeks) == [5, 10])
        #expect(plan.phases.first?.ratePerWeek == -0.015)
        #expect(plan.isManaged)
    }

    @Test("A mini-cut needing five weeks of loss is planned as six, the last at maintenance: with Stadig Lift, its deload")
    func miniCutWithLift() {
        // 5 kg to go at the mini-cut's 1.12% a week takes five weeks of it.
        let alone = ManagedPlan.recommend(input(waist: 88))
        #expect(alone.phases.map(\.kind) == [.miniCut, .maintenance])
        #expect(alone.phases.map(\.weeks) == [6, 10])
        let deload = DayRange(today.adding(days: 35), today.adding(days: 41))
        let withLift = ManagedPlan.recommend(input(waist: 88, deloads: [deload]))
        #expect(withLift.phases.map(\.kind) == [.miniCut, .maintenance])
        #expect(withLift.phases.map(\.weeks) == [6, 10])
        #expect(withLift.phases.first?.end == deload.end)
        #expect(contiguous(withLift))
    }

    @Test("A mini-cut is planned when its five losing weeks of six close the distance and its margin, with Stadig Lift or without")
    func miniCutReach() {
        let deload = DayRange(today.adding(days: 35), today.adding(days: 41))
        // 5 kg: five weeks at 1.12% a week close it with half a kilogram to spare; 5.5 kg they'd
        // close with none, and a mini-cut can't run on past six weeks to make up a shortfall, so a cut.
        #expect(ManagedPlan.recommend(input(waist: 88)).phases.map(\.weeks) == [6, 10])
        #expect(ManagedPlan.recommend(input(waist: 88, deloads: [deload])).phases.map(\.kind) == [.miniCut, .maintenance])
        #expect(ManagedPlan.recommend(input(waist: 88.5)).phases.first?.kind == .cut)
        #expect(ManagedPlan.recommend(input(waist: 88.5, deloads: [deload])).phases.first?.kind == .cut)
    }

    @Test("A mini-cut is sized with half a kilogram to spare, so one that would just close the distance runs a week longer")
    func miniCutMargin() {
        // 2.2 kg: two weeks at the mini-cut's 1.12% a week lose 2.24, a hair over it. Sized to that,
        // a tape or a trend a little off would leave it short, and a slow gain and another cut would
        // follow for millimetres.
        let plan = ManagedPlan.recommend(input(waist: 85.2))
        #expect(plan.phases.map(\.kind) == [.miniCut, .maintenance])
        #expect(plan.phases.map(\.weeks) == [4, 10])
    }

    @Test("The forecast measures the distance from the waist now: a tape four weeks old, moved by the trend since")
    func forecastFromTheWaistNow() throws {
        // 92 cm four weeks ago, and 2 kg off the trend since: about 90 cm now, 7 cm from the line.
        var old = input(waist: 92)
        old.waistDay = today.adding(days: -28)
        #expect(ManagedPlan.recommend(old).phases.map(\.weeks) == [15, 10], "without the trend, the tape as it is")
        old.trendKg = [today.adding(days: -28): 102, today: 100]
        #expect(abs(try #require(Forecast(input: old, from: today).toGoKg) - 7) < 1e-9)
        let now = ManagedPlan.recommend(old)
        #expect(now.phases.map(\.kind) == [.cut, .maintenance])
        #expect(now.phases.map(\.weeks) == [10, 10])
        // Body fat has no tape to move: its distance is the estimate's.
        var bodyFat = input(waist: nil)
        bodyFat.planner.bodyFatPercent = 20
        bodyFat.trendKg = [today.adding(days: -28): 102, today: 100]
        #expect(Forecast(input: bodyFat, from: today).toGoKg == 6)
    }

    @Test("A cut whose calories can't get under maintenance says so, not a pace of 0% or one cut to the line")
    func noDeficit() {
        // Resting burn of 2,900 over a measured maintenance of 2,800: the floor holds calories over it.
        let plan = ManagedPlan.recommend(input(waist: 92, restingKcal: 2900))
        #expect(plan.isManaged && plan.phases.first?.kind == .cut)
        #expect(!plan.headline.contains("0% a week"), "\(plan.headline)")
        #expect(
            plan.headline
                == "A cut paced by your waist, but your maintenance is at or under your resting burn, so calories hold at it: there's no deficit to cut with yet."
        )
        #expect(plan.arc == "Calories can't get under your maintenance yet, so there's no telling how many cuts it takes.")
    }

    @Test("Replan in a slow gain after a long cut doesn't stack a reverse diet after it")
    func replanInASlowGain() {
        let gainStart = today.adding(days: -7)
        let cutStart = gainStart.adding(days: -105)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: cutStart), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: cutStart)
        let gain = PlannedPhase(id: PlannedPhase.stableID(start: gainStart), kind: .leanBulk, ratePerWeek: 0.0025, weeks: 5, start: gainStart)
        let managed = PhasePlan(phases: [cut, gain], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        let longCut = input(history: .longCut)
        #expect(ManagedPlan.recommend(longCut).phases.first?.kind == .reverseDiet, "from scratch, a reverse diet first")
        let plan = ManagedPlan.replan(managed, input: longCut)
        #expect(plan.phases.map(\.kind) == [.leanBulk, .cut, .maintenance], "\(plan.phases.map(\.kind))")
        #expect(plan.phases.first?.start == gainStart && plan.phases.first?.end == gain.end)
        #expect(contiguous(plan))
        // The same for a reverse diet in force.
        var reverse = managed
        reverse.phases[1] = PlannedPhase(
            id: PlannedPhase.stableID(start: gainStart), kind: .reverseDiet, ratePerWeek: 0.001, weeks: 5, start: gainStart)
        let replanned = ManagedPlan.replan(reverse, input: longCut)
        #expect(replanned.phases.map(\.kind) == [.reverseDiet, .cut, .maintenance])
        #expect(replanned.phases.first?.start == gainStart, "the one in force runs on, rather than a new one from today")
    }

    @Test("At the line, the usual recommendation, not managed")
    func atTheLine() {
        let atLine = input(waist: 82)
        let plan = ManagedPlan.recommend(atLine)
        #expect(same(plan, PhasePlanner.recommend(atLine.planner)))
        #expect(!plan.isManaged)
        #expect(plan.goals == [.leaner])

        // Stadig Lift's lean floor stops a managed cut whatever the tape says.
        let floor = PhysiqueDirection(
            targets: .vTaper, fatLoss: 0, build: 0, buildRegions: [], atLeanFloor: true, waistToHeight: nil, bodyFatPercent: 9,
            normalizedFFMI: nil, ffmiBand: nil)
        let lean = input(waist: 92, physique: floor)
        let atFloor = ManagedPlan.recommend(lean)
        #expect(same(atFloor, PhasePlanner.recommend(lean.planner)))
        #expect(!atFloor.isManaged)
    }

    @Test("Without a tape, two cuts around a slow gain at 0.5%")
    func noTape() {
        let plan = ManagedPlan.recommend(input(waist: nil))
        #expect(plan.phases.map(\.kind) == [.cut, .leanBulk, .cut])
        #expect(plan.phases.map(\.weeks) == [15, 5, 15])
        #expect(plan.phases.first?.ratePerWeek == -0.005)
        #expect(contiguous(plan))
        #expect(plan.isManaged)
    }

    @Test("After a long cut, a reverse diet block first")
    func reverseFirst() {
        let plan = ManagedPlan.recommend(input(history: .longCut))
        let first = plan.phases.first
        #expect(first?.kind == .reverseDiet && first?.weeks == 5 && first?.ratePerWeek == 0.001)
        #expect(plan.phases.dropFirst().first?.kind == .cut)
        #expect(plan.phases.dropFirst().first?.start == today.adding(days: 35))
        #expect(contiguous(plan))
        #expect(plan.isManaged)
    }

    @Test("With Stadig Lift's deload three weeks out, the cut ends two blocks after it")
    func fitsLiftsBlocks() {
        let deload = DayRange(today.adding(days: 21), today.adding(days: 27))
        let plan = ManagedPlan.recommend(input(deloads: [deload]))
        let cut = plan.phases.first
        #expect(cut?.kind == .cut && cut?.weeks == 14)
        #expect(cut?.end == today.adding(days: 97))
        #expect(cut?.endedEarly == nil)
    }

    @Test("Without Stadig Lift, a novice's cut runs in Stadig Macro's 5-week blocks")
    func noviceWithoutLift() {
        let alone = input(experience: .novice)
        #expect(ManagedPlan.blockWeeks(alone) == 5)
        #expect(ManagedPlan.recommend(alone).phases.first?.weeks == 15)
        // With Stadig Lift's deload ahead, its own 6-week blocks: the deload ends the first, two more follow.
        let withLift = input(deloads: [DayRange(today.adding(days: 35), today.adding(days: 41))], experience: .novice)
        #expect(ManagedPlan.blockWeeks(withLift) == 6)
        #expect(ManagedPlan.recommend(withLift).phases.first?.weeks == 18)
        // A deload that's over says nothing about the blocks ahead.
        let past = input(deloads: [DayRange(today.adding(days: -14), today.adding(days: -8))], experience: .novice)
        #expect(ManagedPlan.blockWeeks(past) == 5)
    }

    @Test("Other goals keep today's recommendation")
    func otherGoals() {
        let bigger = input(goals: [.biggerAndStronger])
        let plan = ManagedPlan.recommend(bigger)
        #expect(!plan.isManaged)
        #expect(plan.managed == nil)
        #expect(plan.goals == [.biggerAndStronger])
        #expect(same(plan, PhasePlanner.recommend(bigger.planner)))
    }

    @Test("Replan partway through a cut carries it on")
    func replanCarriesTheCut() throws {
        // The stopgap: a mini-cut chosen by hand five weeks ago, and a check-in in deficit each week.
        let begun = today.adding(days: -35)
        let mini = PlannedPhase(kind: .miniCut, weeks: 6, start: begun)
        let manual = PhasePlan(phases: [mini], headline: "", reasons: [], confidence: nil, arc: "")
        let checkIns = (0...5).map { checkIn(on: begun.adding(weeks: $0), kcal: 2300) }
        let plan = ManagedPlan.replan(manual, input: input(checkIns: checkIns))
        let cut = try #require(plan.phases.first)
        #expect(cut.kind == .cut && cut.start == begun)
        #expect(cut.id == PlannedPhase.stableID(start: begun))
        // Its second block, counted from the check-ins: one more block after this one, not three.
        #expect(cut.end == begun.adding(days: 104))
        #expect(cut.ratePerWeek == -0.0075)
        #expect(contiguous(plan))
        #expect(plan.isManaged)
        #expect(plan.goals == [.leaner])
    }

    @Test("Replan close to the line keeps the mini-cut in force as it was planned")
    func replanKeepsTheMiniCut() throws {
        let begun = today.adding(days: -7)
        let mini = PlannedPhase(id: PlannedPhase.stableID(start: begun), kind: .miniCut, weeks: 4, start: begun)
        let after = PlannedPhase(
            id: PlannedPhase.stableID(start: mini.end.adding(days: 1)), kind: .maintenance, weeks: 10, start: mini.end.adding(days: 1))
        let managed = PhasePlan(
            phases: [mini, after], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        // 2 kg to go: today's recommendation would start with a mini-cut too.
        let close = input(waist: 85)
        #expect(ManagedPlan.recommend(close).phases.first?.kind == .miniCut)
        let plan = ManagedPlan.replan(managed, input: close)
        #expect(plan.phases.first == mini)
        // Its two weeks left before its last, at maintenance, close the 2 kg at about 1.1% a week,
        // so maintenance follows.
        #expect(plan.phases.dropFirst().first?.kind == .maintenance)
        #expect(plan.phases.dropFirst().first?.start == today.adding(days: 21))
        #expect(contiguous(plan))
        #expect(plan.isManaged)
    }

    @Test("A replan doesn't stretch a short phase to the decision week")
    func replanWaitsNoLongerThanThePhase() throws {
        let diet = PlannedPhase(kind: .dietBreak, weeks: 2, start: today.adding(days: -7))
        let manual = PhasePlan(phases: [diet], headline: "", reasons: [], confidence: nil, arc: "")
        let plan = ManagedPlan.replan(manual, input: input())
        let first = try #require(plan.phases.first)
        #expect(first.kind == .dietBreak && first.end == today.adding(days: 6))
        let next = try #require(plan.phases.dropFirst().first)
        #expect(next.kind == .cut && next.start == today.adding(days: 7))
        #expect(contiguous(plan))
        #expect(plan.isManaged)
    }

    @Test("A replan that wants something else waits for the deload's end")
    func replanWaits() throws {
        let begun = today.adding(days: -14)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: begun), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: begun)
        let rest = PlannedPhase(
            id: PlannedPhase.stableID(start: cut.end.adding(days: 1)), kind: .maintenance, weeks: 10, start: cut.end.adding(days: 1))
        let managed = PhasePlan(
            phases: [cut, rest], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        let deload = DayRange(today.adding(days: 10), today.adding(days: 16))
        let now = input(goals: [.biggerAndStronger], deloads: [deload])
        let plan = ManagedPlan.replan(managed, input: now)
        let first = try #require(plan.phases.first)
        // The deload ends on a Wednesday, so the cut runs to the Sunday before it and the change
        // lands on that Monday rather than the day after the deload.
        #expect(first.kind == .cut && first.start == begun && first.end == today.adding(days: 13))
        #expect(
            plan.reasons.first
                == "Your cut runs on to the Sunday nearest the end of Stadig Lift's next deload, so the change lands between training blocks.")
        let usual = PhasePlanner.recommend(now.planner)
        let after = Array(plan.phases.dropFirst())
        #expect(after.first?.start == today.adding(days: 14))
        #expect(after.map(\.kind) == usual.phases.map(\.kind))
        #expect(after.map(\.weeks) == usual.phases.map(\.weeks))
        #expect(contiguous(plan))
        #expect(!plan.isManaged)
        #expect(plan.goals == [.biggerAndStronger])
    }

    @Test("The same input makes the same plan, phase ids included")
    func deterministic() {
        let one = ManagedPlan.recommend(input(waist: 100))
        let two = ManagedPlan.recommend(input(waist: 100))
        #expect(one.phases == two.phases)
        #expect(one.phases.allSatisfy { $0.id == PlannedPhase.stableID(start: $0.start) })
        #expect(Set(one.phases.map(\.id)).count == one.phases.count)
    }

    @Test("A managed plan gets no weekly plan check")
    func noPlanCheck() {
        let falling = input(strength: .regressing)
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: today.adding(days: -14))
        let managed = PhasePlan(phases: [cut], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        #expect(PhasePlanner.check(managed, input: falling.planner, from: falling.planner.today) == nil)
        var manual = managed
        manual.managed = nil
        #expect(PhasePlanner.check(manual, input: falling.planner, from: falling.planner.today) != nil)
    }

    @Test("A decision week is Stadig Lift's next deload, or the last week of each five")
    func decisionWeeks() {
        let cut = PlannedPhase(kind: .cut, weeks: 15, start: today.adding(days: -14))
        let running = DayRange(today.adding(days: -2), today.adding(days: 4))
        let later = DayRange(today.adding(days: 33), today.adding(days: 39))
        #expect(ManagedPlan.decisionWeek(for: cut, input: input(deloads: [later, running])) == running)
        #expect(ManagedPlan.decisionWeek(for: cut, input: input(deloads: [later])) == later)
        // Without Stadig Lift: days 28 to 34 of each 35 from the phase's start.
        #expect(ManagedPlan.decisionWeek(for: cut, input: input()) == DayRange(today.adding(days: 14), today.adding(days: 20)))
        // The grid counts from the Monday nearest the start (a Wednesday here: the one before), so
        // its weeks are Monday to Sunday.
        let late = PlannedPhase(kind: .cut, weeks: 15, start: today.adding(days: -40))
        #expect(ManagedPlan.decisionWeek(for: late, input: input()) == DayRange(today.adding(days: 21), today.adding(days: 27)))
        // A phase that's over has none ahead.
        let over = PlannedPhase(kind: .cut, weeks: 1, start: today.adding(days: -14))
        #expect(ManagedPlan.decisionWeek(for: over, input: input()) == nil)
    }

    @Test("the owner's Sunday: Replan offers the cut from Monday, and the next analysis keeps it there")
    func ownersSunday() throws {
        let sunday = Day(year: 2026, month: 12, day: 13)
        let begun = Day(year: 2026, month: 11, day: 3)
        // A reverse diet that began on a Tuesday and ends today, Sunday, then the cut.
        let reverse = ManagedPlan.phase(.reverseDiet, rate: ManagedPlan.reverseRate, from: begun, through: sunday)
        let cut = PlannedPhase(
            id: PlannedPhase.stableID(start: sunday.adding(days: 1)), kind: .cut, weeks: 15, start: sunday.adding(days: 1))
        let plan = PhasePlan(phases: [reverse, cut], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        // Stadig Lift's deload off the weeks (Wednesday to Tuesday), and on them.
        for deload in [DayRange(Day(year: 2026, month: 12, day: 9), Day(year: 2026, month: 12, day: 15)), DayRange(sunday.adding(days: -6), sunday)] {
            let now = input(deloads: [deload], on: sunday)
            let replanned = ManagedPlan.replan(plan, input: now)
            #expect(replanned.phases[0].end == sunday)
            #expect(replanned.phases[1].kind == .cut && replanned.phases[1].start == Day(year: 2026, month: 12, day: 14))
            let kept = ManagedPlan.update(replanned, input: now) ?? replanned
            #expect(kept.phases.map(\.range) == replanned.phases.map(\.range) && kept.phases.map(\.id) == replanned.phases.map(\.id))
            // The diet ends on its own planned end, whatever the deload: the sheet says so.
            #expect(replanned.reasons.first == "Your reverse diet runs to its planned end, then the new plan starts.")
            // The owner opens the app on Monday: the cut is in force and nothing moves.
            let monday = ManagedPlan.update(replanned, input: input(deloads: [deload], on: sunday.adding(days: 1))) ?? replanned
            #expect(monday.phases.map(\.range) == replanned.phases.map(\.range) && monday.phases.map(\.id) == replanned.phases.map(\.id))
        }
    }

    @Test("Replan to goals Stadig Macro doesn't manage lays the new phases on the weeks")
    func replanUnmanagedOnTheWeeks() throws {
        let thursday = Day(year: 2026, month: 12, day: 10)
        let begun = Day(year: 2026, month: 11, day: 23)
        let cut = PlannedPhase(kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: begun)
        let managed = PhasePlan(phases: [cut], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        let deload = DayRange(Day(year: 2026, month: 12, day: 14), Day(year: 2026, month: 12, day: 20))
        let plan = ManagedPlan.replan(managed, input: input(goals: [.biggerAndStronger], deloads: [deload], on: thursday))
        #expect(plan.phases.first?.end == Day(year: 2026, month: 12, day: 20))
        // On the weeks the Sunday nearest the deload's end is its last day.
        #expect(
            plan.reasons.first
                == "Your cut runs on to the Sunday nearest the end of Stadig Lift's next deload, so the change lands between training blocks.")
        let after = plan.phases.dropFirst()
        #expect(!after.isEmpty)
        #expect(after.allSatisfy { $0.start.weekday == .monday && $0.end.weekday == .sunday })
        #expect(contiguous(plan))
    }

    @Test("without Stadig Lift, a phase started Thursday, Friday or Sunday is decided in its own last week")
    func decidedInItsOwnLastWeek() {
        for start in [Day(year: 2026, month: 12, day: 10), Day(year: 2026, month: 12, day: 11), Day(year: 2026, month: 12, day: 13)] {
            let phase = PlannedPhase.snapped(.reverseDiet, weeks: 5, start: start)
            #expect(ManagedPlan.decisionWeek(after: phase.start, from: phase.start, deloads: []) == ManagedPlan.lastWeek(phase))
        }
    }

    @Test("a managed recommendation started midweek ends its first phase on a Sunday and starts every later one on a Monday")
    func managedRecommendationSnaps() {
        let plan = ManagedPlan.recommend(input(waist: 100, on: Day(year: 2026, month: 12, day: 10)))
        #expect(plan.isManaged && plan.phases.count > 1)
        #expect(plan.phases[0].start.weekday == .thursday && plan.phases[0].end.weekday == .sunday)
        #expect(plan.phases.dropFirst().allSatisfy { $0.start.weekday == .monday && $0.end.weekday == .sunday })
        #expect(contiguous(plan))
    }
}
