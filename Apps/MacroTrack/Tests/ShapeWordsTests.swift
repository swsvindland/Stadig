import Foundation
import SystemCore
import Testing

@testable import MacroTrack

/// Your shape's words over SystemCore's facts (`ShapeFactsTests`), as the iPhone says them.
@MainActor
struct ShapeWordsTests {
    let today = Day(year: 2026, month: 12, day: 16)

    func lines(lift: KeyValuePairs<StatKind, Double?>? = nil, macro: KeyValuePairs<StatKind, Double?>? = [.vitality: 92, .discipline: 28])
        -> [StatLine]
    {
        let now = today.at(hour: 10, minute: 0)
        func summary(_ app: AppID, _ scores: KeyValuePairs<StatKind, Double?>) -> AppSummary {
            AppSummary(
                app: app, updated: now, stats: scores.map { StatReading(stat: $0.key, score: $0.value, label: "", trend: .onPace, updated: now) })
        }
        return StatsBoard.lines(lift: lift.map { summary(.liftTrack, $0) }, macro: macro.map { summary(.macroTrack, $0) }, today: today)
    }

    @Test("The summary says how many scores there are, and who measures the rest")
    func summary() {
        func said(_ lines: [StatLine], both: Bool = false) -> String { ShapeScores.words(ShapeFacts(lines, bothApps: both).summary) }
        #expect(said([]) == "Six scores, one figure. It grows where you do the work.")
        #expect(said(lines()) == "2 scores from your food. Stadig Lift measures the rest.")
        #expect(said(lines(macro: [.vitality: 92])) == "One score from your food. Stadig Lift measures the rest.")
        #expect(said(lines(macro: nil)) == "0 scores from your food. Stadig Lift measures the rest.")
        #expect(said(lines(lift: [.strength: 61, .agility: 52]), both: true) == "4 of six scores so far. The rest fill in as you log and train.")
        let all = lines(lift: [.strength: 61, .physique: 58, .endurance: 48, .agility: 52])
        #expect(said(all, both: true) == "Six scores, one figure. It grows where you do the work.")
    }

    @Test("Under its name, the first three scores measured")
    func headline() {
        #expect(line(lines()) == "Vitality 92 · Discipline 28")
        #expect(line(lines(lift: [.strength: 61, .endurance: 48])) == "Strength 61 · Endurance 48 · Vitality 92")
        #expect(line([]) == "Six scores, one figure" && line(lines(macro: nil)) == "Six scores, one figure")
    }

    func line(_ lines: [StatLine]) -> String { YourShapeRow.line(ShapeFacts(lines, bothApps: false)) }

    @Test("Its rows put the scores measured first")
    func rows() {
        #expect(ShapeFacts(lines(), bothApps: false).rows.map(\.stat) == [.vitality, .discipline, .strength, .physique, .endurance, .agility])
    }
}
