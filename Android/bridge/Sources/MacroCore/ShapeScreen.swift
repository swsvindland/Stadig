import Foundation
import NutritionEngine
import SystemCore

// Your shape for Kotlin: SystemCore's board and what `ShapeFacts` says of it, as the contract's values. Only Stadig Macro publishes here.

extension MacroShapeRow {
    init(_ board: [StatLine]) {
        self.init(
            axes: MacroShapeAxis.figure(board, earlier: nil),
            known: ShapeFacts(board, bothApps: false).headline.compactMap { line in
                line.score.map { MacroShapeScore(label: line.stat.label, score: $0) }
            })
    }
}

extension MacroShapeAxis {
    /// The figure's corners in their fixed places, whatever order the board has.
    static func figure(_ board: [StatLine], earlier: EarlierShape?) -> [MacroShapeAxis] {
        ShapeFacts.corners.compactMap { stat in
            board.first { $0.stat == stat }.map { line in
                MacroShapeAxis(
                    stat: stat.rawValue, label: stat.label, score: line.score, earlier: earlier?.scores[stat], app: MacroShapeLine.app(line.app))
            }
        }
    }
}

extension MacroShapeScreen {
    init(_ board: [StatLine], status: MacroAppStatus, moment: MacroApp.Moment) {
        let facts = ShapeFacts(board, bothApps: false)
        let earlier = StatsBoard.earlier(board, today: moment.today)
        self.init(
            revision: status.revision, analysis: status.analysis, today: moment.today.iso, axes: MacroShapeAxis.figure(board, earlier: earlier),
            rows: facts.rows.map(MacroShapeLine.init), earlier: earlier.flatMap { MacroScoreChange.said($0.period)?.since })
        switch facts.summary {
        case .whole: known = nil
        case .both(let count), .food(let count): known = count
        }
    }
}

extension MacroShapeLine {
    fileprivate init(_ line: StatLine) {
        self.init(
            stat: line.stat.rawValue, label: line.stat.label, score: line.score, app: Self.app(line.app),
            lifts: ShapeFacts.isLifts(line, bothApps: false), says: line.label, change: line.change.flatMap(MacroScoreChange.init))
    }

    static func app(_ app: AppID) -> String { app == .macroTrack ? "macro" : "lift" }
}

extension MacroScoreChange {
    /// Nil over a year or since a check-in, which nothing in Stadig Macro measures.
    init?(_ change: ScoreChange) {
        guard let (period, since) = Self.said(change.period) else { return nil }
        self.init(points: change.whole, period: period, since: since)
    }

    static func said(_ period: ScoreChange.Period) -> (period: String, since: MacroSince?)? {
        switch period {
        case .thisMonth: ("thisMonth", nil)
        case .since(let month, let withYear): ("since", MacroSince(month: month.iso, withYear: withYear))
        case .thisYear, .sinceCheckIn: nil
        }
    }
}
