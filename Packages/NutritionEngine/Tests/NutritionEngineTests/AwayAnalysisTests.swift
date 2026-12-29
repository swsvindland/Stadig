import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What a trip or an illness leaves out of the numbers: its weigh-ins and those of the week after are water, and its days aren't misses.
@Suite("Days away or ill in the analysis")
struct AwayAnalysisTests {
    static let kinds: [LifeModeKind] = [.vacation, .illness(.systemic), .illness(.aboveNeck)]

    let person = WeeklyCheckInTests()
    var today: Day { person.cutStart.adding(days: 23) }
    /// A week that ended three days ago.
    var away: DayRange { DayRange(today.adding(days: -9), today.adding(days: -3)) }

    /// Four weeks and more of days logged in full, at 84 kg each morning, with that week away.
    func state(_ kind: LifeModeKind) -> MacroState {
        var state = person.state(today: today, strength: .onPace, checkIns: [])
        state.lifeModes = [LifeModePeriod(kind: kind, start: away.start, end: away.end, createdBy: .macroTrack)]
        return state
    }

    /// Three kilos more from the day they left until today: counted, they'd be a steady gain and a maintenance far too low.
    @Test("a trip's or an illness's readings don't move the trend, nor do those of the week after", arguments: kinds)
    func theirWaterIsntATrend(_ kind: LifeModeKind) throws {
        var state = state(kind)
        for i in state.weighIns.indices where state.weighIns[i].day >= away.start { state.weighIns[i].kg += 3 }
        let trend = MacroAnalyst.analyse(state).trend
        let latest = try #require(trend.latest)
        #expect(abs(latest.trend - 84) < 0.05)
        let since = trend.points.filter { $0.day >= away.start }
        #expect(since.count == 10)
        #expect(since.allSatisfy { abs($0.trend - 84) < 0.05 && !$0.counted })
    }

    /// Nothing logged on three days of the week, and a breakfast alone on the other four.
    @Test("days away or ill count neither as missed nor as unknown", arguments: kinds)
    func theirDaysArentMisses(_ kind: LifeModeKind) {
        var state = state(kind)
        let usual = MacroAnalyst.analyse(state)
        let unlogged = DayRange(away.start, away.start.adding(days: 2))
        state.entries.removeAll { unlogged.contains($0.day) || (away.contains($0.day) && $0.date > $0.day.date().addingTimeInterval(9 * 3600)) }
        let analysis = MacroAnalyst.analyse(state)
        #expect(analysis.discipline.planned == Discipline.windowDays - 7)
        #expect(analysis.discipline.unknown == 0)
        #expect(analysis.discipline == usual.discipline, "whatever they ate")
        #expect(analysis.loggingRate == 1)
    }
}
