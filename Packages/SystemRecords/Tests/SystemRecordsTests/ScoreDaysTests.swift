import Foundation
import SQLiteStore
import SystemCore
import Testing

@testable import SystemRecords

/// A day's scores as a record, and when there's one to save. `SharedStatsTests` (SystemStore) has the same
/// through the store the Apple apps keep.
@Suite("Score days")
struct ScoreDaysTests {
    let monday = Day(year: 2026, month: 11, day: 2)
    var now: Date { monday.at(hour: 10, minute: 0, timeZone: .gmt) }

    private func reading(_ stat: StatKind, _ score: Double?) -> StatReading {
        StatReading(stat: stat, score: score, label: "", trend: .onPace, updated: now)
    }

    @Test func anUnchangedDayHasNothingToSave() throws {
        let readings = [reading(.strength, 62.04), reading(.discipline, 84)]
        let first = ScoreHistory.recorded(readings, days: [], app: .liftTrack, on: monday, now: now)
        let record = try #require(first.record)
        #expect(record == ScoreDayRecord(day: monday, scores: [.strength: 62, .discipline: 84], updatedAt: now), "to a tenth")
        #expect(first.history.points(.strength) == [ScorePoint(day: monday, score: 62)])

        let later = now.addingTimeInterval(3600)
        let again = ScoreHistory.recorded(readings, days: [record], app: .liftTrack, on: monday, now: later)
        #expect(again.record == nil)
        #expect(again.history == first.history)
        let moved = ScoreHistory.recorded(
            [reading(.strength, 63), reading(.discipline, 84)], days: [record], app: .liftTrack, on: monday, now: later)
        #expect(moved.record == ScoreDayRecord(day: monday, scores: [.strength: 63, .discipline: 84], updatedAt: later))
        // The next day has a record of its own, whether the scores moved or not.
        let tuesday = monday.adding(days: 1)
        let next = ScoreHistory.recorded(readings, days: [record], app: .liftTrack, on: tuesday, now: later)
        #expect(next.record?.day == tuesday && next.record?.id != record.id)
        #expect(next.history.points(.strength).map(\.day) == [monday, tuesday])
    }

    @Test func noScoresMakeNoRecord() {
        #expect(ScoreHistory.recorded([], days: [], app: .liftTrack, on: monday, now: now).record == nil)
        let unscored = ScoreHistory.recorded([reading(.strength, nil), reading(.agility, .nan)], days: [], app: .liftTrack, on: monday, now: now)
        #expect(unscored.record == nil && unscored.history.isEmpty)
    }

    @Test func aSecondReadingKeepsTheOtherScoresOfTheDay() {
        let morning = ScoreDayRecord(day: monday, scores: [.strength: 62, .agility: 54], updatedAt: now)
        let evening = ScoreHistory.recorded(
            [reading(.strength, 64)], days: [morning], app: .liftTrack, on: monday, now: now.addingTimeInterval(36_000))
        #expect(evening.record?.scores == [.strength: 64, .agility: 54])
        #expect(evening.record?.id == morning.id)
    }

    /// A reading made after its day's copy, by a clock that says it was before: it's the later one all the same. Two days behind the latest
    /// one kept is as far as time zones go: from the first to reach a day to the last is 26 hours. Further back the clock is wrong, or was,
    /// and it goes by the times alone.
    @Test(arguments: [(0, true), (1, true), (2, true), (3, false), (30, false)])
    func aReadingMadeWithTheClockSetBackIsTheLaterOneForTwoDays(daysBack: Int, saved: Bool) {
        let kept = (0...30).map { ScoreDayRecord(day: monday.adding(days: -$0), scores: [.strength: 60], updatedAt: now) }
        let reading = ScoreDayRecord(day: monday.adding(days: -daysBack), scores: [.strength: 66], updatedAt: now.addingTimeInterval(-3600))
        var stamped = reading
        stamped.updatedAt = Date(wholeMilliseconds: now.wholeMilliseconds + 1)
        #expect(reading.saved(over: kept) == (saved ? stamped : nil))
        #expect(reading.saved(over: kept.reversed()) == (saved ? stamped : nil), "in whatever order they come")
        // With nothing kept of the day, there's nothing for it to be later than.
        #expect(reading.saved(over: kept.filter { $0.day != reading.day }) == reading)
        #expect(reading.saved(over: []) == reading)
    }

