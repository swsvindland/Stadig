import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What reading the store may save by itself: the week's check-in, a managed plan's change and the
/// one-off move onto the weeks, each only when there's something to save and nothing newer in its place.
@Suite("What a recompute may save")
struct MacroUpkeepTests {
    let managed = ManagedAnalysisTests()
    /// Two weeks into the managed cut: the week's check-in is due, and the waist changes the cut's pace.
    var monday: Day { managed.cutStart.adding(days: 14) }

    func analysis(of plan: PhasePlan) -> MacroAnalysis {
        MacroAnalyst.analyse(managed.state(today: monday, checkIns: managed.weekly(before: monday), plan: plan))
    }

    @Test func theDueCheckInNeedsAPlan() throws {
        let plan = managed.managed()
        let analysis = analysis(of: plan)
        let due = try #require(analysis.dueCheckIn)
        #expect(MacroUpkeep.dueCheckIn(analysis, plan: nil, onboarded: true) == nil)
        #expect(MacroUpkeep.dueCheckIn(analysis, plan: plan, onboarded: false) == nil)
        let saved = try #require(MacroUpkeep.dueCheckIn(analysis, plan: plan, onboarded: true))
        #expect(saved == due)
        #expect(saved.updatedAt == monday.date(), "stamped at the start of its day, not from the clock")

        var nothingDue = analysis
        nothingDue.dueCheckIn = nil
        #expect(MacroUpkeep.dueCheckIn(nothingDue, plan: plan, onboarded: true) == nil)
    }

    @Test func theManagedChangeIsStampedFromItsCopy() throws {
        let plan = managed.managed()
        let analysis = analysis(of: plan)
        var expected = try #require(analysis.managedUpdate)
        expected.updatedAt = plan.updatedAt.addingTimeInterval(0.001)
        let update = try #require(MacroUpkeep.managedUpdate(analysis, analysed: plan, stored: plan, onboarded: true))
        #expect(update == expected && update.phases != plan.phases)
        #expect(MacroUpkeep.managedUpdate(analysis, analysed: plan, stored: plan, onboarded: false) == nil)
    }

    @Test func aPlanChangedSinceTheAnalysisKeepsItsNewerWord() {
        let plan = managed.managed()
        let analysis = analysis(of: plan)
        var edited = plan
        edited.updatedAt = plan.updatedAt.addingTimeInterval(60)
        #expect(MacroUpkeep.managedUpdate(analysis, analysed: plan, stored: edited, onboarded: true) == nil, "changed here or synced in")
        #expect(MacroUpkeep.managedUpdate(analysis, analysed: plan, stored: nil, onboarded: true) == nil, "deleted")
        // Another plan than the one the change was made from, though the store agrees with it.
        var other = plan
        other.id = UUID()
        #expect(MacroUpkeep.managedUpdate(analysis, analysed: other, stored: other, onboarded: true) == nil)
        #expect(MacroUpkeep.managedUpdate(analysis, analysed: nil, stored: plan, onboarded: true) == nil)
        // Nothing to change.
        var settled = analysis
        settled.managedUpdate = nil
        #expect(MacroUpkeep.managedUpdate(settled, analysed: plan, stored: plan, onboarded: true) == nil)
    }

    // MARK: Onto the weeks

    /// A Sunday, in a cut from Wednesday, November 4 that runs out on Tuesday, December 29.
    let sunday = Day(year: 2026, month: 12, day: 13)

    func plan(from start: Day) -> PhasePlan {
        PhasePlan(
            phases: [PlannedPhase(kind: .cut, weeks: 8, start: start)], headline: "", reasons: [], confidence: nil, arc: "",
            created: Date(timeIntervalSince1970: 0), updatedAt: Date(timeIntervalSince1970: 100))
    }

    @Test func aPlanFromMidweekMovesOnlyOverItsOwnCopy() throws {
        let odd = plan(from: Day(year: 2026, month: 11, day: 4))
        let moved = try #require(MacroUpkeep.planOnWeeks(odd, stored: odd, onboarded: true, today: sunday, lifeModes: []))
        #expect(moved == odd.onWeeks(today: sunday))
        #expect(moved.id == odd.id && moved.updatedAt == odd.updatedAt.addingTimeInterval(0.001))
        #expect(MacroUpkeep.planOnWeeks(moved, stored: moved, onboarded: true, today: sunday, lifeModes: []) == nil, "moved once")

        #expect(MacroUpkeep.planOnWeeks(odd, stored: odd, onboarded: false, today: sunday, lifeModes: []) == nil)
        #expect(MacroUpkeep.planOnWeeks(nil, stored: nil, onboarded: true, today: sunday, lifeModes: []) == nil)
        #expect(MacroUpkeep.planOnWeeks(odd, stored: nil, onboarded: true, today: sunday, lifeModes: []) == nil)
        var edited = odd
        edited.updatedAt = Date(timeIntervalSince1970: 200)
        #expect(MacroUpkeep.planOnWeeks(odd, stored: edited, onboarded: true, today: sunday, lifeModes: []) == nil)
    }

    @Test func aPlanAlreadyOnTheWeeksIsLeft() {
        let plan = plan(from: Day(year: 2026, month: 11, day: 30))
        #expect(plan.phases[0].end.weekday == .sunday)
        #expect(MacroUpkeep.planOnWeeks(plan, stored: plan, onboarded: true, today: sunday, lifeModes: []) == nil)
    }

    @Test func aMiniCutUntilATripKeepsItsEnd() {
        let trip = LifeModePeriod(
            kind: .vacation, start: Day(year: 2027, month: 1, day: 7), end: Day(year: 2027, month: 1, day: 14), createdBy: .macroTrack)
        var plan = plan(from: sunday)
        plan.phases = [MiniCuts.phase(DayRange(Day(year: 2026, month: 12, day: 10), Day(year: 2027, month: 1, day: 6)))]
        #expect(MacroUpkeep.planOnWeeks(plan, stored: plan, onboarded: true, today: sunday, lifeModes: [trip]) == nil)
        #expect(MacroUpkeep.planOnWeeks(plan, stored: plan, onboarded: true, today: sunday, lifeModes: []) != nil)
    }
}
