import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import NutritionEngine

/// What Stadig Macro decides about a managed cut on Stadig Lift's deload weeks (carry on, a slow
/// gain, back to cutting, or the finish) from the week's answers and the data, and the week at
/// maintenance a "No" far from a deload gets.
@Suite("Decisions on deload weeks")
struct ManagedDecisionTests {
    /// A Monday, the cut's first day.
    let start: Day
    /// The managed cut for the 92 cm person: 15 weeks at 0.75% from `start` to `start + 104`, then
    /// maintenance at the finish line.
    let plan: PhasePlan

    init() {
        let start = Day(year: 2026, month: 12, day: 7)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: start), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: start)
        let rest = start.adding(days: 105)
        let maintenance = PlannedPhase(id: PlannedPhase.stableID(start: rest), kind: .maintenance, ratePerWeek: 0, weeks: 10, start: rest)
        self.start = start
        plan = PhasePlan(
            phases: [cut, maintenance], headline: "", reasons: [], confidence: nil, arc: "", created: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 2_000), managed: true, goals: [.leaner])
    }

    func day(_ offset: Int) -> Day { start.adding(days: offset) }

    /// Stadig Lift's deloads, the last week of each of the cut's three 5-week blocks.
    var deloads: [DayRange] { [28, 63, 98].map { DayRange(day($0), day($0 + 6)) } }

    let saidNo = WeekAnswers(keepGoing: .no)
    let estimate = MaintenanceEstimate(kcal: 2800, low: 2650, high: 2950, basis: .data, days: 28, formula: 2800)

    func checkIn(_ offset: Int, expenditure: Double = 2800, answers: WeekAnswers? = nil, waist: Double? = nil) -> CheckIn {
        CheckIn(
            id: CheckIn.id(for: day(offset)), day: day(offset), expenditure: expenditure, kcal: 2050, protein: 200, carbs: 200, fat: 70,
            status: .updated, reason: "", answers: answers, waist: waist.map { TapeReading(cm: $0, day: day(offset - 1)) },
            updatedAt: day(offset).date())
    }

    /// Monday check-ins from `start` through `today` (or on the days given) at 2,050 kcal on a
    /// maintenance of 2,800, with the answers, tapes (taken the day before) and maintenance given
    /// by day.
    func weekly(
        through today: Int, on days: [Int]? = nil, answers: [Int: WeekAnswers] = [:], waists: [Int: Double] = [:],
        expenditure: [Int: Double] = [:]
    ) -> [CheckIn] {
        (days ?? Array(stride(from: 0, through: today, by: 7))).map {
            checkIn($0, expenditure: expenditure[$0] ?? 2800, answers: answers[$0], waist: waists[$0])
        }
    }

    /// Male, 180 cm, 35, 100 kg, a 92 cm waist measured today (or none), maintenance measured at 2,800 and
    /// resting burn 1,955, every day logged; today `start + 28`, the first deload's first day.
    func input(
        today: Int = 28, checkIns: [CheckIn]? = nil, deloads: [DayRange]? = nil, restingKcal: Double = 1955,
        strength: Trajectory? = nil, physique: PhysiqueDirection? = nil, formula: Double = 2800, completeDays: Set<Day>? = nil,
        lifeModes: [LifeModePeriod] = [], waist: Double? = 92, bodyFat: Double? = nil
    ) -> ManagedInput {
        let profile = SharedProfile(
            goals: [.leaner], experience: .intermediate, sex: .male, birthYear: 1991, heightCm: 180,
            units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack)
        let planner = PlannerInput(
            profile: profile, history: .none, today: day(today), weightKg: 100, weeklyChange: nil,
            maintenance: MaintenanceEstimate(kcal: 2800, low: 2650, high: 2950, basis: .data, days: 28, formula: formula),
            waistCm: waist, bodyFatPercent: bodyFat, strengthTrend: strength, physique: physique)
        return ManagedInput(
            planner: planner, checkIns: checkIns ?? weekly(through: today), deloads: deloads ?? self.deloads, waistDay: day(today),
            restingKcal: restingKcal, completeDays: completeDays ?? Set(DayRange(day(-28), day(today)).days), lifeModes: lifeModes)
    }

    func targets(on offset: Int, plan: PhasePlan, checkIn: CheckIn?) -> DailyTargets {
        Targets.today(
            day: day(offset), assessing: false, plan: plan, override: nil, maintenance: estimate, checkIn: checkIn, weightKg: 100,
            restingKcal: 1955, heightCm: 180, waistToHeight: nil, life: LifeModeEffects(), deload: false)
    }

    @Test("Nothing said and nothing wrong: the cut carries on, decided once")
    func carriesOn() throws {
        let decided = try #require(ManagedPlan.update(plan, input: input()))
        let decision = try #require(decided.decision)
        #expect(decision.deload == DayRange(day(28), day(34)))
        #expect(decision.outcome == .carryOn && decision.cause == .none)
        #expect(decision.reason == "After this deload: another block of cutting.")
        #expect(decided.headline == decision.reason)
        let cut = try #require(decided.phases.first)
        #expect(cut.kind == .cut && cut.start == start && cut.end == day(104) && cut.ratePerWeek == -0.0075)
        #expect(cut.id == plan.phases.first?.id)
        #expect(decided.id == plan.id && decided.created == plan.created)
        #expect(decided.isManaged && decided.goals == [.leaner])
        // Decided once: again today, and later in the week.
        #expect(ManagedPlan.update(decided, input: input()) == nil)
        #expect(ManagedPlan.update(decided, input: input(today: 30)) == nil)
    }

    @Test("A decision says when it takes effect apart from what follows, for a row titled with the first")
    func saidInTwo() throws {
        let said = weekly(through: 28, answers: [21: saidNo])
        let slowGain = try #require(ManagedPlan.update(plan, input: input(checkIns: said))?.decision)
        #expect(slowGain.title == "After this deload")
        #expect(slowGain.detail == "5 weeks of slow gain, then back to cutting. You said you couldn't keep going.")
        let carryOn = try #require(ManagedPlan.update(plan, input: input())?.decision)
        #expect(carryOn.title == "After this deload" && carryOn.detail == "Another block of cutting.")
        // Without Stadig Lift the week is the plan's own.
        let alone = try #require(ManagedPlan.update(plan, input: input(today: 28, deloads: []))?.decision)
        #expect(alone.title == "After this week" && alone.detail == "Another block of cutting.")
    }

    @Test("A No ends the cut for a slow gain after the deload")
    func no() throws {
        let said = weekly(through: 28, answers: [21: saidNo])
        // A week from the deload, it waits for it.
        #expect(ManagedPlan.update(plan, input: input(today: 21, checkIns: Array(said.prefix(4)))) == nil)
        let decided = try #require(ManagedPlan.update(plan, input: input(checkIns: said)))
        let decision = try #require(decided.decision)
        #expect(decision.outcome == .slowGain && decision.cause == .keepGoing)
        #expect(decision.reason == "After this deload: 5 weeks of slow gain, then back to cutting. You said you couldn't keep going.")
        #expect(decided.headline == decision.reason)
        #expect(!decision.offersKeepCutting)
        try #require(decided.phases.count >= 3)
        let cut = decided.phases[0]
        #expect(cut.kind == .cut && cut.end == day(34) && cut.weeks == 5 && cut.endedEarly == nil)
        #expect(cut.id == plan.phases.first?.id)
        let gain = decided.phases[1]
        #expect(gain.kind == .leanBulk && gain.ratePerWeek == 0.0025 && gain.start == day(35) && gain.weeks == 5)
        #expect(gain.id == PlannedPhase.stableID(start: day(35)))
        #expect(decided.phases[2].kind == .cut && decided.phases[2].start == day(70))
        #expect(decided.breakWeek == nil)
        #expect(ManagedPlan.keepCutting(decided, input: input(checkIns: said)) == nil)
    }

    @Test("One hungry week doesn't end it; two running do")
    func hunger() throws {
        let hungry = WeekAnswers(hunger: .allTheTime)
        let one = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [21: hungry]))))
        #expect(one.decision?.outcome == .carryOn)
        let two = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [14: hungry, 21: hungry]))))
        #expect(two.decision?.outcome == .slowGain && two.decision?.cause == .hunger)
        #expect(
            two.decision?.reason
                == "After this deload: 5 weeks of slow gain, then back to cutting. You've been hungry all the time two weeks running.")
        // Hungry again on the deload's own check-in, answered during it: two running after all.
        let again = try #require(
            ManagedPlan.update(one, input: input(today: 30, checkIns: weekly(through: 28, answers: [21: hungry, 28: hungry]))))
        #expect(again.decision?.outcome == .slowGain && again.decision?.cause == .hunger)
        #expect(again.phases.first?.end == day(34))
    }

    @Test("A skipped week leaves the run unknown, whether or not the deload's own check-in is in yet")
    func skippedWeek() throws {
        let hungry = WeekAnswers(hunger: .allTheTime)
        // Hungry on the 7th and 14th, nothing said on the 21st; the 28th's check-in not saved yet, then saved.
        let before = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 21, answers: [7: hungry, 14: hungry]))))
        #expect(before.decision?.outcome == .carryOn)
        let after = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [7: hungry, 14: hungry]))))
        #expect(after.decision?.outcome == .carryOn)
    }

    @Test("Wiped out two weeks running ends it")
    func tiredness() throws {
        let wiped = WeekAnswers(tiredness: .wipedOut)
        let one = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [21: wiped]))))
        #expect(one.decision?.outcome == .carryOn)
        let two = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [14: wiped, 21: wiped]))))
        #expect(two.decision?.outcome == .slowGain && two.decision?.cause == .tiredness)
        #expect(two.decision?.reason.hasSuffix("You've been wiped out two weeks running.") == true)
    }

    @Test("Strength falling ends it at the deload, and Keep cutting buys one block")
    func strength() throws {
        let falling = input(strength: .regressing)
        let decided = try #require(ManagedPlan.update(plan, input: falling))
        let decision = try #require(decided.decision)
        #expect(decision.outcome == .slowGain && decision.cause == .strength)
        #expect(decision.offersKeepCutting)
        #expect(decision.reason.hasSuffix("Your strength in Stadig Lift is falling."))
        #expect(decided.phases.first?.end == day(34))

        let kept = try #require(ManagedPlan.keepCutting(decided, input: falling))
        let cut = try #require(kept.phases.first)
        #expect(cut.kind == .cut && cut.start == start && cut.end == day(69) && cut.id == plan.phases.first?.id)
        #expect(kept.phases.dropFirst().first?.start == day(70))
        #expect(kept.decision?.outcome == .carryOn && kept.decision?.keptCutting == true)
        #expect(kept.decision?.offersKeepCutting == false)
        #expect(
            kept.decision?.reason == "After this deload: one more block of cutting, as you chose. Your strength in Stadig Lift is falling.")
        #expect(kept.headline == kept.decision?.reason)
        #expect(kept.id == plan.id && kept.created == plan.created)
        // Kept is kept: the rest of the deload changes nothing.
        #expect(ManagedPlan.update(kept, input: falling) == nil)
        #expect(ManagedPlan.update(kept, input: input(today: 31, strength: .regressing)) == nil)

        // Still falling at the next deload: the cut ends there, with the offer again.
        let next = try #require(ManagedPlan.update(kept, input: input(today: 63, strength: .regressing)))
        #expect(next.decision?.deload == DayRange(day(63), day(69)))
        #expect(next.decision?.outcome == .slowGain && next.decision?.cause == .strength)
        #expect(next.decision?.offersKeepCutting == true)
        #expect(next.phases.first?.end == day(69))
        #expect(next.phases.dropFirst().first?.kind == .leanBulk && next.phases.dropFirst().first?.start == day(70))
    }

    @Test("Keep cutting holds when Stadig Lift stretches the deload it was chosen in")
    func keptThroughAStretchedDeload() throws {
        let falling = input(strength: .regressing)
        let decided = try #require(ManagedPlan.update(plan, input: falling))
        let kept = try #require(ManagedPlan.keepCutting(decided, input: falling))
        // A trip during the deload, and Stadig Lift runs it to the 38th.
        let stretched = input(today: 30, deloads: [DayRange(day(28), day(38))], strength: .regressing)
        let held = try #require(ManagedPlan.update(kept, input: stretched))
        let decision = try #require(held.decision)
        #expect(decision.deload == DayRange(day(28), day(38)))
        #expect(decision.outcome == .carryOn && decision.keptCutting && decision.cause == .strength)
        #expect(!decision.offersKeepCutting)
        // Still one block past the deload's end, which lands on the Monday after the Sunday nearest
        // it (the 38th is a Thursday: the Sunday after, the 41st).
        let cut = try #require(held.phases.first)
        #expect(cut.start == start && cut.end == day(76) && cut.id == plan.phases.first?.id)
        #expect(held.phases.dropFirst().first?.start == day(77))
        #expect(ManagedPlan.update(held, input: stretched) == nil)
    }

    @Test("Keep cutting without a tape still forecasts a slow gain and another cut after it")
    func keepCuttingWithoutATape() throws {
        let falling = input(strength: .regressing, waist: nil)
        let decided = try #require(ManagedPlan.update(plan, input: falling))
        let kept = try #require(ManagedPlan.keepCutting(decided, input: falling))
        #expect(kept.phases.map(\.kind) == [.cut, .leanBulk, .cut])
        #expect(kept.phases.first?.end == day(69))
    }

    @Test("Calories too low at two check-ins running ends it; at one doesn't")
    func calories() throws {
        // Resting burn of 2,500 leaves 300 kcal under a 2,800 maintenance, short of the 550 a 0.5% cut needs.
        let low = try #require(ManagedPlan.update(plan, input: input(restingKcal: 2500)))
        #expect(low.decision?.outcome == .slowGain && low.decision?.cause == .calories)
        #expect(low.decision?.offersKeepCutting == true)
        #expect(low.decision?.reason.hasSuffix("Your calories can't go lower without going under your resting burn.") == true)
        let once = try #require(
            ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, expenditure: [14: 3200]), restingKcal: 2500)))
        #expect(once.decision?.outcome == .carryOn)
    }

    @Test("Logging slipping two weeks running ends it; one week doesn't")
    func logging() throws {
        let every = Set(DayRange(day(-28), day(28)).days)
        // Three days of seven logged in each of the two weeks before the deload, after full weeks.
        let slipped = every.subtracting((14...17).map(day)).subtracting((21...24).map(day))
        let two = try #require(ManagedPlan.update(plan, input: input(completeDays: slipped)))
        #expect(two.decision?.outcome == .slowGain && two.decision?.cause == .logging)
        #expect(two.decision?.offersKeepCutting == true)
        #expect(two.decision?.reason.hasSuffix("Logging has slipped the last two weeks.") == true)
        let one = try #require(ManagedPlan.update(plan, input: input(completeDays: every.subtracting((21...24).map(day)))))
        #expect(one.decision?.outcome == .carryOn)
        // Away for those two weeks, nothing was expected.
        let trip = LifeModePeriod(kind: .vacation, start: day(14), end: day(27), createdBy: .macroTrack)
        let away = try #require(
            ManagedPlan.update(plan, input: input(completeDays: every.subtracting(DayRange(day(14), day(27)).days), lifeModes: [trip])))
        #expect(away.decision?.outcome == .carryOn)
    }

    @Test("The third block always ends it, with no Keep cutting")
    func thirdBlock() throws {
        let decided = try #require(ManagedPlan.update(plan, input: input(today: 98)))
        let decision = try #require(decided.decision)
        #expect(decision.deload == DayRange(day(98), day(104)))
        #expect(decision.outcome == .slowGain && decision.cause == .length)
        #expect(!decision.offersKeepCutting)
        #expect(decision.reason.hasSuffix("That's three blocks of cutting, the most in a row."))
        #expect(decided.phases.first?.end == day(104))
        #expect(decided.phases.dropFirst().first?.kind == .leanBulk && decided.phases.dropFirst().first?.start == day(105))
        #expect(ManagedPlan.keepCutting(decided, input: input(today: 98)) == nil)
    }

    @Test("Two tapes under the line finish it: ten weeks of maintenance")
    func finishLine() throws {
        // The default line at 180 cm is 83 cm. Stadig Lift's latest tape is the second, from day 20,
        // and half a kilogram on the trend since puts the waist now just over the line: the two
        // tapes finish it all the same.
        var tapes = input(checkIns: weekly(through: 28, waists: [14: 82.5, 21: 82.8]), waist: 82.8)
        tapes.waistDay = day(20)
        tapes.trendKg = [day(20): 100, day(28): 100.5]
        #expect(!FinishLine.waistNowAtLine(tapes))
        let finished = try #require(ManagedPlan.update(plan, input: tapes))
        let decision = try #require(finished.decision)
        #expect(decision.outcome == .finish && decision.cause == .finishLine)
        #expect(decision.reason == "After this deload: 10 weeks of maintenance. You've reached your finish line.")
        #expect(!decision.offersKeepCutting)
        #expect(finished.phases.map(\.kind) == [.cut, .maintenance])
        #expect(finished.phases.first?.end == day(34))
        #expect(finished.phases.last?.range == DayRange(day(35), day(104)))

        // A damaged backup's tape of a waist nobody has isn't one: the cut goes on, where a centimetre would have ended it.
        for damaged in [-1e300, 0, 1e300] {
            let restored = try weekly(through: 28, waists: [14: 90, 28: 89]).map { checkIn in
                guard checkIn.day == day(28) else { return checkIn }
                var written = try #require(JSONSerialization.jsonObject(with: SystemJSON.encoder().encode(checkIn)) as? [String: Any])
                var tape = try #require(written["waist"] as? [String: Any])
                tape["cm"] = damaged
                written["waist"] = tape
                return try SystemJSON.decoder().decode(CheckIn.self, from: JSONSerialization.data(withJSONObject: written))
            }
            #expect(ManagedPlan.update(plan, input: input(checkIns: restored, waist: nil))?.decision?.outcome == .carryOn, "\(damaged)")
        }

        // One tape under the line, and today's back over it.
        let oneTape = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, waists: [14: 82.5]), waist: 83.4)))
        #expect(oneTape.decision?.outcome == .carryOn)

        // Stadig Lift's physique at its lean floor finishes it whatever the tape says.
        let floor = PhysiqueDirection(
            targets: .vTaper, fatLoss: 0, build: 0, buildRegions: [], atLeanFloor: true, waistToHeight: nil, bodyFatPercent: 9,
            normalizedFFMI: nil, ffmiBand: nil)
        let lean = try #require(ManagedPlan.update(plan, input: input(physique: floor)))
        #expect(lean.decision?.outcome == .finish && lean.decision?.cause == .finishLine)
    }

    @Test("Tapes under the line before a bulk, or before one back over it, don't finish a cut")
    func oldTapesDontFinish() throws {
        // Two tapes under the line 200 days back, then a bulk, and 92 cm today.
        var bulk = checkIn(-150)
        bulk.kcal = 3100
        let old = [checkIn(-207, waist: 82.5), checkIn(-200, waist: 82.8), bulk]
        let bulked = input(checkIns: old + weekly(through: 28))
        #expect(!FinishLine.reached(bulked))
        #expect(ManagedPlan.update(plan, input: bulked)?.decision?.outcome == .carryOn)
        #expect(ManagedPlan.recommend(bulked).isManaged, "a managed plan is still on offer")
        // Under, under, then 86 cm.
        let backOver = input(checkIns: weekly(through: 28, waists: [14: 82.5, 21: 82.8]), waist: 86)
        #expect(!FinishLine.reached(backOver))
        #expect(ManagedPlan.update(plan, input: backOver)?.decision?.outcome == .carryOn)
    }

    @Test("With no tape, body fat at its line finishes a cut, and a slow gain; over it, the cut carries on")
    func bodyFatFinishes() throws {
        // 13% against a man's 14% line, and nothing taped.
        let atLine = input(waist: nil, bodyFat: 13)
        let finished = try #require(ManagedPlan.update(plan, input: atLine))
        #expect(finished.decision?.outcome == .finish && finished.decision?.cause == .finishLine)
        #expect(finished.phases.map(\.kind) == [.cut, .maintenance])
        #expect(ManagedPlan.update(finished, input: atLine) == nil)

        let gaining = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [21: saidNo]))))
        let ended = try #require(
            ManagedPlan.update(gaining, input: input(today: 63, checkIns: weekly(through: 63, answers: [21: saidNo]), waist: nil, bodyFat: 13)))
        #expect(ended.decision?.outcome == .finish && ended.decision?.cause == .finishLine)
        #expect(ended.phases.map(\.kind) == [.cut, .leanBulk, .maintenance])

        let over = try #require(ManagedPlan.update(plan, input: input(waist: nil, bodyFat: 18)))
        #expect(over.decision?.outcome == .carryOn)
    }

    @Test("The newest tape alone under the line finishes a cut, or a slow gain, at its decision")
    func newestTapeFinishes() throws {
        // Today's tape, the only one under the line.
        let today = input(waist: 82.8)
        #expect(!FinishLine.reached(today))
        let finished = try #require(ManagedPlan.update(plan, input: today))
        let decision = try #require(finished.decision)
        #expect(decision.outcome == .finish && decision.cause == .finishLine)
        #expect(decision.reason == "After this deload: 10 weeks of maintenance. You've reached your finish line.")
        #expect(finished.phases.map(\.kind) == [.cut, .maintenance])
        #expect(finished.phases.last?.range == DayRange(day(35), day(104)))
        #expect(ManagedPlan.update(finished, input: today) == nil)

        // A check-in's tape taken after Stadig Lift's latest is the newest.
        var checkedIn = input(checkIns: weekly(through: 28, waists: [28: 82.8]), waist: 84)
        checkedIn.waistDay = day(20)
        #expect(ManagedPlan.update(plan, input: checkedIn)?.decision?.outcome == .finish)

        // The slow gain's deload finishes the same way, rather than cutting again.
        let gaining = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [21: saidNo]))))
        let atLine = input(today: 63, checkIns: weekly(through: 63, answers: [21: saidNo]), waist: 82.8)
        let ended = try #require(ManagedPlan.update(gaining, input: atLine))
        #expect(ended.decision?.outcome == .finish && ended.decision?.cause == .finishLine)
        #expect(ended.phases.map(\.kind) == [.cut, .leanBulk, .maintenance])
    }

    @Test("A tape under the line, then a later one back over it: the cut carries on")
    func backOverTheLine() throws {
        // Stadig Lift's tape today is the later one.
        let lift = input(checkIns: weekly(through: 28, waists: [21: 82.5]), waist: 83.4)
        #expect(ManagedPlan.update(plan, input: lift)?.decision?.outcome == .carryOn)
        // A check-in's tape is the later one.
        var checkedIn = input(checkIns: weekly(through: 28, waists: [28: 83.4]), waist: 82.5)
        checkedIn.waistDay = day(13)
        #expect(ManagedPlan.update(plan, input: checkedIn)?.decision?.outcome == .carryOn)
    }

    @Test("A tape 13 days old reads as the waist now: moved by the trend since, or as it is without one")
    func waistNow() throws {
        // Stadig Lift's tape of 83.8 from day 15, and a kilogram off the trend since.
        var old = input(waist: 83.8)
        old.waistDay = day(15)
        #expect(ManagedPlan.update(plan, input: old)?.decision?.outcome == .carryOn)
        old.trendKg = [day(15): 101, day(28): 100]
        #expect(abs((FinishLine.waistNow(old) ?? 0) - 82.8) < 1e-9)
        let finished = try #require(ManagedPlan.update(plan, input: old))
        #expect(finished.decision?.outcome == .finish && finished.decision?.cause == .finishLine)
        // The trend on only one of the two days: the tape as it is.
        old.trendKg = [day(28): 100]
        #expect(FinishLine.waistNow(old) == 83.8)
    }

    @Test("Two check-ins on one day with different tapes read the same in either order: the newer's")
    func sameDayCheckIns() {
        let under = checkIn(28, waist: 82.5)
        var over = checkIn(28, waist: 83.6)
        over.updatedAt = under.updatedAt.addingTimeInterval(60)
        func decided(_ checkIns: [CheckIn]) -> PlanDecision.Outcome? {
            // Stadig Lift's own tape is older than either.
            var both = input(checkIns: weekly(through: 21) + checkIns, waist: 84)
            both.waistDay = day(13)
            return ManagedPlan.update(plan, input: both)?.decision?.outcome
        }
        #expect(decided([under, over]) == .carryOn && decided([over, under]) == .carryOn)
        var newer = under
        newer.updatedAt = over.updatedAt.addingTimeInterval(60)
        #expect(decided([newer, over]) == .finish && decided([over, newer]) == .finish)
    }

    @Test("A No during the deload changes a carry-on")
    func noDuringTheDeload() throws {
        let carried = try #require(ManagedPlan.update(plan, input: input()))
        #expect(carried.decision?.outcome == .carryOn)
        let said = input(today: 30, checkIns: weekly(through: 28, answers: [28: saidNo]))
        let changed = try #require(ManagedPlan.update(carried, input: said))
        #expect(changed.decision?.deload == DayRange(day(28), day(34)))
        #expect(changed.decision?.outcome == .slowGain && changed.decision?.cause == .keepGoing)
        #expect(changed.phases.first?.end == day(34))
        #expect(changed.phases.dropFirst().first?.kind == .leanBulk && changed.phases.dropFirst().first?.start == day(35))
        // Too close to the deload's end for a week at maintenance: the deload is one.
        #expect(changed.breakWeek == nil)
        #expect(ManagedPlan.update(changed, input: said) == nil)
    }

    @Test("A No three weeks before the deload is a week at maintenance now, then the slow gain")
    func noFarFromTheDeload() throws {
        let said = weekly(through: 7, answers: [7: saidNo])
        let now = input(today: 7, checkIns: said)
        let breaking = try #require(ManagedPlan.update(plan, input: now))
        #expect(breaking.breakWeek == DayRange(day(7), day(13)))
        #expect(breaking.phases == plan.phases)
        #expect(breaking.decision == nil)
        #expect(ManagedPlan.update(breaking, input: now) == nil)
        #expect(ManagedPlan.update(breaking, input: input(today: 9, checkIns: said)) == nil)

        let held = targets(on: 9, plan: breaking, checkIn: said.last)
        #expect(held.mode == .dietBreak && held.kcal == 2800)
        #expect(
            held.note == "A week at maintenance, since you said you couldn't keep going. The cut carries on to its next decision, then a slow gain.")
        // The week after, the cut's own numbers again; and without the break week, the cut's all along.
        #expect(targets(on: 14, plan: breaking, checkIn: said.last).kcal == 2050)
        #expect(targets(on: 9, plan: plan, checkIn: said.last).mode == .phase)

        let decided = try #require(ManagedPlan.update(breaking, input: input(checkIns: weekly(through: 28, answers: [7: saidNo]))))
        #expect(decided.decision?.outcome == .slowGain && decided.decision?.cause == .keepGoing)
        #expect(decided.phases.first?.end == day(34))
        #expect(decided.breakWeek == DayRange(day(7), day(13)))
    }

    @Test("a No on Sunday makes next Monday to Sunday the week at maintenance")
    func noOnSunday() throws {
        // Sunday's check-in is dated Monday, and the next decision is more than two weeks off.
        let said = weekly(through: 7, answers: [7: saidNo])
        let sunday = try #require(ManagedPlan.update(plan, input: input(today: 6, checkIns: said)))
        #expect(sunday.breakWeek == DayRange(day(7), day(13)))
        let wednesday = try #require(ManagedPlan.update(plan, input: input(today: 9, checkIns: said)))
        #expect(wednesday.breakWeek == DayRange(day(9), day(15)))
        // Taken back before Monday, it's no week at all.
        let yes = weekly(through: 7, answers: [7: WeekAnswers(keepGoing: .yes)])
        #expect(ManagedPlan.update(sunday, input: input(today: 6, checkIns: yes))?.breakWeek == nil)
    }

    @Test("a No given on Sunday counts toward the next decision, not the one whose week ends that day")
    func noOnSundayAfterADecision() throws {
        // A cut from Nov 2, its deload Dec 7-13 and the next on Jan 11.
        let cutStart = day(-35)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: cutStart), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: cutStart)
        let earlier = PhasePlan(
            phases: [cut], headline: "", reasons: [], confidence: nil, arc: "", created: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 2_000), managed: true, goals: [.leaner])
        let deloads = [DayRange(day(0), day(6)), DayRange(day(35), day(41))]
        let before = [-14, -7, 0].map { checkIn($0) }
        let carried = try #require(ManagedPlan.update(earlier, input: input(today: 6, checkIns: before, deloads: deloads)))
        #expect(carried.decision?.deload == DayRange(day(0), day(6)) && carried.decision?.outcome == .carryOn)

        let said = before + [checkIn(7, answers: saidNo)]
        // The deload week ends today: Monday's No isn't one of its answers, so it stays a carry-on, and
        // with the next decision weeks off the No makes next week the week at maintenance.
        let sunday = try #require(ManagedPlan.update(carried, input: input(today: 6, checkIns: said, deloads: deloads)))
        #expect(sunday.decision == carried.decision && sunday.phases == carried.phases)
        #expect(sunday.breakWeek == DayRange(day(7), day(13)))
        // And on Monday the next decision week is weeks off, so nothing is decided yet; the No stands for it.
        let monday = ManagedPlan.update(carried, input: input(today: 7, checkIns: said, deloads: deloads))
        #expect(monday?.decision == carried.decision && monday?.phases == carried.phases)
    }

    @Test("Sunday's check-in paces the cut that starts on Monday")
    func sundayPacesMonday() throws {
        let rest = PlannedPhase(id: PlannedPhase.stableID(start: day(-14)), kind: .maintenance, ratePerWeek: 0, weeks: 3, start: day(-14))
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: day(7)), kind: .cut, ratePerWeek: -0.002, weeks: 15, start: day(7))
        let next = PhasePlan(
            phases: [rest, cut], headline: "", reasons: [], confidence: nil, arc: "", created: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 2_000), managed: true, goals: [.leaner])
        let made = input(today: 6, checkIns: [checkIn(7)])
        let paced = try #require(ManagedPlan.update(next, input: made))
        #expect(paced.phases[1].ratePerWeek == ManagedPlan.paced(cut, input: made))
        #expect(paced.phases[1].ratePerWeek != -0.002)
        #expect(paced.phases[0] == rest)
        // Without a check-in dated for it, Sunday leaves the cut's own rate.
        #expect(ManagedPlan.update(next, input: input(today: 6, checkIns: [])) == nil)
        #expect(ManagedPlan.checkInPhase(next, on: day(7), input: made)?.ratePerWeek == paced.phases[1].ratePerWeek)
        #expect(ManagedPlan.checkInPhase(next, on: day(6), input: made)?.kind == .maintenance)
    }

    @Test("A No taken back takes its week at maintenance with it, keeping the days already eaten at it")
    func noTakenBack() throws {
        let breaking = try #require(ManagedPlan.update(plan, input: input(today: 7, checkIns: weekly(through: 7, answers: [7: saidNo]))))
        #expect(breaking.breakWeek == DayRange(day(7), day(13)))
        let yes = weekly(through: 7, answers: [7: WeekAnswers(keepGoing: .yes)])
        // Changed to Yes the same day: no week at maintenance at all.
        let sameDay = try #require(ManagedPlan.update(breaking, input: input(today: 7, checkIns: yes)))
        #expect(sameDay.breakWeek == nil)
        #expect(targets(on: 7, plan: sameDay, checkIn: yes.last).mode == .phase)
        #expect(ManagedPlan.update(sameDay, input: input(today: 7, checkIns: yes)) == nil)
        // Two days in: the two at maintenance stay as they were, and the cut's numbers are back today.
        let later = try #require(ManagedPlan.update(breaking, input: input(today: 9, checkIns: yes)))
        #expect(later.breakWeek == DayRange(day(7), day(8)))
        #expect(targets(on: 8, plan: later, checkIn: yes.last).mode == .dietBreak)
        #expect(targets(on: 9, plan: later, checkIn: yes.last).mode == .phase)
        #expect(ManagedPlan.update(later, input: input(today: 9, checkIns: yes)) == nil)
        // Skipped rather than changed: the No's week stands only while the No does.
        let cleared = weekly(through: 7)
        #expect(ManagedPlan.update(breaking, input: input(today: 7, checkIns: cleared))?.breakWeek == nil)
    }

    @Test("After the deload's decision to stop, its note says what follows, not that the cut resumes")
    func deloadNoteAfterTheDecision() throws {
        let said = weekly(through: 28, answers: [21: saidNo])
        let decided = try #require(ManagedPlan.update(plan, input: input(checkIns: said)))
        #expect(decided.decision?.outcome == .slowGain)
        let deload = Targets.today(
            day: day(30), assessing: false, plan: decided, override: nil, maintenance: estimate, checkIn: said.last, weightKg: 100,
            restingKcal: 1955, heightCm: 180, waistToHeight: nil, life: LifeModeEffects(), deload: true)
        #expect(
            deload.note == "Deload week, so calories go back to maintenance. A stalled scale now is water and expected; then a slow gain starts.")
        // Carried on, the cut resumes after it.
        let carried = try #require(ManagedPlan.update(plan, input: input()))
        let resumes = Targets.today(
            day: day(30), assessing: false, plan: carried, override: nil, maintenance: estimate, checkIn: said.last, weightKg: 100,
            restingKcal: 1955, heightCm: 180, waistToHeight: nil, life: LifeModeEffects(), deload: true)
        #expect(resumes.note.hasSuffix("; the cut resumes next week."))
    }

    @Test("A No early in a mini-cut is a week at maintenance too; near its end, it runs out")
    func noInAMiniCut() throws {
        let mini = PlannedPhase(id: PlannedPhase.stableID(start: start), kind: .miniCut, ratePerWeek: -0.015, weeks: 6, start: start)
        let short = PhasePlan(phases: [mini], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        let early = try #require(ManagedPlan.update(short, input: input(today: 7, checkIns: weekly(through: 7, answers: [7: saidNo]))))
        #expect(early.breakWeek == DayRange(day(7), day(13)))
        // Two weeks before its last week, where it's decided, is too close, as it is before a cut's deload.
        #expect(ManagedPlan.update(short, input: input(today: 21, checkIns: weekly(through: 21, answers: [21: saidNo]))) == nil)
        #expect(ManagedPlan.update(short, input: input(today: 28, checkIns: weekly(through: 28, answers: [28: saidNo]))) == nil)
    }

    /// A managed 6-week mini-cut from `start`, ending in Stadig Lift's deload (days 35 to 41), then
    /// maintenance at the finish line.
    var miniCutPlan: PhasePlan {
        let mini = PlannedPhase(id: PlannedPhase.stableID(start: start), kind: .miniCut, ratePerWeek: -0.015, weeks: 6, start: start)
        let after = day(42)
        let rest = PlannedPhase(id: PlannedPhase.stableID(start: after), kind: .maintenance, ratePerWeek: 0, weeks: 10, start: after)
        return PhasePlan(
            phases: [mini, rest], headline: "", reasons: [], confidence: nil, arc: "", created: Date(timeIntervalSince1970: 1_000),
            updatedAt: Date(timeIntervalSince1970: 2_000), managed: true, goals: [.leaner])
    }

    var miniCutDeload: DayRange { DayRange(day(35), day(41)) }

    @Test("Two tapes under the line at a mini-cut's deload finish it: ten weeks of maintenance")
    func miniCutFinishes() throws {
        // Tapes of 82.5 the day before the 28th's check-in and 82.8 today, under the 83 cm line.
        let tapes = input(today: 35, checkIns: weekly(through: 35, waists: [28: 82.5]), deloads: [miniCutDeload], waist: 82.8)
        let plan = miniCutPlan
        #expect(ManagedPlan.update(plan, input: input(today: 34, deloads: [miniCutDeload], waist: 82.8)) == nil)
        let finished = try #require(ManagedPlan.update(plan, input: tapes))
        let decision = try #require(finished.decision)
        #expect(decision.deload == miniCutDeload)
        #expect(decision.outcome == .finish && decision.cause == .finishLine)
        #expect(decision.reason == "After this deload: 10 weeks of maintenance. You've reached your finish line.")
        #expect(!decision.offersKeepCutting)
        #expect(finished.phases.map(\.kind) == [.miniCut, .maintenance])
        #expect(finished.phases.first?.end == day(41) && finished.phases.first?.id == plan.phases.first?.id)
        #expect(finished.phases.last?.range == DayRange(day(42), day(111)))
        #expect(finished.id == plan.id && finished.created == plan.created)
        // Decided once: again today, and later in the week.
        #expect(ManagedPlan.update(finished, input: tapes) == nil)
        #expect(
            ManagedPlan.update(finished, input: input(today: 38, checkIns: weekly(through: 35, waists: [28: 82.5]), deloads: [miniCutDeload])) == nil)
    }

    @Test("Short of the line at a mini-cut's deload: a slow gain, then back to cutting")
    func miniCutFallsShort() throws {
        // A centimetre over the line.
        let short = input(today: 35, deloads: [miniCutDeload], waist: 84)
        let decided = try #require(ManagedPlan.update(miniCutPlan, input: short))
        let decision = try #require(decided.decision)
        #expect(decision.deload == miniCutDeload)
        #expect(decision.outcome == .slowGain && decision.cause == .none)
        #expect(decision.reason == "After this deload: 5 weeks of slow gain, then back to cutting.")
        #expect(!decision.offersKeepCutting)
        #expect(ManagedPlan.keepCutting(decided, input: short) == nil)
        try #require(decided.phases.count >= 3)
        #expect(decided.phases[0].kind == .miniCut && decided.phases[0].end == day(41))
        #expect(decided.phases[1].kind == .leanBulk && decided.phases[1].range == DayRange(day(42), day(76)))
        // The centimetre left, and half a kilogram to spare, takes two weeks of loss and one at maintenance.
        #expect(decided.phases[2].kind == .miniCut && decided.phases[2].start == day(77) && decided.phases[2].weeks == 3)
        #expect(ManagedPlan.update(decided, input: short) == nil)
    }

    @Test("The newest tape alone under the line finishes a mini-cut; one back over it is a slow gain")
    func miniCutNewestTape() throws {
        let plan = miniCutPlan
        // Today's tape, the only one under the line.
        let atLine = input(today: 35, deloads: [miniCutDeload], waist: 82.8)
        let finished = try #require(ManagedPlan.update(plan, input: atLine))
        #expect(finished.decision?.outcome == .finish && finished.decision?.cause == .finishLine)
        #expect(finished.decision?.reason == "After this deload: 10 weeks of maintenance. You've reached your finish line.")
        #expect(finished.phases.map(\.kind) == [.miniCut, .maintenance])
        #expect(finished.phases.last?.range == DayRange(day(42), day(111)))
        #expect(ManagedPlan.update(finished, input: atLine) == nil)

        // Under the line at the check-in a week ago, over it today.
        let over = input(today: 35, checkIns: weekly(through: 35, waists: [28: 82.5]), deloads: [miniCutDeload], waist: 83.4)
        let short = try #require(ManagedPlan.update(plan, input: over))
        let decision = try #require(short.decision)
        #expect(decision.outcome == .slowGain && decision.cause == .none)
        #expect(short.phases.dropFirst().first?.kind == .leanBulk)
    }

    @Test("Without Stadig Lift, or under four weeks, a mini-cut is decided in its last seven days")
    func shortMiniCutAlone() throws {
        let mini = PlannedPhase(id: PlannedPhase.stableID(start: start), kind: .miniCut, ratePerWeek: -0.015, weeks: 3, start: start)
        let three = PhasePlan(phases: [mini], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        #expect(ManagedPlan.update(three, input: input(today: 13, deloads: [])) == nil)
        let decided = try #require(ManagedPlan.update(three, input: input(today: 14, deloads: [])))
        #expect(decided.decision?.deload == DayRange(day(14), day(20)))
        #expect(decided.decision?.outcome == .slowGain)
        #expect(decided.decision?.reason == "After this week: 5 weeks of slow gain, then back to cutting.")
        #expect(decided.phases.first?.end == day(20) && decided.phases.dropFirst().first?.start == day(21))
        // Stadig Lift's deload running into a short mini-cut's last week is its block's, not the mini-cut's.
        let overlapping = try #require(ManagedPlan.update(three, input: input(today: 14, deloads: [DayRange(day(18), day(24))])))
        #expect(overlapping.decision?.deload == DayRange(day(14), day(20)))
    }

    @Test("A managed mini-cut's last week is at maintenance; a manual one's isn't")
    func miniCutEndsAtMaintenance() {
        // Without Stadig Lift's deload, the 6-week mini-cut's own last seven days.
        let last = targets(on: 35, plan: miniCutPlan, checkIn: nil)
        #expect(last.mode == .dietBreak && last.kcal == 2800)
        #expect(last.note == "The mini-cut's last week is at maintenance, so the scale and the tape show where it left you before what comes next.")
        #expect(targets(on: 41, plan: miniCutPlan, checkIn: nil).mode == .dietBreak)
        #expect(targets(on: 34, plan: miniCutPlan, checkIn: nil).mode == .phase)
        // The week after is maintenance's own.
        #expect(targets(on: 42, plan: miniCutPlan, checkIn: nil).mode == .phase)
        // Today's line asks the same, so it says which week this is rather than a diet break's.
        #expect([34, 35, 41, 42].map { ManagedPlan.miniCutEnds(miniCutPlan, on: day($0)) } == [false, true, true, false])
        // Chosen by hand (Choose a different phase, Until your trip), it loses to its last day.
        var manual = miniCutPlan
        manual.managed = nil
        #expect(targets(on: 35, plan: manual, checkIn: nil).mode == .phase)
        #expect(!ManagedPlan.miniCutEnds(manual, on: day(35)) && !ManagedPlan.miniCutEnds(nil, on: day(35)))
        // A cut's last week is a cut's, at its own calories.
        #expect(!ManagedPlan.miniCutEnds(plan, on: day(104)))
        // With Stadig Lift's deload as that week, the mini-cut's note, not a cut's coming back.
        let deload = Targets.today(
            day: day(35), assessing: false, plan: miniCutPlan, override: nil, maintenance: estimate, checkIn: nil, weightKg: 100,
            restingKcal: 1955, heightCm: 180, waistToHeight: nil, life: LifeModeEffects(), deload: true)
        #expect(deload.mode == .dietBreak && deload.note == last.note)
    }

    @Test("A short managed mini-cut is decided after its loss, by the waist now")
    func shortMiniCutAfterItsLoss() throws {
        // Two weeks without Stadig Lift: one losing, then one at maintenance, where it's decided.
        let mini = PlannedPhase(id: PlannedPhase.stableID(start: start), kind: .miniCut, ratePerWeek: -0.015, weeks: 2, start: start)
        let two = PhasePlan(phases: [mini], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        #expect(targets(on: 6, plan: two, checkIn: nil).mode == .phase)
        #expect(targets(on: 7, plan: two, checkIn: nil).mode == .dietBreak)
        // A tape of 84 on its first day, and 1.3 kg off the trend in its losing week.
        func on(_ today: Int) -> ManagedInput {
            var tape = input(today: today, deloads: [], waist: 84)
            tape.waistDay = day(0)
            tape.trendKg = [day(0): 100, day(6): 98.9, day(7): 98.7]
            return tape
        }
        #expect(ManagedPlan.update(two, input: on(6)) == nil)
        let decided = try #require(ManagedPlan.update(two, input: on(7)))
        #expect(decided.decision?.deload == DayRange(day(7), day(13)))
        #expect(decided.decision?.outcome == .finish && decided.decision?.cause == .finishLine)
        #expect(decided.phases.map(\.kind) == [.miniCut, .maintenance])
    }

    @Test("Without Stadig Lift, decisions come every five weeks")
    func everyFiveWeeks() throws {
        #expect(ManagedPlan.update(plan, input: input(today: 21, deloads: [])) == nil)
        let decided = try #require(ManagedPlan.update(plan, input: input(deloads: [])))
        #expect(decided.decision?.deload == DayRange(day(28), day(34)))
        #expect(decided.decision?.outcome == .carryOn)
        // There's no deload to speak of.
        #expect(decided.decision?.reason == "After this week: another block of cutting.")
        #expect(decided.phases.first?.end == day(104))
        // The decision week isn't a deload: the cut's numbers hold through it.
        let week = targets(on: 30, plan: decided, checkIn: weekly(through: 28).last)
        #expect(week.mode == .phase && week.kcal == 2050)
    }

    @Test("A deload that moves after the decision is decided again for its new week")
    func movedDeload() throws {
        let decided = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [21: saidNo]))))
        #expect(decided.phases.first?.end == day(34))
        let moved = [DayRange(day(28), day(38))]
        // Midweek, and on the day the slow gain was to start.
        for today in [30, 35] {
            let now = input(today: today, checkIns: weekly(through: today, answers: [21: saidNo]), deloads: moved)
            let again = try #require(ManagedPlan.update(decided, input: now))
            #expect(again.decision?.deload == DayRange(day(28), day(38)))
            #expect(again.decision?.outcome == .slowGain && again.decision?.cause == .keepGoing)
            try #require(again.phases.count >= 2)
            // The deload ends on a Thursday, so the cut runs on to the Sunday after it, six whole weeks.
            #expect(again.phases[0].end == day(41) && again.phases[0].weeks == 6 && again.phases[0].endedEarly == nil)
            #expect(again.phases[1].kind == .leanBulk && again.phases[1].start == day(42))
            #expect(ManagedPlan.update(again, input: now) == nil)
        }
    }

    @Test("Weekly check-ins made late still count as two weeks running")
    func lateCheckIns() throws {
        let hungry = WeekAnswers(hunger: .allTheTime)
        var late = weekly(through: 28, on: [0, 7, 15, 21, 28], answers: [15: hungry, 21: hungry])
        // The 21st checked in twice: the newer copy, with the answers, is the one that counts.
        var older = checkIn(21)
        older.updatedAt = day(21).date().addingTimeInterval(-60)
        late.insert(older, at: 4)
        let decided = try #require(ManagedPlan.update(plan, input: input(checkIns: late)))
        #expect(decided.decision?.outcome == .slowGain && decided.decision?.cause == .hunger)
    }

    @Test("Two copies decide the same")
    func twoDevices() throws {
        let said = input(checkIns: weekly(through: 28, answers: [21: saidNo]))
        var copy = plan
        copy.updatedAt = plan.updatedAt.addingTimeInterval(-3_600)
        let a = try #require(ManagedPlan.update(plan, input: said))
        var b = try #require(ManagedPlan.update(copy, input: said))
        #expect(a.updatedAt > plan.updatedAt)
        b.updatedAt = a.updatedAt
        #expect(a == b)
        #expect(ManagedPlan.update(a, input: said) == nil)
        #expect(ManagedPlan.update(b, input: said) == nil)
    }

    @Test("The slow gain's deload starts the next cut, paced by the waist")
    func cutAgain() throws {
        let gaining = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [21: saidNo]))))
        let next = try #require(ManagedPlan.update(gaining, input: input(today: 63, checkIns: weekly(through: 63, answers: [21: saidNo]))))
        let decision = try #require(next.decision)
        #expect(decision.deload == DayRange(day(63), day(69)))
        #expect(decision.outcome == .cutAgain && decision.cause == .none)
        #expect(decision.reason == "After this deload: back to cutting, at about 0.75% a week.")
        try #require(next.phases.count >= 3)
        #expect(next.phases.prefix(3).map(\.kind) == [.cut, .leanBulk, .cut])
        #expect(next.phases[1].range == DayRange(day(35), day(69)))
        #expect(next.phases[2].start == day(70) && next.phases[2].ratePerWeek == -0.0075)
    }

    @Test("Measured maintenance 250 kcal under the formula makes the slow gain a reverse diet")
    func reverse() throws {
        let decided = try #require(ManagedPlan.update(plan, input: input(checkIns: weekly(through: 28, answers: [21: saidNo]), formula: 3100)))
        let block = try #require(decided.phases.dropFirst().first)
        #expect(block.kind == .reverseDiet && block.ratePerWeek == 0.001 && block.weeks == 5 && block.start == day(35))
        #expect(
            decided.decision?.reason == "After this deload: 5 weeks of reverse diet, then back to cutting. You said you couldn't keep going.")
    }

    @Test("A manual plan is left alone")
    func manual() {
        var manual = plan
        manual.managed = nil
        #expect(ManagedPlan.update(manual, input: input(strength: .regressing)) == nil)
        #expect(ManagedPlan.update(manual, input: input(today: 7, checkIns: weekly(through: 7, answers: [7: saidNo]))) == nil)
        var offered = manual
        offered.decision = PlanDecision(deload: DayRange(day(28), day(34)), outcome: .slowGain, cause: .strength, reason: "")
        #expect(ManagedPlan.keepCutting(offered, input: input()) == nil)
    }

    @Test("a decision for a deload off the weeks lands on the Monday nearest its end")
    func offTheWeeks() throws {
        let falling = { (deload: DayRange, today: Int) in self.input(today: today, deloads: [deload], strength: .regressing) }
        // Wednesday to Tuesday and Thursday to Wednesday end the Sunday before; Friday to Thursday, the one after.
        for (first, ends, lands) in [(2, 6, 7), (3, 6, 7), (4, 13, 14)] {
            let now = falling(DayRange(day(first), day(first + 6)), first)
            let decided = try #require(ManagedPlan.update(plan, input: now))
            let cut = try #require(decided.phases.first)
            #expect(decided.decision?.outcome == .slowGain)
            #expect(cut.kind == .cut && cut.end == day(ends) && cut.end.weekday == .sunday)
            #expect(decided.phases.dropFirst().first?.start == day(lands))
        }
    }

    @Test("Keep cutting after a decision on a deload off the weeks finds the cut and runs it a block past the landing")
    func keepCuttingOffTheWeeks() throws {
        let now = input(today: 2, deloads: [DayRange(day(2), day(8))], strength: .regressing)
        let decided = try #require(ManagedPlan.update(plan, input: now))
        #expect(decided.phases.first?.end == day(6))
        let kept = try #require(ManagedPlan.keepCutting(decided, input: now))
        #expect(kept.phases.first?.end == day(6 + ManagedPlan.blockWeeks(now) * 7))
    }

    @Test("a grid week moved by up to three days isn't decided twice")
    func movedGridWeek() throws {
        let begun = Day(year: 2026, month: 11, day: 10)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: begun), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: begun)
        let rest = cut.end.adding(days: 1)
        let maintenance = PlannedPhase(id: PlannedPhase.stableID(start: rest), kind: .maintenance, ratePerWeek: 0, weeks: 10, start: rest)
        var old = PhasePlan(phases: [cut, maintenance], headline: "", reasons: [], confidence: nil, arc: "", managed: true, goals: [.leaner])
        let oldWeek = DayRange(Day(year: 2026, month: 12, day: 8), Day(year: 2026, month: 12, day: 14))
        old.decision = PlanDecision(deload: oldWeek, outcome: .carryOn, cause: .none, reason: "After this week: another block of cutting.")
        let today = Day(year: 2026, month: 12, day: 10)
        let moved = try #require(old.onWeeks(today: today))
        let now = input(today: today.days(until: start) * -1, checkIns: [], deloads: [])
        #expect(ManagedPlan.decisionWeek(for: moved.phases[0], input: now) == DayRange(start, day(6)))
        #expect((ManagedPlan.update(moved, input: now) ?? moved).decision == old.decision)
    }
}
