import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// The day's scores, kept as a screen is read: the rule is SystemRecords' (`ScoreHistory.recorded`), with tests of its own, and these
    /// are when it's asked, for which day, and what a screen notices of it, which is nothing. At 09:00 on Monday 2026-12-14 in New York,
    /// unless a test says otherwise.
    @Suite("Macro's scores day by day")
    struct MacroScoreDaysTests {
        static let now = HandLog.now
        static let minute: Int64 = 60_000

        /// Someone set up 30 days ago who has logged the last `full` days in full, protein and all. Nothing has been read yet.
        static func app(full: Int = 14) throws -> MacroApp {
            let app = try HandLog.app()
            try logInFull(app, daysAgo: 1...full)
            return app
        }

        /// Four weeks count, so each day in full is a twenty-eighth of the logging.
        static func logInFull(_ app: MacroApp, daysAgo days: ClosedRange<Int>) throws {
            try app.database.save(
                days.map { ago in
                    var dinner = HandLog.food("Dinner", 2_600, at: HandLog.at(19, daysAgo: ago))
                    dinner.nutrients.protein = 180
                    return dinner
                })
            try app.database.save(
                days.map { DayStatus(day: HandPlan.day(-$0), state: .complete, updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: $0))) })
            app.records = nil
        }

        static func days(_ app: MacroApp) throws -> [ScoreDayRecord] {
            try app.database.all(ScoreDayRecord.self).sorted { $0.day < $1.day }
        }

        /// The one day there is.
        static func theDay(_ app: MacroApp) throws -> ScoreDayRecord {
            let days = try days(app)
            #expect(days.count == 1)
            return try #require(days.first)
        }

        @discardableResult
        static func today(_ app: MacroApp, _ millis: Int64 = now, zone: String = HandLog.newYork) throws -> MacroTodayScreen {
            try MacroTodayTests.today(app, millis, zone: zone)
        }

        // MARK: Reading keeps them

        @Test func readingTodayKeepsTheDaysScores() throws {
            let app = try Self.app()
            try Self.today(app)
            let day = try Self.theDay(app)
            #expect(day.day == HandPlan.day(0) && day.updatedAt == MacroAppTests.date(Self.now))
            #expect(day.scores == [.vitality: 50, .discipline: 100])
        }

        /// A day's record has the same id on every device, and on every platform.
        @Test func theIDIsTheDays() throws {
            let app = try Self.app()
            try Self.today(app, HandLog.at(9, daysAgo: -2))
            #expect(try Self.theDay(app).id == UUID(uuidString: "43E3D154-A1B4-5AE0-A6E9-B042B86AA820"))
        }

        @Test func readingAgainWritesNothing() throws {
            let app = try Self.app()
            try Self.today(app)
            let (before, analyses) = (try Self.theDay(app), app.analyses)
            app.beforeSave = { Issue.record("\($0) was saved") }
            // The protein to go is looked at from three on.
            for later in [Self.now, Self.now + Self.minute, HandLog.at(15), HandLog.at(20)] {
                try Self.today(app, later)
                _ = try HandPlan.plan(app, at: later)
                _ = try HandLog.settle(app, at: later)
            }
            #expect(app.analyses > analyses, "the protein to go was looked at anew")
            #expect(try Self.theDay(app) == before)
        }

        /// A screen that's asked for again because it was asked for would never stop.
        @Test func recordingMovesNoRevision() throws {
            let app = try Self.app()
            let revision = app.revision
            var reads = 0
            app.beforeRead = {
                reads += 1
                return nil
            }
            try Self.today(app)
            #expect(try Self.theDay(app).scores[.vitality] == 50)
            try Self.today(app)
            // Nor does a day turning, which the status says by itself.
            try Self.today(app, HandLog.at(9, daysAgo: -1))
            #expect(try Self.days(app).count == 2)
            #expect(app.revision == revision && reads == 1)
        }

        @Test func aNewScoreTheSameDayReplacesTheRecord() throws {
            let app = try Self.app()
            try Self.today(app)
            try Self.logInFull(app, daysAgo: 15...21)
            try Self.today(app, Self.now + Self.minute)
            let day = try Self.theDay(app)
            #expect(day.scores == [.vitality: 75, .discipline: 100] && day.updatedAt == MacroAppTests.date(Self.now + Self.minute))
        }

        /// There's a record for each day the app was opened, for years. A write of anything else leaves them as this handle has them.
        @Test func theDaysAreReadOnce() throws {
            let app = try Self.app()
            var reads = 0
            app.beforeReadOf = {
                if $0 is ScoreDayRecord.Type { reads += 1 }
                return nil
            }
            try Self.today(app)
            for extra in 15...18 {
                try Self.logInFull(app, daysAgo: extra...extra)
                try Self.today(app, Self.now + Int64(extra) * Self.minute)
            }
            #expect(try Self.theDay(app).scores[.vitality] == 64.3 && reads == 1)
        }

        // MARK: Which day

        @Test(arguments: [(HandLog.newYork, [0, 1]), ("America/Chicago", [0])]) func midnightStartsANewDay(zone: String, days: [Int]) throws {
            let app = try Self.app()
            let midnight = HandLog.at(0, daysAgo: -1)
            for moment in [midnight - 30_000, midnight + 30_000] { try Self.today(app, moment, zone: zone) }
            #expect(try Self.days(app).map(\.day) == days.map(HandPlan.day))
        }

        /// The same moment, where Tuesday has begun.
        @Test func anotherZoneIsAnotherDay() throws {
            let app = try Self.app()
            try Self.today(app)
            try Self.today(app, zone: "Pacific/Kiritimati")
            #expect(try Self.days(app).map(\.day) == [0, 1].map(HandPlan.day))
        }

        // MARK: A store that fails

        @Test func aFailedSaveStillAnswersAndIsTriedAlone() throws {
            let app = try Self.app()
            let (sound, revision) = (try Self.today(try Self.app()), app.revision)
            HandLog.failNextSave(app)
            let screen = try Self.today(app)
            #expect(screen.hero == sound.hero && screen.week == sound.week)
            #expect(try Self.days(app).isEmpty && app.database.nextCommitFailure == nil)

            // Nothing has changed since, so nothing is read or analysed again: the save alone is.
            let analyses = app.analyses
            app.beforeRead = { .storage("read again") }
            #expect(try Self.today(app, Self.now + Self.minute) == screen)
            let kept = try Self.theDay(app)
            #expect(kept.scores == [.vitality: 50, .discipline: 100] && kept.updatedAt == MacroAppTests.date(Self.now))
            #expect(app.analyses == analyses && app.revision == revision)
        }

        /// Days turn while the first one's last reading waits to be saved.
        @Test func whatCouldNotBeSavedOutlivesItsDay() throws {
            let app = try Self.app()
            for ahead in 0...2 {
                HandLog.failNextSave(app)
                try Self.today(app, HandLog.at(9, daysAgo: -ahead))
            }
            #expect(try Self.days(app).isEmpty)
            #expect(app.scores.history.points(.vitality).map(\.day) == (0...2).map(HandPlan.day), "it's measured from all the same")
            try Self.today(app, HandLog.at(10, daysAgo: -2))
            #expect(try Self.days(app).map(\.day) == (0...2).map(HandPlan.day))
        }

        @Test func aReadOfTheDaysThatFailsLeavesTheScreen() throws {
            let app = try Self.app()
            let evening = ScoreDayRecord(day: HandPlan.day(-9), scores: [.vitality: 40], updatedAt: MacroAppTests.date(HandLog.at(21, daysAgo: 9)))
            try app.database.save([evening])
            app.beforeReadOf = { $0 is ScoreDayRecord.Type ? .storage("disk I/O error") : nil }
            let screen = try Self.today(app)
            #expect(screen.hero == (try Self.today(try Self.app())).hero)
            #expect(try Self.days(app) == [evening] && app.scores.history.isEmpty, "today's isn't saved over a day that couldn't be read")

            app.beforeReadOf = nil
            let analyses = app.analyses
            #expect(try Self.today(app, Self.now + Self.minute) == screen)
            #expect(try Self.days(app).map(\.day) == [-9, 0].map(HandPlan.day) && app.analyses == analyses)
            #expect(app.scores.history.points(.vitality).map(\.score) == [40, 50])
        }

        /// Reading them again puts the failure right by itself, with nothing to save: the log would have the next one.
        @Test func aReadThatRecoversIsTheEndOfTheFailure() throws {
            let app = try Self.app()
            try Self.today(app)
            app.forgetRecords()
            app.beforeReadOf = { $0 is ScoreDayRecord.Type ? .storage("disk I/O error") : nil }
            try Self.today(app)
            #expect(app.scores.saidSo)
            app.beforeReadOf = nil
            app.beforeSave = { Issue.record("\($0) was saved") }
            try Self.today(app, Self.now + Self.minute)
            #expect(!app.scores.saidSo && app.scores.days?.count == 1)
        }

        // MARK: Clocks, and other devices

        /// The reading made after the phone's clock was set back is the later one, whatever the clock says.
        @Test func aClockSetBackAnHourStillSaves() throws {
            let app = try Self.app()
            try Self.today(app)
            try Self.logInFull(app, daysAgo: 15...21)
            try Self.today(app, Self.now - HandLog.hour)
            let day = try Self.theDay(app)
            #expect(day.scores[.vitality] == 75 && day.updatedAt.wholeMilliseconds == Self.now + 1)
        }

        /// A clock a month slow would have today's scores be that day's. With later days kept the clock itself is wrong, and it goes by the
        /// times, as on iOS: earlier in the day than that day's last reading leaves it, and later is taken for a later one.
        @Test(arguments: [(18, false), (21, true)]) func aClockSetBackAMonthGoesByTheTimes(hour: Int, writtenOver: Bool) throws {
            let app = try Self.app()
            let evening = ScoreDayRecord(day: HandPlan.day(-28), scores: [.vitality: 40], updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: 28)))
            try app.database.save([evening])
            try Self.today(app)
            let today = try #require(try Self.days(app).last)
            try Self.today(app, HandLog.at(hour, daysAgo: 28))
            let days = try Self.days(app)
            #expect(days.count == 2 && days.last == today && (days.first != evening) == writtenOver)
            // Left alone at six, it's worked out again once the clock says it's later than that reading, with nothing else changed.
            let analyses = app.analyses
            try Self.today(app, HandLog.at(20, 1, daysAgo: 28))
            #expect(try Self.days(app).first != evening && app.analyses == analyses)
        }

        /// The store has a newer copy of the day than this handle knows of. It's read with the next analysis, and the reading made since is
        /// kept past it.
        @Test func aNewerCopyThisHandleHadntReadIsRead() throws {
            let app = try Self.app()
            try Self.today(app)
            let unseen = ScoreDayRecord(day: HandPlan.day(0), scores: [.vitality: 20], updatedAt: MacroAppTests.date(Self.now + 2 * HandLog.hour))
            try app.database.save([unseen])
            try Self.logInFull(app, daysAgo: 15...21)
            var reads = 0
            app.beforeReadOf = {
                if $0 is ScoreDayRecord.Type { reads += 1 }
                return nil
            }
            for _ in 1...3 { try Self.today(app, Self.now + Self.minute) }
            #expect(try Self.theDay(app) == unseen && reads == 0, "a store that goes on refusing has nothing read again for it")
            app.records = nil
            try Self.today(app, Self.now + 2 * Self.minute)
            let kept = try Self.theDay(app)
            #expect(kept.scores[.vitality] == 75 && kept.updatedAt.wholeMilliseconds == unseen.updatedAt.wholeMilliseconds + 1 && reads == 1)
        }

        /// The morning's reading couldn't be saved, and another device's of the evening came before it was tried again.
        @Test func whatWaitedGivesWayToANewerCopy() throws {
            let app = try Self.app()
            HandLog.failNextSave(app)
            try Self.today(app)
            let evening = ScoreDayRecord(day: HandPlan.day(0), scores: [.vitality: 20], updatedAt: MacroAppTests.date(HandLog.at(21)))
            try app.database.save([evening])
            app.scores.areStale = true
            try Self.today(app, HandLog.at(9, daysAgo: -1))
            #expect(try Self.days(app).first == evening)
        }

        /// A day a newer version of the app has kept is its to keep: the screen has today's scores, and its copy stays.
        @Test func aNewerVersionsRecordIsLeftAlone() throws {
            let app = try Self.app()
            let id = ScoreDayRecord.id(for: HandPlan.day(0))
            let newer = BackupRecord(
                kind: ScoreDayRecord.kind, uuid: id, updatedAt: MacroAppTests.date(Self.now - 2_000), schemaVersion: ScoreDayRecord.schemaVersion + 1,
                payload: Data("{}".utf8), deleted: false)
            let file = BackupFile(app: .macroTrack, created: MacroAppTests.date(Self.now), records: [newer], shared: [:])
            try app.database.importBackup(SystemJSON.encoder().encode(file), app: .macroTrack)
            #expect(try Self.today(app).hero == Self.today(try Self.app()).hero)
            #expect(try Self.days(app).isEmpty, "this version can't read it")
            // Nor does it wait to be saved: the next call saves nothing for the failure to meet.
            HandLog.failNextSave(app)
            try Self.today(app, Self.now + Self.minute)
            #expect(app.database.nextCommitFailure != nil)
            app.database.nextCommitFailure = nil
            let backup = try BackupFile(data: try app.database.exportBackup(app: .macroTrack, created: MacroAppTests.date(Self.now)))
            #expect(backup.records.filter { $0.kind == ScoreDayRecord.kind }.map(\.schemaVersion) == [ScoreDayRecord.schemaVersion + 1])
        }

        // MARK: Whose

        /// Nor on the day of setup, which has no day before it to score.
        @Test func nothingIsRecordedBeforeSetup() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            _ = try MacroAppTests.status(app)
            try Self.today(app)
            #expect(try Self.days(app).isEmpty)
            try MacroAppTests.finish(app)
            try Self.today(app)
            #expect(try Self.days(app).isEmpty)
            try Self.today(app, HandLog.at(9, daysAgo: -1))
            #expect(try Self.theDay(app).scores == [.vitality: 0])
        }

        @Test func nothingOfTheFirstPersonIsLeftForTheNext() throws {
            let app = try Self.app()
            HandLog.failNextSave(app)
            try Self.today(app)
            #expect(!app.scores.unsaved.isEmpty)
            let person = try #require(try app.database.all(ProfileRecord.self).first)
            try app.delete(ProfileRecord.self, ids: [person.id], try HandLog.moment())
            try Self.today(app)
            #expect(app.scores.unsaved.isEmpty && app.scores.history.isEmpty && app.scores.days == nil)
            #expect(try Self.days(app).isEmpty, "the first person's scores, saved after they'd gone")
        }

        /// The days the store has, which the next change is measured from.
        static func measured(_ app: MacroApp) -> [Day] { app.scores.history.points(.vitality).map(\.day) }

        /// The next reading finds the same person, with days this handle has never read.
        @Test func aRestoresDaysAreMeasuredFrom() throws {
            let backedUp = try RecordDatabase.inMemory()
            let earlier = (3...7).map {
                ScoreDayRecord(day: HandPlan.day(-$0), scores: [.vitality: 40], updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: $0)))
            }
            try backedUp.save(earlier)
            let app = try Self.app()
            try Self.today(app)
            #expect(Self.measured(app) == [HandPlan.day(0)])
            _ = try app.database.importBackup(backedUp.exportBackup(app: .macroTrack, created: MacroAppTests.date(Self.now)), app: .macroTrack)
            app.forgetRecords()
            try Self.today(app, Self.now + Self.minute)
            #expect(Self.measured(app) == [-7, -6, -5, -4, -3, 0].map(HandPlan.day))
        }

        /// The next person is in the store before anything has been read of nobody.
        @Test func anErasedPersonsDaysArentTheNextOnes() throws {
            let next = try Self.app().database.exportBackup(app: .macroTrack, created: MacroAppTests.date(Self.now))
            let app = try Self.app()
            for ahead in 0...1 { try Self.today(app, HandLog.at(9, daysAgo: -ahead)) }
            HandLog.failNextSave(app)
            try Self.today(app, HandLog.at(9, daysAgo: -2))
            #expect(Self.measured(app) == (0...2).map(HandPlan.day) && app.scores.unsaved.count == 1)
            try app.database.eraseAll()
            _ = try app.database.importBackup(next, app: .macroTrack)
            app.forgetRecords()
            try Self.today(app, HandLog.at(9, daysAgo: -3))
            #expect(Self.measured(app) == [HandPlan.day(3)])
            #expect(try Self.days(app).map(\.day) == [HandPlan.day(3)])
        }
    }
}
