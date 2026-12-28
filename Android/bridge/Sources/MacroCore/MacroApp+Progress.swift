import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// Progress, Your shape, and the studies behind every page's numbers. The numbers and the words are the packages' (`ProgressFacts.swift`,
// `StatsBoard`, `ShapeFacts`, `MacroSources`); the scores a change is measured from are kept as these are read (`ScoreDays`).

extension MacroApp {
    /// The Progress tab over a range (a `MacroProgressRequest`), as `BridgeJSON` of a `MacroProgressScreen`. Another range is answered from
    /// the analysis there is.
    public func progressJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroProgressRequest = try Self.decode(requestJSON)
        guard let range = ProgressRange(rawValue: request.range) else {
            throw .invalidRequest("Progress doesn't go \(request.range) days back")
        }
        let (records, analysed) = try analysed(at: moment)
        return BridgeJSON.string(
            MacroProgressScreen(
                records: records, analysis: analysed.analysis, board: board(records, analysed.analysis, moment), range: range,
                status: status(moment), moment: moment))
    }

    /// Your shape, as `BridgeJSON` of a `MacroShapeScreen`.
    public func shapeJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let (records, analysed) = try analysed(at: moment)
        return BridgeJSON.string(MacroShapeScreen(board(records, analysed.analysis, moment), status: status(moment), moment: moment))
    }

    /// The studies behind the numbers of the page named `screen`, as `BridgeJSON` of a `SourcesView`. The pages and their topics are
    /// NutritionEngine's `MacroSources.Page`, the one list iOS's links read too. They're the app's own text, and only Today's need the
    /// store, for what else is tracked. "settings" is Settings' page of them, which has every one. A page with no Sources link is
    /// `.invalidRequest`.
    public func sourcesJSON(screen: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let all = MacroSources.all
        if screen == "settings" { return BridgeJSON.string(SourcesView(all, of: all)) }
        guard let page = MacroSources.Page(rawValue: screen) else { throw .invalidRequest("No sources for the page '\(screen)'") }
        guard page == .today else { return BridgeJSON.string(SourcesView(page.topics(), of: all)) }
        let settings = try records(at: moment).settings
        return BridgeJSON.string(SourcesView(page.topics(drinks: settings.drinks, mealTiming: settings.mealTiming), of: all))
    }
}
