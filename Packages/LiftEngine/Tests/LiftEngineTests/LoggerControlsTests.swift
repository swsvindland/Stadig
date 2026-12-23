import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the logger shows for the set in front, in the order the rules are checked.
@Suite("The logger's controls")
struct LoggerControlsTests {
    let curl = Fixture.catalog.resolve("seated-leg-curl")
    let plank = Fixture.catalog.resolve("plank")

    func item(_ role: SlotRole, conditioning: ConditioningPlan? = nil) -> LiveItem {
        var planned = DockSupport.item("seated-leg-curl", [DockSupport.set(.working, 45, 12)])
        planned.role = role
        planned.conditioning = conditioning
        return LiveItem(plan: planned)
    }

    let cardio = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)

    @Test func aLiftTakesLoadAndReps() {
        #expect(LoggerControls.of(item(.main), exercise: curl) == .strength)
        #expect(LoggerControls.of(item(.accessory), exercise: curl) == .strength)
    }

    @Test func aTimedExerciseOrADrillTakesTheClock() {
        #expect(plank.timed)
        #expect(LoggerControls.of(item(.accessory), exercise: plank) == .timed)
        #expect(LoggerControls.of(item(.mobility), exercise: curl) == .timed)
        #expect(LoggerControls.of(item(.stretch), exercise: curl) == .timed)
    }

    @Test func theSaunaTakesItsOwn() {
        #expect(LoggerControls.of(item(.recovery), exercise: curl) == .heat)
        // The sauna is checked before the clock: it isn't a strength role and the clock would otherwise take it.
        #expect(LoggerControls.of(item(.recovery), exercise: plank) == .heat)
    }

    @Test func conditioningComesBeforeEveryOther() {
        #expect(LoggerControls.of(item(.conditioning, conditioning: cardio), exercise: curl) == .conditioning)
        // A plan with conditioning wins even over a recovery role and a timed exercise.
        #expect(LoggerControls.of(item(.recovery, conditioning: cardio), exercise: plank) == .conditioning)
        #expect(LoggerControls.of(item(.accessory, conditioning: cardio), exercise: curl) == .conditioning)
        // Without the plan, the conditioning role is not a strength role, so it is the clock.
        #expect(LoggerControls.of(item(.conditioning), exercise: curl) == .timed)
    }

    @Test func eachCrossesAsItsName() {
        #expect(LoggerControls.allCases.map(\.rawValue) == ["conditioning", "heat", "test", "timed", "strength"])
    }

    @Test func theCompactLoggerTitlesTheLoadOnlyWhenItIsNotThePlainBar() {
        #expect(!LoggerControls.compactShowsLoadTitle(basis: .external))
        for basis in [LoadBasis.bodyweightPlus, .assisted, .perHand] { #expect(LoggerControls.compactShowsLoadTitle(basis: basis)) }
    }

    @Test func theCompactLoggerTitlesTheRepsOnlyForARepOut() {
        #expect(LoggerControls.compactShowsRepsTitle(kind: .repOut))
        for kind in SetKind.allCases where kind != .repOut { #expect(!LoggerControls.compactShowsRepsTitle(kind: kind)) }
    }
}
