import Foundation
import SystemCore
import Testing

/// How long what Stadig Macro published counts on Android after Stadig Macro last touched it.
struct PlanInForceTests {
    private let today = Day(year: 2026, month: 6, day: 29)
    private let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt

    private func noon(_ day: Day) -> Date { Date(timeIntervalSince1970: Double(day.ordinal) * 86_400 + 43_200) }

    /// With all that Stadig Lift trains by: the phase it's in, the one to come and a day.
    private func plan(updated: Date, fast: PublishedFast? = nil) -> NutritionSummary {
        NutritionSummary(
            phase: NutritionPhase(kind: .cut, ratePerWeek: -0.006, plannedWeeks: 10, start: today.adding(days: -20), source: .macroTrack),
            upcoming: [NutritionPhase(kind: .maintenance, plannedWeeks: 4, start: today.adding(days: 50), source: .macroTrack)],
            maintenanceKcal: 2_400, days: [NutritionDay(day: today.adding(days: -1), logged: true, proteinHit: true, caloriesHit: false)],
            fast: fast, updated: updated)
    }

    private func inForce(_ plan: NutritionSummary, now: Date? = nil) -> NutritionSummary? {
        plan.inForce(today: today, now: now ?? noon(today), timeZone: oslo)
    }

    @Test func theTwentyEighthDayCounts() {
        let plan = plan(updated: noon(today.adding(days: -28)))
        #expect(inForce(plan) == plan, "as it was published")
    }

    @Test func theTwentyNinthDoesnt() {
        #expect(inForce(plan(updated: noon(today.adding(days: -29)))) == nil)
    }

    /// Published at half past eleven at night by Greenwich, it was the next day already in Oslo.
    @Test func byThePersonsZone() {
        let late = plan(updated: noon(today.adding(days: -29)).addingTimeInterval(11.5 * 3600))
        #expect(inForce(late) == late)
        #expect(late.inForce(today: today, now: noon(today), timeZone: .gmt) == nil)
    }

    @Test func aPlanDatedAheadCounts() {
        let plan = plan(updated: noon(today.adding(days: 400)))
        #expect(inForce(plan) == plan)
    }

    /// A date no file can hold is read as the oldest there is.
    @Test func aPlanWithNoRealDateDoesnt() {
        for damaged in [1e300, -1e300, .infinity] { #expect(inForce(plan(updated: Date(timeIntervalSince1970: damaged))) == nil, "\(damaged)") }
    }

    private func phase(_ kind: PhaseKind, _ days: Int?) -> NutritionPhase {
        NutritionPhase(kind: kind, plannedWeeks: 4, start: days.map(today.adding(days:)), source: .macroTrack)
    }

    private func phases(_ now: NutritionPhase?, then upcoming: [NutritionPhase]?) -> NutritionSummary {
        NutritionSummary(phase: now, upcoming: upcoming, maintenanceKcal: 2_400, days: [], updated: noon(today.adding(days: -10)))
    }

    /// Stadig Macro, not opened since, would say the next one itself.
    @Test func theNextPhaseTakesOverAsItBegins() {
        let (cut, maintenance, bulk) = (phase(.cut, -28), phase(.maintenance, 0), phase(.leanBulk, 28))
        #expect(inForce(phases(cut, then: [maintenance, bulk])) == phases(maintenance, then: [bulk]), "on its first day")
        let tomorrow = phase(.maintenance, 1)
        #expect(inForce(phases(cut, then: [tomorrow, bulk])) == phases(cut, then: [tomorrow, bulk]), "and not on the day before it")
    }

    /// A phase of a week can have come and gone since.
    @Test func theLastOneBegunIsIt() {
        let (cut, pause, maintenance) = (phase(.cut, -28), phase(.dietBreak, -7), phase(.maintenance, 0))
        #expect(inForce(phases(cut, then: [pause, maintenance])) == phases(maintenance, then: []))
        #expect(inForce(phases(cut, then: [maintenance, pause])) == phases(maintenance, then: []), "whatever order a damaged file has them in")
    }

    /// Before the first of a plan there's none.
    @Test func aPlanYetToBeginBegins() {
        #expect(inForce(phases(nil, then: [phase(.cut, 0)])) == phases(phase(.cut, 0), then: []))
        #expect(inForce(phases(nil, then: [phase(.cut, 3)])) == phases(nil, then: [phase(.cut, 3)]))
    }

    /// Past its planned end, a phase nothing follows is still the last word there is; and one with no day has none to begin on.
    @Test func withNothingToFollowAPhaseStays() {
        let over = phase(.cut, -40)
        for upcoming in [nil, [], [phase(.maintenance, nil)]] as [[NutritionPhase]?] {
            #expect(inForce(phases(over, then: upcoming)) == phases(over, then: upcoming))
        }
    }

    /// Stadig Macro's longest goal is a week, and someone past it is told of the fast all the same.
    @Test func aFastOfAWeekCounts() {
        let now = noon(today)
        for hours in [0.0, 24, 168, 192] {
            let plan = plan(updated: now, fast: PublishedFast(start: now.addingTimeInterval(-hours * 3600), goalHours: 168))
            #expect(inForce(plan, now: now) == plan, "\(hours) hours")
        }
        // One dated ahead hasn't lasted at all.
        let ahead = plan(updated: now, fast: PublishedFast(start: now.addingTimeInterval(3600), goalHours: 16))
        #expect(inForce(ahead, now: now) == ahead)
    }

    @Test func aFastOverEightDaysIsLeftOut() {
        let now = noon(today)
        var plan = plan(updated: now, fast: PublishedFast(start: now.addingTimeInterval(-192 * 3600 - 1), goalHours: 168))
        let answer = inForce(plan, now: now)
        plan.fast = nil
        #expect(answer == plan, "the rest of the plan stands")
    }

    @Test func aStartThatsNoDateIsLeftOut() {
        for damaged in [1e300, -1e300, .infinity] {
            let answer = inForce(plan(updated: noon(today), fast: PublishedFast(start: Date(timeIntervalSince1970: damaged), goalHours: 16)))
            #expect(answer == plan(updated: noon(today)), "\(damaged)")
        }
    }

    /// The scores' rule and the plan's are one: the same day in, the same day out.
    @Test func aSummaryIsFreshAsLongAsAPlan() {
        for days in [-29, -28, 0, 400] {
            let updated = noon(today.adding(days: days))
            let summary = AppSummary(app: .macroTrack, updated: updated)
            #expect(summary.isFresh(today: today, timeZone: oslo) == (inForce(plan(updated: updated)) != nil), "\(days)")
            #expect(summary.isFresh(today: today, timeZone: oslo) == (days >= -28), "\(days)")
        }
    }
}
