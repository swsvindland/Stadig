import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

@Suite("Phases on the weeks")
struct PlanWeeksTests {
    func day(_ year: Int, _ month: Int, _ day: Int) -> Day { Day(year: year, month: month, day: day) }

    func plan(_ phases: [PlannedPhase], managed: Bool) -> PhasePlan {
        PhasePlan(
            phases: phases, headline: "headline", reasons: ["why"], confidence: nil, arc: "arc", created: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 100), managed: managed ? true : nil,
            decision: managed
                ? PlanDecision(deload: DayRange(day(2026, 12, 9), day(2026, 12, 15)), outcome: .carryOn, cause: .keepGoing, reason: "Keep cutting.")
                : nil)
    }

    @Test("a phase from midweek ends on the nearest Sunday; from a Monday, whole weeks")
    func snapped() {
        let thursday = PlannedPhase.snapped(.cut, weeks: 8, start: day(2026, 12, 10))
        #expect(thursday.end == day(2027, 1, 31) && thursday.endedEarly == thursday.end)  // Wednesday Feb 3, three days early
        let sunday = PlannedPhase.snapped(.reverseDiet, weeks: 5, start: day(2026, 12, 13))
        #expect(sunday.end == day(2027, 1, 17))  // a day over its five weeks
        let monday = PlannedPhase.snapped(.cut, weeks: 4, start: day(2026, 12, 14))
        #expect(monday.end == day(2027, 1, 10) && monday.endedEarly == nil && monday.weeks == 4)
        #expect(thursday.weeksNote?.contains("starts on a Monday") == true && monday.weeksNote == nil)
        #expect(thursday.weeksNote == "This cut runs to Sunday, January 31, so the next phase starts on a Monday.")
    }

    @Test("the owner's plan: a reverse diet saved to end on a Tuesday ends Sunday, and the cut starts Monday")
    func ownersPlanOnTheWeeks() throws {
        // Managed: reverse diet Nov 3 to Dec 15, a cut Dec 16 to Jan 26 (6 weeks), a lean bulk from Jan 27 for 5 weeks.
        let plan = plan(
            [
                ManagedPlan.phase(.reverseDiet, rate: 0.001, from: day(2026, 11, 3), through: day(2026, 12, 15)),
                ManagedPlan.phase(.cut, rate: -0.0075, from: day(2026, 12, 16), through: day(2027, 1, 26)),
                ManagedPlan.phase(.leanBulk, rate: 0.0025, from: day(2027, 1, 27), through: day(2027, 3, 2)),
            ], managed: true)
        let today = day(2026, 12, 13)
        let moved = try #require(plan.onWeeks(today: today))
        #expect(moved.phases[0].end == day(2026, 12, 13) && moved.phases[0].id == plan.phases[0].id)
        #expect(moved.phases[1].start == day(2026, 12, 14) && moved.phases[1].end == day(2027, 1, 24))
        #expect(moved.phases[2].start == day(2027, 1, 25) && moved.phases[2].end == day(2027, 2, 28))
        #expect(moved.phases.dropFirst().allSatisfy { $0.id == PlannedPhase.stableID(start: $0.start) })
        #expect(moved.phases[1].kind == .cut && moved.phases[1].ratePerWeek == -0.0075)
        #expect(moved.decision == plan.decision && moved.headline == plan.headline && moved.reasons == plan.reasons)
        #expect(moved.updatedAt == plan.updatedAt.addingTimeInterval(0.001))
        #expect(moved.onWeeks(today: today) == nil)
    }

    @Test("a plan the person runs: the phase in force ends on its nearest Sunday, never before today, and the rest follow on Mondays")
    func ownPlanOnTheWeeks() throws {
        // A cut from Wednesday Nov 4 for 8 weeks (ends Tuesday Dec 29), then 4 weeks of maintenance.
        let plan = plan(
            [
                PlannedPhase(kind: .cut, ratePerWeek: -0.005, weeks: 8, start: day(2026, 11, 4)),
                PlannedPhase(kind: .maintenance, weeks: 4, start: day(2026, 12, 30)),
            ], managed: false)
        let moved = try #require(plan.onWeeks(today: day(2026, 12, 13)))
        #expect(moved.phases[0].end == day(2026, 12, 27) && moved.phases[1].start == day(2026, 12, 28))
        #expect(moved.phases[1].id == plan.phases[1].id && moved.phases[1].end == day(2027, 1, 24))
        #expect(moved.phases[0].id == plan.phases[0].id && moved.phases[0].start == plan.phases[0].start)

        // Ending Tuesday Dec 15 with today Monday Dec 14: its nearest Sunday is past, so it runs to Sunday Dec 20.
        let late = self.plan(
            [PlannedPhase(kind: .cut, weeks: 6, start: day(2026, 11, 4)), PlannedPhase(kind: .maintenance, weeks: 2, start: day(2026, 12, 16))],
            managed: false)
        #expect(late.phases[0].end == day(2026, 12, 15))
        let ran = try #require(late.onWeeks(today: day(2026, 12, 14)))
        #expect(ran.phases[0].end == day(2026, 12, 20) && ran.phases[1].start == day(2026, 12, 21))
    }

    @Test("a plan already on the weeks, or with no phase today, stays as it is")
    func alreadyThere() {
        let weeks = plan(
            [PlannedPhase(kind: .cut, weeks: 4, start: day(2026, 12, 7)), PlannedPhase(kind: .maintenance, weeks: 2, start: day(2027, 1, 4))],
            managed: false)
        #expect(weeks.onWeeks(today: day(2026, 12, 13)) == nil)
        let odd = plan([PlannedPhase(kind: .cut, weeks: 4, start: day(2026, 11, 4))], managed: false)
        #expect(odd.onWeeks(today: day(2027, 3, 1)) == nil && odd.onWeeks(today: day(2026, 11, 1)) == nil)
    }

    @Test("a mini-cut until a trip keeps its end, the day before the trip, and the phase after it snaps; with the trip deleted, it moves")
    func miniCutUntilATrip() throws {
        // Thursday, December 10 to Wednesday, January 6, the day before the trip; then maintenance,
        // saved to end on a Wednesday.
        let trip = LifeModePeriod(kind: .vacation, start: day(2027, 1, 7), end: day(2027, 1, 14), createdBy: .macroTrack)
        let mini = MiniCuts.phase(DayRange(day(2026, 12, 10), day(2027, 1, 6)))
        let today = day(2026, 12, 13)
        #expect(plan([mini], managed: false).onWeeks(today: today, lifeModes: [trip]) == nil, "nothing to move")

        let plan = plan([mini, PlannedPhase(kind: .maintenance, weeks: 4, start: day(2027, 1, 7))], managed: false)
        let moved = try #require(plan.onWeeks(today: today, lifeModes: [trip]))
        #expect(moved.phases[0] == mini, "the mini-cut as it was made")
        #expect(moved.phases[1].start == day(2027, 1, 7) && moved.phases[1].end == day(2027, 1, 31))
        #expect(moved.onWeeks(today: today, lifeModes: [trip]) == nil, "moved once")

        // A deleted trip is no trip: the mini-cut ends on its nearest Sunday, as without one.
        var deleted = trip
        deleted.deletedAt = Date(timeIntervalSince1970: 200)
        let untripped = try #require(plan.onWeeks(today: today, lifeModes: [deleted]))
        #expect(untripped.phases[0].end == day(2027, 1, 3) && untripped.phases[1].start == day(2027, 1, 4))
        #expect(untripped.phases[1].end == day(2027, 1, 31))
        #expect(untripped == plan.onWeeks(today: today))
    }

    /// Male, 180 cm, 100 kg, a waist well over the line, so the recommendation is three phases.
    func planner(today: Day) -> PlannerInput {
        let profile = SharedProfile(
            goals: [.leaner], experience: .intermediate, sex: .male, birthYear: 1991, heightCm: 180,
            units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack)
        return PlannerInput(
            profile: profile, history: .none, today: today, weightKg: 100, weeklyChange: nil,
            maintenance: MaintenanceEstimate(kcal: 2800, low: 2650, high: 2950, basis: .data, days: 28, formula: 2800), waistCm: 100)
    }

    @Test("a recommendation started midweek snaps its first phase, and every later one starts on a Monday")
    func recommendationSnaps() {
        let thursday = PhasePlanner.recommend(planner(today: day(2026, 12, 10)))
        #expect(thursday.phases.count > 1)
        #expect(thursday.phases[0].end.weekday == .sunday)
        #expect(thursday.phases.dropFirst().allSatisfy { $0.start.weekday == .monday && $0.end.weekday == .sunday })
        #expect(thursday.reasons.contains { $0.contains("starts on a Monday") })
        let monday = PhasePlanner.recommend(planner(today: day(2026, 12, 7)))
        #expect(monday.phases.allSatisfy { $0.start.weekday == .monday && $0.endedEarly == nil })
        #expect(!monday.reasons.contains { $0.contains("starts on a Monday") })
    }

    /// A damaged backup can hold any number, and a whole number is 32 bits on some phones and watches.
    @Test("a phase of more weeks than there's a day for still has an end", arguments: [Int(Int32.max), Int(Int32.min), 306_783_379, .max / 7 + 1])
    func weeksPastAnyCalendar(weeks: Int) {
        var phase = PlannedPhase(kind: .cut, weeks: 4, start: day(2026, 12, 7))
        #expect(phase.end == day(2027, 1, 3))
        phase.weeks = weeks
        #expect(Int32(exactly: phase.end.ordinal) != nil)
        #expect(Int32(exactly: PlannedPhase.snapped(.cut, weeks: weeks, start: phase.start).end.ordinal) != nil)
    }
}