    /// One that's later than the copy is saved as it is, however far back its day: that's how a day comes right after a clock that ran ahead.
    @Test(arguments: [0, 2, 3, 30]) func aLaterReadingIsSavedAsItIs(daysBack: Int) {
        let kept = (0...30).map { ScoreDayRecord(day: monday.adding(days: -$0), scores: [.strength: 60], updatedAt: now) }
        let reading = ScoreDayRecord(day: monday.adding(days: -daysBack), scores: [.strength: 66], updatedAt: now.addingTimeInterval(1))
        #expect(reading.saved(over: kept) == reading)
    }

    /// The bytes iOS stores: the day, an id from it and each stat's score, sorted, in whole milliseconds.
    @Test func theStoredShapeIsPinned() throws {
        let json =
            #"{"day":"2026-11-02","id":"6E424256-51D8-5A65-AB00-2E2C267777CB","scores":{"discipline":84,"strength":62.4},"updatedAt":1793613600000}"#
        let record = ScoreDayRecord(
            day: monday, scores: [.strength: 62.4, .discipline: 84], updatedAt: Date(timeIntervalSince1970: 1_793_613_600))
        #expect(try SystemJSON.decoder().decode(ScoreDayRecord.self, from: Data(json.utf8)) == record)
        #expect(String(decoding: try SystemJSON.encoder().encode(record), as: UTF8.self) == json)
        #expect(ScoreDayRecord.kind == "score-day" && ScoreDayRecord.schemaVersion == 1)
    }

    /// The history made from the days is compared with the file it was written to, which is held where it's read: a day that wasn't
    /// would have the two differ, and the file written again, at every launch.
    @Test(arguments: [(1e300, 1_000), (-1e300, 0), (-1, 0)]) func aScoreNobodyHasIsHeldAsTheFilesIs(damaged: Double, held: Double) throws {
        let record = ScoreDayRecord(day: monday, scores: [.strength: 62.4, .discipline: 84], updatedAt: now)
        let written = String(decoding: try SystemJSON.encoder().encode(record), as: UTF8.self)
        #expect(try SystemJSON.decoder().decode(ScoreDayRecord.self, from: Data(written.utf8)) == record)
        let restored = try SystemJSON.decoder().decode(
            ScoreDayRecord.self, from: Data(written.replacingOccurrences(of: "62.4", with: "\(damaged)").utf8))
        #expect(restored.scores == [.strength: held, .discipline: 84])
        #expect(restored.day == monday && restored.id == record.id && restored.updatedAt == record.updatedAt)
        let history = ScoreHistory(app: .liftTrack, days: [restored], today: monday)
        #expect(try SystemJSON.decoder().decode(ScoreHistory.self, from: SystemJSON.encoder().encode(history)) == history)
    }

    /// A phone and a tablet, each with a reading the other hasn't seen: one row on both once they've met, the
    /// later record whole, so the earlier one's other scores are gone.
    @Test func twoDevicesOnOneDayKeepTheNewest() throws {
        let phone = try RecordDatabase.inMemory()
        let tablet = try RecordDatabase.inMemory()
        let first = ScoreHistory.recorded(
            [reading(.strength, 62), reading(.agility, 54)], days: try phone.all(ScoreDayRecord.self), app: .liftTrack, on: monday, now: now)
        let second = ScoreHistory.recorded(
            [reading(.strength, 63)], days: try tablet.all(ScoreDayRecord.self), app: .liftTrack, on: monday, now: now.addingTimeInterval(60))
        let earlier = try #require(first.record)
        let later = try #require(second.record)
        try phone.save([earlier])
        try tablet.save([later])
        try phone.save(try tablet.all(ScoreDayRecord.self))
        try tablet.save([earlier])
        #expect(try phone.all(ScoreDayRecord.self) == [later])
        #expect(try tablet.all(ScoreDayRecord.self) == [later])
        #expect(later.scores == [.strength: 63])
    }
}
