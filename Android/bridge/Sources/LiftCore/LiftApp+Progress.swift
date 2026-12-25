import BridgeSupport
import Foundation
import LiftEngine
import SystemCore

// Progress and the pages it opens. The facts are LiftEngine's, of the analysis and the standings the last read made, so a score says the
// same here and on Today. Asking changes nothing a person made, as `planJSON` says.

extension LiftApp {
    /// Progress, as `BridgeJSON` of a `ProgressScreen`. `range` is what the changes are over (`ProgressRange`): "month" or "year".
    public func progressJSON(range: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let range: ProgressRange = try Self.named(range, "range")
        try restoreLive(moment)
        return BridgeJSON.string(try ProgressScreen(try current(moment), range: range, today: moment.today))
    }

    /// Your shape, as `BridgeJSON` of a `ShapeScreen`, with its changes over the same `range` as Progress's.
    public func shapeJSON(range: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let range: ProgressRange = try Self.named(range, "range")
        try restoreLive(moment)
        return BridgeJSON.string(ShapeScreen(try current(moment), range: range))
    }

    /// The page of a score that has one, as `BridgeJSON` of a `ScoreScreen`: "endurance", "agility" or "discipline". Strength's is Progress,
    /// Physique's is Body and Vitality's is Stadig Macro's, so any other is `.invalidRequest`.
    public func scoreJSON(stat: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let page: ScoreScreen.Page = try Self.named(stat, "score's page")
        try restoreLive(moment)
        return BridgeJSON.string(ScoreScreen(page, try current(moment)))
    }
}
