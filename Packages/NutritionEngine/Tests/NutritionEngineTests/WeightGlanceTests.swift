import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Today's Weight tile: what it asks or shows, and how the trend's pace is said.
@Suite("The Weight tile")
struct WeightGlanceTests {
    let today = Day(year: 2026, month: 12, day: 16)

    /// On the clock `WeighIn.day` reads: the device's.
    func weighIn(_ kg: Double, daysAgo: Int, hour: Int = 7, excluded: Bool = false) -> WeighIn {
        let date = today.adding(days: -daysAgo).at(hour: hour, minute: 0)
        return WeighIn(date: date, kg: kg, excluded: excluded, updatedAt: date)
    }

    func glance(_ weighIns: [WeighIn]) -> WeightGlance { WeightGlance(weighIns, today: today, weeklyChange: -0.45) }

    @Test func itAsksUntilTodaysReading() {
        #expect(glance([]) == .weighIn(last: nil))
        let last = weighIn(82.4, daysAgo: 1)
        #expect(glance([weighIn(83, daysAgo: 2), last]) == .weighIn(last: last))
    }

    @Test func todaysReadingIsShownWithTheTrend() {
        let morning = weighIn(82, daysAgo: 0)
        #expect(glance([weighIn(82.4, daysAgo: 1), morning]) == .weighed(morning, weeklyChange: -0.45))
        let evening = weighIn(83, daysAgo: 0, hour: 20)
        #expect(glance([morning, evening]) == .weighed(evening, weeklyChange: -0.45), "the later of two")
        #expect(WeightGlance([morning], today: today, weeklyChange: nil) == .weighed(morning, weeklyChange: nil))
    }

    @Test func anIgnoredReadingIsNeitherTodaysNorTheLast() {
        let last = weighIn(82.4, daysAgo: 1)
        #expect(glance([last, weighIn(95, daysAgo: 0, excluded: true)]) == .weighIn(last: last))
        #expect(glance([weighIn(95, daysAgo: 0, excluded: true)]) == .weighIn(last: nil))
    }

    /// Asked for on any day, but not while away: then the tile is only there once there's a reading today.
    @Test func awayItsThereOnlyOnceWeighed() {
        let modes: [DailyTargets.Mode?] = [nil, .assessment, .phase, .dietBreak, .bulkDeload, .crunch, .illness, .vacation, .own]
        let weighed = glance([weighIn(82, daysAgo: 0)])
        #expect(modes.allSatisfy { weighed.isShown(mode: $0) })
        for asking in [glance([]), glance([weighIn(82.4, daysAgo: 1)]), glance([weighIn(95, daysAgo: 0, excluded: true)])] {
            #expect(modes.filter { !asking.isShown(mode: $0) } == [.illness, .vacation])
        }
    }

    @Test func theVerdictEndsALine() {
        #expect(PhasePace.Verdict.onPace.asEnding == "on pace")
        #expect(PhasePace.Verdict.faster.asEnding == "faster than planned")
        #expect(PhasePace.Verdict.slower.asEnding == "slower than planned")
        #expect(PhasePace.Verdict.offCourse.asEnding == "off course")
    }

    @Test func theVerdictInAWordOrTwo() {
        #expect(PhasePace.Verdict.onPace.asWord == "on pace")
        #expect(PhasePace.Verdict.faster.asWord == "faster")
        #expect(PhasePace.Verdict.slower.asWord == "slower")
        #expect(PhasePace.Verdict.offCourse.asWord == "off course")
    }
}
