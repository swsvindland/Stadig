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

        /// The scores kept of a day as they were at `hour`, in Oslo.
        static func kept(_ day: Day, _ hour: Int, _ strength: Double) throws -> ScoreDayRecord {
            ScoreDayRecord(day: day, scores: [.strength: strength], updatedAt: date(try oslo(day, hour)))
        }

        static func oslo(_ day: Day, _ hour: Int) throws -> Int64 {
            day.at(hour: hour, minute: 0, timeZone: try #require(TimeZone(identifier: Today.oslo))).wholeMilliseconds
        }

        /// A clock a month slow would have today's scores be that day's, and nothing has moved since then once it's right again. It goes by the
        /// times, as on iOS: later in the day than that day's last reading, it's taken for a later one.
        @Test(arguments: [(9, false), (20, true)]) func aClockSetBackAMonthGoesByTheTimes(hour: Int, writtenOver: Bool) throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let today = try Self.theDay(app)
            let strength = try #require(today.scores[.strength])
            let then = Day(year: 2026, month: 11, day: 16)
            let evening = try Self.kept(then, 18, strength - 4)
            try app.save([evening])
            let moved = ScoreChangeView(points: 4, period: "thisMonth", since: nil, withYear: false)
            #expect(try Today.today(app, Self.now).scores.first?.change == moved)

            let wrong = try Self.oslo(then, hour)
            #expect(try Today.today(app, wrong).scores.first?.score != nil)
            let days = try Self.days(app)
            #expect(days.count == 2 && days.last == today)
            let after = try #require(days.first)
            if writtenOver {
                #expect(after.updatedAt == Self.date(wrong) && after.scores[.strength] != evening.scores[.strength])
            } else {
                #expect(after == evening)
                #expect(try Today.today(app, Self.now + 60_000).scores.first?.change == moved)
            }
        }

        /// A clock a month fast, looked at on three days, and put right. The bench press has got better by the time those days come.
        @Test func aClockThatRanAheadLeavesNoWrongDays() throws {
            let app = try Self.scored()
            let january = { Day(year: 2027, month: 1, day: $0) }
            for day in [15, 18, 22] { _ = try Today.today(app, try Self.oslo(january(day), 12)) }
            let wrong = try Self.days(app).filter { $0.day >= january(1) }
            #expect(wrong.map(\.day) == [15, 18, 22].map(january))

            _ = try Today.today(app, Self.now)
            try app.save([try Exercises.session("barbell-bench-press", 30, 120)])
            for (day, before) in zip([15, 18], wrong) {
                // Before the hour of the wrong one it stands, and after it doesn't.
                _ = try Today.today(app, try Self.oslo(january(day), 9))
                #expect(try Self.days(app).contains(before))
                let evening = try Self.oslo(january(day), 18)
                _ = try Today.today(app, evening)
                let right = try #require(try Self.days(app).first { $0.day == january(day) })
                #expect(try right.scores == Self.readings(app, at: evening) && right.updatedAt == Self.date(evening))
                #expect(try #require(right.scores[.strength]) > (try #require(before.scores[.strength])))
            }
            // A month on it's measured from the real one.
            let later = try Self.oslo(Day(year: 2027, month: 2, day: 15), 12)
            let change = try #require(try Today.today(app, later).scores.first?.change)
            let days = try Self.days(app)
            let (from, to) = (try #require(days.first { $0.day == january(15) }), try #require(days.last))
            let moved = try #require(to.scores[.strength]) - (try #require(from.scores[.strength]))
            #expect(change.points == Int(moved.rounded()) && change.period == "thisMonth")
        }

        /// A day nothing was kept of has nothing to lose.
        @Test func aClockSetBackToADayWithNoneKeepsOne() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            _ = try Today.today(app, try Today.decemberAt(12, 9, 0))
            #expect(try Self.days(app).map(\.day) == [12, 16].map(Today.december))
        }

        /// A day back is a clock put right as likely as one put wrong.
        @Test func aClockSetBackADayKeepsTheLaterReading() throws {
            let app = try Self.scored()
            for day in [15, 16] { _ = try Today.today(app, try Today.decemberAt(day, 12, 0)) }
            let first = try #require(try Self.days(app).first)
            try Self.benchMore(app)
            _ = try Today.today(app, try Today.decemberAt(15, 9, 0))
            let second = try #require(try Self.days(app).first)
            #expect(try second.day == Today.december(15) && second.scores == Self.readings(app, at: Today.decemberAt(15, 9, 0)))
            #expect(second.scores != first.scores && second.updatedAt.wholeMilliseconds == first.updatedAt.wholeMilliseconds + 1)
        }

        /// The 17th has begun where days begin, and it's the 15th still where they end.
        @Test func zonesTwoDaysApartKeepTheLaterReading() throws {
            let app = try Self.scored()
            let (first, last) = ("Pacific/Kiritimati", "Etc/GMT+12")
            _ = try Today.today(app, Self.now, last)
            _ = try Today.today(app, Self.now + 60_000, first)
            #expect(try Self.days(app).map(\.day) == [15, 16, 17].map(Today.december), "the 16th is from setup, in Oslo")
            let before = try #require(try Self.days(app).first)
            try Self.benchMore(app)
            _ = try Today.today(app, Self.now + 120_000, last)
            let after = try #require(try Self.days(app).first)
            #expect(after.day == Today.december(15) && after.updatedAt == Self.date(Self.now + 120_000))
            #expect(try #require(after.scores[.strength]) > (try #require(before.scores[.strength])))
        }

        /// Noon's reading couldn't be saved, and a backup brought the one of five o'clock before it was tried again.
        @Test func whatWaitedGivesWayToANewerCopy() throws {
            let app = try Self.scored()
            app.database.nextCommitFailure = Self.diskFull
            _ = try Today.today(app, Self.now)
            let evening = ScoreDayRecord(day: Today.december(16), scores: [.strength: 20], updatedAt: Self.date(try Today.decemberAt(16, 17, 0)))
            try app.save([evening])
            _ = try Today.today(app, try Today.decemberAt(17, 9, 0))
            #expect(try Self.days(app).first == evening)
        }

        /// An older copy is no reason to let go of it, nor is the one it was made over, which a clock set back has it older than.
        @Test func whatWaitedIsSavedOverAnOlderCopy() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let noon = try Self.theDay(app)
            try Self.benchMore(app)
            app.database.nextCommitFailure = Self.diskFull
            _ = try Today.today(app, Self.now - 1_800_000)
            let waiting = try Self.readings(app)
            #expect(try Self.theDay(app) == noon && waiting != noon.scores)
            // Another day comes, and with it every copy is read again.
            try app.save([ScoreDayRecord(day: Today.december(7), scores: [.strength: 20], updatedAt: Self.date(Self.now))])
            _ = try Today.today(app, try Today.decemberAt(17, 9, 0))
            let kept = try #require(try Self.days(app).first { $0.day == Today.december(16) })
            #expect(kept.scores == waiting && kept.updatedAt.wholeMilliseconds == noon.updatedAt.wholeMilliseconds + 1)
        }

        // MARK: Reading them

        /// Five years of days take 22 ms to read on a phone, and a write of anything else leaves them as this handle has them: one put into the
        /// store past it isn't seen until a day is written.
        @Test func theDaysAreReadAgainOnlyWhenOneIsWritten() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let strength = try #require(try Self.theDay(app).scores[.strength])
            try app.database.save([ScoreDayRecord(day: Today.december(7), scores: [.strength: strength - 3], updatedAt: Self.date(Self.now))])
            try app.save([try #require(app.read?.settings)])
            #expect(try Today.today(app, Self.now).scores.first?.change == nil)
            try app.save([ScoreDayRecord(day: Today.december(1), scores: [:], updatedAt: Self.date(Self.now))])
            #expect(try Today.today(app, Self.now).scores.first?.change?.points == 3)
            // A deleted day is one that's gone.
            try app.delete(ScoreDayRecord.self, ids: [ScoreDayRecord.id(for: Today.december(7))], now: Self.date(Self.now))
            #expect(try Today.today(app, Self.now).scores.first?.change == nil)
            // Read again for that, and not for what's written after it.
            try app.database.save([ScoreDayRecord(day: Today.december(5), scores: [.strength: strength - 3], updatedAt: Self.date(Self.now))])
            try app.save([try #require(app.read?.settings)])
            #expect(try Today.today(app, Self.now).scores.first?.change == nil)
        }

        /// The store has a newer copy of the day than this handle knows of. It's read after the next write, and the reading made since is kept
        /// past it.
        @Test func aNewerCopyThisHandleHadntReadIsRead() throws {
            let app = try Self.scored()
            _ = try Today.today(app, Self.now)
            let unseen = ScoreDayRecord(day: Today.december(16), scores: [.strength: 20], updatedAt: Self.date(Self.now + 7_200_000))
            try app.database.save([unseen])
            try Self.benchMore(app)
            var reads = 0
            app.beforeRead = {
                reads += 1
                return nil
            }
            _ = try Today.today(app, Self.now + 60_000)
            for _ in 1...3 { _ = try Today.today(app, Self.now + 120_000) }
            #expect(try Self.theDay(app) == unseen && reads == 1, "a store that goes on refusing has nothing read again for it")
            try app.save([try #require(app.read?.settings)])
            _ = try Today.today(app, Self.now + 180_000)
            let kept = try Self.theDay(app)
            #expect(try kept.scores == Self.readings(app) && kept.updatedAt.wholeMilliseconds == unseen.updatedAt.wholeMilliseconds + 1)
            #expect(reads == 2)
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
