import Foundation
import Testing

@testable import SystemCore

/// What Your shape says in Stadig Macro.
@Suite("What Your shape says")
struct ShapeFactsTests {
    let today = Day(year: 2026, month: 12, day: 16)
    var now: Date { today.at(hour: 10, minute: 0, timeZone: .gmt) }

    func summary(_ app: AppID, _ scores: KeyValuePairs<StatKind, Double?>) -> AppSummary {
        AppSummary(app: app, updated: now, stats: scores.map { StatReading(stat: $0.key, score: $0.value, label: "", trend: .onPace, updated: now) })
    }

    func lines(lift: AppSummary? = nil, macro: AppSummary? = nil) -> [StatLine] {
        StatsBoard.lines(lift: lift, macro: macro, today: today, timeZone: .gmt)
    }

    /// Stadig Macro's two scores, and Stadig Lift's five.
    var macro: AppSummary { summary(.macroTrack, [.vitality: 92, .discipline: 28]) }
    var lift: AppSummary { summary(.liftTrack, [.strength: 61, .physique: 58, .endurance: 48, .agility: 52, .discipline: 84]) }

    @Test func theRowsPutMeasuredScoresFirst() {
        #expect(
            ShapeFacts(lines(macro: macro), bothApps: false).rows.map(\.stat) == [.vitality, .discipline, .strength, .physique, .endurance, .agility])
        #expect(ShapeFacts(lines(lift: lift, macro: macro), bothApps: true).rows.map(\.stat) == StatsBoard.shown, "in the board's order")
    }

    /// Strength at the top, and what the food says at the foot, on the phones and the watches alike.
    @Test func theFigureHasEveryScoreOnce() {
        #expect(ShapeFacts.corners == [.strength, .endurance, .agility, .vitality, .discipline, .physique])
        #expect(Set(ShapeFacts.corners) == Set(StatsBoard.shown) && ShapeFacts.corners.count == StatsBoard.shown.count)
    }

    @Test func whatTheSummarySays() {
        func said(_ lines: [StatLine], both: Bool = false) -> ShapeFacts.Summary { ShapeFacts(lines, bothApps: both).summary }
        #expect(said(lines(lift: lift, macro: macro), both: true) == .whole)
        let partly = summary(.liftTrack, [.strength: 61, .physique: nil, .discipline: 84])
        #expect(said(lines(lift: partly, macro: macro), both: true) == .both(known: 3))
        #expect(said(lines(macro: macro)) == .food(known: 2))
        #expect(said(lines(macro: summary(.macroTrack, [.vitality: 92, .discipline: nil]))) == .food(known: 1))
        // "0 scores from your food." on the iPhone too.
        #expect(said(lines()) == .food(known: 0))
        #expect(said([]) == .whole, "before they're read")
    }

    @Test func threeScoresAtMostInTheLine() {
        func line(_ lines: [StatLine]) -> [StatKind] { ShapeFacts(lines, bothApps: false).headline.map(\.stat) }
        #expect(line(lines(macro: macro)) == [.vitality, .discipline])
        #expect(line(lines(lift: lift, macro: macro)) == [.strength, .physique, .endurance])
        #expect(line(lines()).isEmpty)
    }

    @Test func agilityWithoutLiftIsLifts() throws {
        let agility = try #require(lines(macro: macro).first { $0.stat == .agility })
        #expect(ShapeFacts.isLifts(agility, bothApps: false))
        #expect(!ShapeFacts.isLifts(agility, bothApps: true), "it publishes, and has no agility yet")
        let measured = try #require(lines(lift: lift, macro: macro).first { $0.stat == .agility })
        #expect(!ShapeFacts.isLifts(measured, bothApps: false))
    }

    @Test func vitalityWithNothingLoggedIsntLifts() throws {
        let vitality = try #require(lines().first { $0.stat == .vitality })
        #expect(!ShapeFacts.isLifts(vitality, bothApps: false) && vitality.label == "Nothing from Stadig Macro yet")
        // Discipline is both's, and Stadig Lift's until either says.
        #expect(ShapeFacts.isLifts(try #require(lines().first { $0.stat == .discipline }), bothApps: false))
        #expect(!ShapeFacts.isLifts(try #require(lines(macro: macro).first { $0.stat == .discipline }), bothApps: false))
    }
}
