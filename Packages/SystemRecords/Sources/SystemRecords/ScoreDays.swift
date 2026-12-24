import Foundation
import SystemCore

/// One day's scores as an app keeps them in its own store, a record a day. The store syncs them to
/// the person's other devices one by one, so what two devices recorded adds up, where a whole file
/// carried between them would have the newer copy replace the other (a reinstall's first day over
/// a year of them). The history the shared container carries for the other app is drawn from
/// these (`ScoreHistory.recorded`).
public struct ScoreDayRecord: StoredRecord, Equatable {
    public static let kind = "score-day"
    public static let schemaVersion = 1

    public var id: UUID
    public var day: Day
    /// The day's last reading of each stat, to a tenth.
    public var scores: [StatKind: Double]
    public var updatedAt: Date

    public init(day: Day, scores: [StatKind: Double], updatedAt: Date) {
        id = Self.id(for: day)
        self.day = day
        self.scores = scores
        self.updatedAt = updatedAt
    }

    /// Every device saves a day under the same id, so the day's newest reading wins everywhere.
    public static func id(for day: Day) -> UUID { StableID.uuid("score-day:\(day.iso)") }
}

extension ScoreHistory {
    /// The history an app's day records make, thinned for `today`.
    public init(app: AppID, days: [ScoreDayRecord], today: Day) {
        var stats: [StatKind: [ScorePoint]] = [:]
        for record in days.sorted(by: { $0.day < $1.day }) {
            for (stat, score) in record.scores { stats[stat, default: []].append(ScorePoint(day: record.day, score: score)) }
        }
        self = ScoreHistory(app: app, stats: stats).thinned(today: today)
    }

    /// The history an app's day records make with the day's readings in it, thinned for the day, and the
    /// day's record to save: nil when the readings change nothing, or there's no score in them.
    public static func recorded(
        _ readings: [StatReading], days: [ScoreDayRecord], app: AppID, on day: Day, now: Date
    ) -> (history: ScoreHistory, record: ScoreDayRecord?) {
        let history = ScoreHistory(app: app, days: days, today: day).recording(readings, on: day)
        let scores = history.scores(on: day)
        guard !scores.isEmpty, days.first(where: { $0.day == day })?.scores != scores else { return (history, nil) }
        return (history, ScoreDayRecord(day: day, scores: scores, updatedAt: now))
    }
}

extension ScoreDayRecord {
    /// Whether the scores kept of `day` are left alone when it's what the clock calls today: a day more than two past it is already in `days`,
    /// so the clock has been set back, and today's scores would be written over that day's. Up to two is as far as time zones alone can put
    /// a phone behind (26 hours, from the first zone to begin a day to the last). A day with nothing kept has nothing to lose.
    /// (A clock that ran ahead and was put right looks the same: a day then keeps its first reading until the days are past what it left.)
    ///
    /// For an app that stamps a change past the copy it changes (`RecordRules.changeStamp`). The Apple apps don't: their store ignores a
    /// save older than its copy.
    public static func stands(_ day: Day, in days: [ScoreDayRecord]) -> Bool {
        let farthest = day.adding(days: 2)
        return days.contains { $0.day == day } && days.contains { $0.day > farthest }
    }
}
