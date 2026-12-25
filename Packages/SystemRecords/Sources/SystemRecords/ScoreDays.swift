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

extension ScoreDayRecord {
    /// As it was written, with each score held as the file made from these holds it (`ScorePoint`): a damaged one that wasn't would
    /// have the two differ, and the file written again at every launch.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        day = try c.decode(Day.self, forKey: .day)
        scores = try c.decode([StatKind: Double].self, forKey: .scores).mapValues { clamp($0, 0, 1_000) }
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }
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
