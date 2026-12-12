import Foundation
import LiftEngine

extension SampleSession {
    /// Saves the session as finished (LiveSession.record, in the zone it was started in) and returns the history after
    /// it, as `BridgeJSON` of a `HistoryScreen`. Finishing again saves over the same record. Neither object keeps the
    /// other: `store` is used for this call only.
    public func finish(into store: LiftStore, nowMillis: Int64) throws(LiftCoreError) -> String {
        try store.save(live.record(feedback: nil, now: Self.date(nowMillis), timeZone: zone))
        return try store.historyJSON()
    }
}
