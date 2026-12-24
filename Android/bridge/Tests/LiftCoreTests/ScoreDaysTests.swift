import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// The day's scores, kept as a screen is read: the rule is SystemRecords' (`ScoreHistory.recorded`), with tests of its own, and these
    /// are when it's asked, for which day, and what a screen notices of it, which is nothing. At noon on Wednesday 2026-12-16 in Oslo,
    /// unless a test says otherwise.
    @Suite("The scores kept day by day")
    struct ScoreDaysTests: SheetSuite {
        typealias Exercises = LiftCoreSuites.ExerciseScreenTests

        static let diskFull = SystemStoreError.database(code: 13, message: "disk full")

        static func days(_ app: LiftApp) throws -> [ScoreDayRecord] {
            try app.database.all(ScoreDayRecord.self).sorted { $0.day < $1.day }
        }

        /// The one day there is.
        static func theDay(_ app: LiftApp) throws -> ScoreDayRecord {
            let days = try days(app)
            #expect(days.count == 1)
            return try #require(days.first)
        }

        /// Someone set up an hour ago whose bench press and mobility are scored. The last of it is saved and not read yet: the next screen
        /// reads it.
        static func scored() throws -> LiftApp {
            try Today.setUp(at: now - 3_600_000) { app in
                try app.save([try Exercises.session("barbell-bench-press", 9, 100)])
                try app.save(Today.sixTests)
            }
        }

        /// The scores as the analysis has them now, to a tenth.
        static func readings(_ app: LiftApp, at millis: Int64 = now) throws -> [StatKind: Double] {
            let state = try #require(app.read)
            let moment = try LiftApp.Moment(nowMillis: millis, zoneID: Today.oslo)
            let summary = Analyst.summary(
                app.liftState(state, profile: try #require(state.profile), moment), try #require(state.analysis))
            return Dictionary(uniqueKeysWithValues: summary.stats.compactMap { stat in stat.score.map { (stat.stat, ($0 * 10).rounded() / 10) } })
        }

        static func benchMore(_ app: LiftApp, _ kg: Double = 120) throws {
            try app.save([try Exercises.session("barbell-bench-press", 15, kg)])
        }

        // MARK: Reading keeps them

        @Test func readingTodayKeepsTheDaysScores() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let day = try Self.theDay(app)
            #expect(day.id == UUID(uuidString: "43E3D154-A1B4-5AE0-A6E9-B042B86AA820") && day.day == Today.december(16))
            #expect(day.updatedAt == Self.date(Self.now))
            let readings = try Self.readings(app)
            #expect(day.scores == readings)
            #expect(Set(readings.keys).isSuperset(of: [.strength, .agility, .endurance]))
        }

        @Test func readingAgainWritesNothing() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let (before, revision) = (try Self.theDay(app), app.revision)
            let later = Self.now + 3_600_000
            #expect(try LiftAppTests.status(app.statusJSON(nowMillis: later, zoneID: Today.oslo)).revision == revision)
            _ = try Today.today(app, later)
            _ = try PlanScreenTests.plan(app, at: later)
            let after = try Self.theDay(app)
            #expect(after == before && after.updatedAt == before.updatedAt)
            #expect(app.revision == revision, "a screen pulled because it was pulled would never stop")
        }

        /// What a screen's reader goes by: the revision, which the writes made and the day's scores didn't.
        @Test func keepingThemMovesNoRevision() throws {
            let app = try Self.scored()
            let revision = app.revision
            _ = try Today.today(app, Self.now)
            #expect(try Self.theDay(app).scores[.strength] != nil)
            #expect(app.revision == revision)
            // Nor does a day turning, which the status says by itself.
            _ = try Today.today(app, try Today.decemberAt(17))
            #expect(try Self.days(app).count == 2)
            #expect(app.revision == revision)
        }

        // MARK: Which day

        @Test func midnightStartsANewDay() throws {
            let moments = [try Today.decemberAt(16, 23, 59, second: 30), try Today.decemberAt(17, 0, 0, second: 30)]
            // The clock in Oslo goes past midnight. In London it's an hour earlier, and still the same evening.
            for (zone, days) in [(Today.oslo, [16, 17]), ("Europe/London", [16])] {
                let app = try Self.scored()
                for moment in moments { _ = try Today.today(app, moment, zone) }
                #expect(try Self.days(app).map(\.day) == days.map(Today.december), "\(zone)")
            }
        }

        // MARK: A save that fails

        @Test func aFailedScoreSaveStillAnswers() throws {
            let app = try Self.scored()
            let revision = app.revision
            // What setup kept of the day is there; the bench press and the tests aren't in it yet.
            let setup = try Self.theDay(app)
            app.database.nextCommitFailure = Self.diskFull
            let screen = try Today.today(app, Self.now)
            #expect(screen.scores.first?.score != nil)
            #expect(app.database.nextCommitFailure == nil && app.revision == revision)
            #expect(try Self.theDay(app) == setup)

            // Nothing has changed since, so nothing is read or worked out again: the save alone is.
            var reads = 0
            app.beforeRead = {
                reads += 1
                return nil
            }
            #expect(try Today.today(app, Self.now + 60_000) == screen)
            let kept = try Self.theDay(app)
            #expect(try kept.scores == Self.readings(app) && kept.updatedAt == Self.date(Self.now))
            #expect(reads == 0 && app.revision == revision)
        }

        /// Days turn while the first one's last reading waits to be saved.
        @Test func whatCouldNotBeSavedOutlivesItsDay() throws {
            let app = try Self.scored()
            for day in [16, 17, 23] {
                app.database.nextCommitFailure = Self.diskFull
                let strength = try #require(try Today.today(app, try Today.decemberAt(day, 0, 1)).scores.first)
                #expect(try Self.theDay(app).scores[.strength] == nil)
                // It's measured from all the same, once it's a week old.
                #expect(strength.change?.points == (day == 23 ? 0 : nil), "\(day)")
            }
            _ = try Today.today(app, try Today.decemberAt(23, 0, 2))
            let days = try Self.days(app)
            #expect(days.map(\.day) == [16, 17, 23].map(Today.december) && days.allSatisfy { $0.scores[.strength] != nil })
        }

        // MARK: Clocks, and other devices

        /// The reading made after the phone's clock was set back is the later one, whatever the clock says.
        @Test func aClockSetBackKeepsTheLaterReading() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let first = try Self.theDay(app)
            try Self.benchMore(app)
            _ = try Today.today(app, Self.now - 1_800_000)
            let second = try Self.theDay(app)
            #expect(try second.scores == Self.readings(app))
            #expect(try #require(second.scores[.strength]) > (try #require(first.scores[.strength])))
            #expect(second.updatedAt.wholeMilliseconds == first.updatedAt.wholeMilliseconds + 1)
        }

        /// Nine days ago the bench press was three points lower, on the phone this one replaced.
        @Test func anotherDevicesDayJoinsTheHistory() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let strength = try #require(try Self.theDay(app).scores[.strength])
            try app.save([ScoreDayRecord(day: Today.december(7), scores: [.strength: strength - 3], updatedAt: Self.date(Self.now))])
            let scores = try Today.today(app, Self.now).scores
            #expect(scores.first?.change == ScoreChangeView(points: 3, period: "thisMonth", since: nil, withYear: false))
            // The others have only today's reading, and nothing to measure from.
            #expect(scores.dropFirst().allSatisfy { $0.change == nil })
        }

        /// A day a newer version of the app has kept is its to keep: the screen has today's scores, and its copy stays.
        @Test func aNewerAppsDayIsLeftAsItIs() throws {
            let app = try Self.scored()
            let id = ScoreDayRecord.id(for: Today.december(16))
            try app.database.delete(ScoreDayRecord.self, ids: [id], now: Self.date(Self.now - 3_000))
            let newer = BackupRecord(
                kind: ScoreDayRecord.kind, uuid: id, updatedAt: Self.date(Self.now - 2_000), schemaVersion: 2, payload: Data("{}".utf8),
                deleted: false)
            let file = BackupFile(app: .liftTrack, created: Self.date(Self.now), records: [newer], shared: [:])
            try app.database.importBackup(SystemJSON.encoder().encode(file), app: .liftTrack)
            #expect(try Today.today(app, Self.now).scores.first?.score != nil)
            #expect(try Self.days(app).isEmpty, "this version can't read it")
            // Nor does it wait to be saved: the next call saves nothing for the failure to meet.
            app.database.nextCommitFailure = Self.diskFull
            #expect(try Today.today(app, Self.now + 1_000).scores.first?.score != nil)
            #expect(app.database.nextCommitFailure != nil)
            app.database.nextCommitFailure = nil
            let backup = try BackupFile(data: try app.database.exportBackup(app: .liftTrack, created: Self.date(Self.now)))
            #expect(backup.records.filter { $0.kind == ScoreDayRecord.kind }.map(\.schemaVersion) == [2])
        }

        // MARK: Someone else

        @Test func nothingOfTheFirstPersonIsLeftForTheNext() throws {
            let app = try Self.scored()
            app.database.nextCommitFailure = Self.diskFull
            _ = try Today.today(app, Self.now)
            let person = try #require(try app.database.all(ProfileRecord.self).first)
            try app.delete(ProfileRecord.self, ids: [person.id], now: Self.date(Self.now))
            try app.delete(ScoreDayRecord.self, ids: try Self.days(app).map(\.id), now: Self.date(Self.now))
            #expect(try Today.today(app, Self.now + 1_000).scores.isEmpty)
            #expect(try Self.days(app).isEmpty, "the first person's scores, saved after they'd gone")

            try app.delete(SessionRecord.self, ids: try app.database.ids(SessionRecord.self), now: Self.date(Self.now))
            var next = person
            next.updatedAt = Self.date(Self.now + 2_000)
            try app.save([next])
            #expect(try Today.today(app, Self.now + 3_000).scores.first?.score == nil)
            #expect(try Self.theDay(app).scores[.strength] == nil)
        }
    }
}
