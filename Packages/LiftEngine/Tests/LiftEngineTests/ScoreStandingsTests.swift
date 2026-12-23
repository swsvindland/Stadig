import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// How far each score has moved, over each of Progress's ranges and the look-back.
@Suite("Score standings")
struct ScoreStandingsTests {
    /// A Wednesday.
    let today = Day(year: 2026, month: 12, day: 16)
    let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    var now: Date { today.at(hour: 12, minute: 0, timeZone: oslo) }

    /// The standings as an app has them: today's readings recorded over the days before, and the board drawn from both.
    private func standings(_ scores: [StatKind: Double], before days: [ScoreDayRecord] = []) -> ScoreStandings {
        let summary = AppSummary(
            app: .liftTrack, updated: now,
            stats: scores.map { StatReading(stat: $0.key, score: $0.value, label: $0.key.label, trend: .onPace, updated: now) })
        let history = ScoreHistory.recorded(summary.stats, days: days, app: .liftTrack, on: today, now: now).history
        return ScoreStandings(lines: StatsBoard.lines(lift: summary, macro: nil, histories: [history], today: today, timeZone: oslo), today: today)
    }

    private func day(_ back: Int, _ scores: [StatKind: Double]) -> ScoreDayRecord {
        ScoreDayRecord(day: today.adding(days: -back), scores: scores, updatedAt: now)
    }

    @Test func theYearIsMeasuredFromAYearAgo() throws {
        let standings = standings([.strength: 60, .agility: 54], before: [day(370, [.strength: 48]), day(20, [.strength: 56])])
        #expect(standings.changes(over: .month)[.strength]?.whole == 4)
        #expect(standings.changes(over: .month)[.strength] == standings.lines.first { $0.stat == .strength }?.change)
        let year = try #require(standings.changes(over: .year)[.strength])
        #expect(year.whole == 12 && year.period == .thisYear)
        #expect(Array(standings.changes(over: .year).keys) == [.strength], "the rest have only today's reading")
    }

    @Test func aNewLifterHasNoChanges() {
        let standings = standings([.strength: 60, .physique: 70])
        #expect(standings.lines.map(\.stat) == StatsBoard.shown)
        #expect(standings.changes(over: .month).isEmpty && standings.changes(over: .year).isEmpty)
        #expect(standings.earlier == nil && standings.physiqueChange == nil)
        let nothing = ScoreStandings(lines: [], today: today)
        #expect(nothing.lines.isEmpty && nothing.changes(over: .year).isEmpty && nothing.earlier == nil && nothing.physiqueChange == nil)
    }

    /// Your shape's outline and Body's Physique look back to the start of the month three before this one.
    @Test func theLookBackIsSinceSeptember() {
        let september = Day(year: 2026, month: 9, day: 1)
        let standings = standings(
            [.strength: 60, .physique: 70],
            before: [day(september.days(until: today) + 1, [.strength: 52, .physique: 67]), day(5, [.strength: 59, .physique: 69])])
        #expect(standings.earlier == EarlierShape(scores: [.strength: 52, .physique: 67], period: .since(month: september, withYear: false)))
        #expect(standings.physiqueChange?.whole == 3)
        #expect(standings.physiqueChange?.period == .since(month: september, withYear: false))
    }
}
