import Foundation
import SystemCore

extension RecordStore {
    /// The day's readings into the app's own store, as the day's record (saved only when they change
    /// it), and the history all its days make, thinned for the day, for the app to publish
    /// (`SharedKey.scores`) and measure from. The records themselves are all kept: a few dozen bytes
    /// a day.
    @discardableResult
    public func recordScores(_ readings: [StatReading], app: AppID, on day: Day, now: Date) -> ScoreHistory {
        let (history, record) = ScoreHistory.recorded(readings, days: all(ScoreDayRecord.self), app: app, on: day, now: now)
        if let record { save(record) }
        return history
    }
}
