import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// Today through the bridge, over an in-memory `LiftApp` set up on Monday 2026-10-19 in Oslo with a 4-day week
    /// (Monday, Tuesday, Thursday, Saturday): the hero, the week and the note, and the zone and day each call names.
    @Suite("Today's screen")
    struct TodayScreenTests {
        static let oslo = "Europe/Oslo"
        static let losAngeles = "America/Los_Angeles"
        /// Monday 2026-10-19 10:00 UTC.
        static let monday: Int64 = 1_792_404_000_000
        /// Wednesday 2026-10-21 10:00 UTC.
        static let wednesday: Int64 = 1_792_576_800_000
        /// Sunday 2026-10-25 23:30 UTC: Monday 00:30 in Oslo (the clocks went back that night), Sunday 16:30 in Los Angeles.
        static let sundayNight: Int64 = 1_792_971_000_000

        static var answers: OnboardingAnswers {
            var answers = LiftAppTests.answers
            answers.daysPerWeek = 4
            answers.preferredDays = [1, 2, 4, 6]
            return answers
        }

        /// An app set up on the Monday.
        static func onboarded() throws -> LiftApp {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, answers, nowMillis: monday)
            return app
        }

        static func today(_ app: LiftApp, _ nowMillis: Int64, _ zone: String = oslo, minutes: Int32 = 0) throws -> TodayScreen {
            try JSONDecoder().decode(
                TodayScreen.self, from: Data(app.todayJSON(minutes: minutes, nowMillis: nowMillis, zoneID: zone).utf8))
        }

        /// Days after `monday`, as the moment's millis.
        static func moment(day offset: Int) -> Int64 { monday + Int64(offset) * 86_400_000 }

        /// A folder of its own for one test's store, which the test removes when it ends (`defer`).
        static func makeFolder() throws -> URL {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("TodayScreenTests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        }

        /// An app over a file, onboarded on the Monday as `answers` say, with `seed` run on it (records saved straight to
        /// the store), then opened again so the second handle reads them as a person's next launch would.
        static func seeded(
            in folder: URL, answers: OnboardingAnswers = answers, _ seed: (LiftApp) throws -> Void = { _ in }
        ) throws -> LiftApp {
            let path = folder.appendingPathComponent("lift.sqlite").path
            let first = try LiftApp(path: path, inMemory: false)
            _ = try LiftAppTests.finish(first, answers, nowMillis: monday)
            try seed(first)
            return try LiftApp(path: path, inMemory: false)
        }

        /// A standard block that starts on 2026-11-09, after the four weeks of assessment: week 1 is that Monday, and
        /// its last week (the sixth, on 2026-12-14) is followed by the deload from 2026-12-21.
        static func addStandardBlock(_ app: LiftApp) throws {
            let snapshot = try #require(app.read?.snapshot)
            var block = snapshot.generate(kind: .standard, start: Day(year: 2026, month: 11, day: 9))
            block.createdAt = noonDate
            block.updatedAt = noonDate
            try app.database.save([block])
        }

        static let noonDate = Date(timeIntervalSince1970: 1_792_404_000)

        @Test func aBlockWeekIsOneBasedFromTheBlocksStart() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder, Self.addStandardBlock)
            for (offset, week) in [(21, 1), (28, 2), (35, 3), (56, 6)] {
                let session = try #require(try Self.today(app, Self.moment(day: offset)).session, "day \(offset)")
                #expect(session.stage == "week", "day \(offset)")
                #expect(session.blockWeek == week, "day \(offset)")
            }
        }

        @Test func theDeloadHasNoBlockWeek() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder, Self.addStandardBlock)
            let session = try #require(try Self.today(app, Self.moment(day: 63)).session)
            #expect(session.stage == "deload")
            #expect(session.blockWeek == nil)
            // Only the deload's own week carries a plan note.
            let note = try #require(try Self.today(app, Self.moment(day: 63)).note)
            #expect(note.kind == "plan")
            #expect(note.nextDay == nil)
            #expect(!(note.text ?? "").isEmpty)
        }

        // MARK: Short on time, and a session running

        /// The lifter with a block of `minutes`-minute sessions.
        static func app(minutes: Int, in folder: URL) throws -> LiftApp {
            var answers = Self.answers
            answers.minutesPerSession = minutes
            return try Self.seeded(in: folder, answers: answers)
        }

        @Test func todayOffersShorterSessions() throws {
            // Each block is offered the lengths under its own: a 60-minute one 30 and 45, a 75-minute one the hour too, a 45-minute
            // one only the half hour (the lifter's own block, which is 45).
            for (budget, offered) in [(60, [30, 45]), (75, [30, 45, 60]), (45, [30])] {
                let folder = try Self.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let screen = try Self.today(try Self.app(minutes: budget, in: folder), Self.monday)
                #expect(screen.shortOnTime == offered, "\(budget)")
                #expect(screen.minutes == nil && screen.live == nil, "\(budget)")
            }
            // Nothing to plan, nothing to offer.
            let empty = try LiftApp(path: "", inMemory: true)
            #expect(try Self.today(empty, Self.monday).shortOnTime.isEmpty)
        }

        @Test func aPickedLengthFitsTheSession() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.app(minutes: 60, in: folder)
            let whole = try #require(try Self.today(app, Self.monday).session)
            let short = try Self.today(app, Self.monday, minutes: 30)
            let session = try #require(short.session)
            // The echo, and the plan the snapshot fits to that length: shorter than the block's own.
            #expect(short.minutes == 30 && short.shortOnTime == [30, 45])
            let snapshot = try #require(app.read?.snapshot)
            let fitted = try #require(snapshot.plan(minutes: 30))
            #expect(session.minutes == fitted.estimatedMinutes && session.minutes < whole.minutes)
            // The block's own length, picked, is offered too: it is the one chosen.
            #expect(try Self.today(app, Self.monday, minutes: 60).shortOnTime == [30, 45, 60])
            // An unreadable length is refused, not planned.
            #expect(throws: LiftCoreError.self) { try Self.today(app, Self.monday, minutes: -5) }
            #expect(throws: LiftCoreError.self) { try Self.today(app, Self.monday, minutes: 601) }
        }

        @Test func aSessionRunningShowsInProgress() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try LiveSessionTests.started(in: folder)
            let running = try Self.today(app, Self.monday)
            let live = try #require(running.live)
            // The hero is the session, not a plan for another: nothing planned, nothing offered, and a block still there.
            #expect(live.title == app.live?.plan.title && live.percentDone == 0)
            #expect(running.session == nil && running.note == nil && running.shortOnTime.isEmpty && running.hasBlock)
            // After a set, the percent is the progress, rounded.
            var clock = 0
            let rated = try LiveSessionTests.toRatedSet(app, from: start, clock: &clock)
            clock += 1
            _ = try LiveSessionTests.send(
                app, LiveSessionTests.request("log", set: try LiveSessionTests.logger(rated).setID, rating: "orange"), at: LiveSessionTests.at(clock))
            let progress = try #require(app.live?.progress)
            #expect(progress > 0 && progress < 1)
            let later = try #require(try Self.today(app, LiveSessionTests.at(clock)).live)
            #expect(later.percentDone == Int((progress * 100).rounded()) && later.percentDone > 0)
            // Finished and kept, Today is a plan again.
            let id = try #require(app.live?.id.uuidString)
            _ = try LiveSessionTests.finish(app, id, at: LiveSessionTests.at(clock + 60))
            let after = try Self.today(app, LiveSessionTests.at(clock + 120))
            #expect(after.live == nil)
        }

        @Test func todayAfterMidnightShowsTheSessionInProgress() throws {
            // Begun at 23:00 on the Monday where the person is, read at 00:30 on the Tuesday: still the session, not a new day's plan.
            // 23:00 in Oslo (UTC+2) is 21:00 UTC; in Kiritimati (UTC+14) it is 09:00 UTC.
            let nights: [(String, Int64)] = [(Self.oslo, Self.monday + 11 * 3_600_000), ("Pacific/Kiritimati", Self.monday - 3_600_000)]
            for (zone, begun) in nights {
                let folder = try Self.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let app = try Self.seeded(in: folder)
                _ = try LiveSessionTests.send(app, LiveSessionTests.request("start"), at: begun, zone: zone)
                let midnight = begun + 5_400_000
                let screen = try Self.today(app, midnight, zone)
                #expect(screen.live?.title == app.live?.plan.title, "\(zone)")
                #expect(screen.session == nil && screen.shortOnTime.isEmpty, "\(zone)")
                // The day has moved on, whatever the session says.
                let started = try Self.today(app, begun, zone).today
                #expect(screen.today != started, "\(zone)")
            }
        }

        @Test func aCheckInIsFlaggedOnlyWhereThePlanSaysSo() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder, Self.addStandardBlock)
            #expect(try #require(try Self.today(app, Self.moment(day: 68)).session).checkIn)
            #expect(try #require(try Self.today(app, Self.moment(day: 28)).session).checkIn == false)
            #expect(try #require(try Self.today(app, Self.moment(day: 0)).session).checkIn == false)
        }

        @Test func aLongSessionWithASaunaOffersMobilityAndHeat() throws {
            var long = Self.answers
            long.minutesPerSession = 75
            long.rooms = ["sauna"]
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder, answers: long)
            let session = try #require(try Self.today(app, Self.monday).session)
            // Against the engine's own facts for the same plan, so swapping or crossing the two minutes fails, whatever they are.
            let snapshot = try #require(app.read?.snapshot)
            let plan = try #require(snapshot.plan())
            let extras = HeroFacts.extras(plan: plan, catalog: snapshot.catalog)
            #expect(extras.mobilityMinutes != nil && extras.heat?.minutes != nil)
            #expect(session.mobilityMinutes == extras.mobilityMinutes)
            #expect(session.heatName == extras.heat?.name)
            #expect(session.heatMinutes == extras.heat?.minutes)
            #expect(session.heatName == "sauna")
        }

        @Test func anHoursMobilityBeginsWithATest() throws {
            var long = Self.answers
            long.minutesPerSession = 60
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder, answers: long)
            _ = try Self.today(app, Self.monday)
            let mobility = try #require(app.read?.snapshot?.plan()).items.filter { $0.block == .cooldown }
            #expect(mobility.count > 1 && mobility.map { MobilityTest(exerciseID: $0.exerciseID) != nil }.filter { $0 }.count == 1)
        }

        @Test func aSaunaIsTenMinutesWhereMobilityIsNine() throws {
            // The first sauna dose is 10 minutes (a steam room's is 8) and the mobility block, its test in it, is 9, so a mapping that
            // swaps or crosses the two fails here, whatever the engine's other figures do.
            var sauna = Self.answers
            sauna.minutesPerSession = 75
            sauna.rooms = ["sauna"]
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let session = try #require(try Self.today(try Self.seeded(in: folder, answers: sauna), Self.monday).session)
            #expect(session.heatName == "sauna")
            #expect(session.heatMinutes == 10)
            #expect(session.mobilityMinutes == 9)
        }

        @Test func aSessionOffersNothingAfterTheHourWithoutThem() throws {
            let session = try #require(try Self.today(try Self.onboarded(), Self.monday).session)
            #expect(session.mobilityMinutes == nil)
            #expect(session.heatName == nil)
            #expect(session.heatMinutes == nil)
        }

        @Test func aVacationExpectsNoTraining() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder) { app in
                let vacation = LifeModePeriod(
                    kind: .vacation, start: Day(year: 2026, month: 10, day: 19), end: Day(year: 2026, month: 10, day: 25), createdBy: .liftTrack,
                    updatedAt: Self.noonDate)
                try app.database.save([LifeModeRecord(vacation)])
            }
            let screen = try Self.today(app, Self.wednesday)
            #expect(screen.note == TodayNote(kind: "nothingExpected", nextDay: nil, text: nil))
            #expect(screen.hasBlock)
        }

        @Test func aLoggedSessionMarksItsDayTrained() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder) { app in
                let start = Date(timeIntervalSince1970: 1_792_404_000)
                try app.database.save([
                    SessionRecord(start: start, end: start.addingTimeInterval(3600), title: "Full body A", timeZoneID: Self.oslo)
                ])
            }
            let screen = try Self.today(app, Self.wednesday)
            // Monday was trained and isn't planned any more; Tuesday wasn't; Thursday is still to come.
            #expect(screen.week.map(\.trained) == [true, false, false, false, false, false, false])
            #expect(screen.week.map(\.planned) == [false, false, false, true, false, true, false])
        }

        @Test func afterOnboardingTodayIsTheAssessment() throws {
            let screen = try Self.today(try Self.onboarded(), Self.monday)
            let session = try #require(screen.session)
            #expect(screen.hasBlock)
            #expect(screen.today == "2026-10-19")
            #expect(session.stage == "assessment")
            #expect(session.blockWeek == nil)
            #expect(session.sessionIndex == 1)
            #expect(session.sessionCount > 0)
            #expect(session.minutes > 0)
            #expect(!session.title.isEmpty)
            #expect(!session.liftNames.isEmpty)
            #expect(session.sets > 0)
            #expect(screen.week.map(\.day).first == "2026-10-19")
            #expect(screen.week.filter(\.isToday).map(\.day) == ["2026-10-19"])
        }

        @Test func theWeekFollowsTheZonePassedIn() throws {
            let app = try Self.onboarded()
            let oslo = try Self.today(app, Self.sundayNight, Self.oslo)
            #expect(oslo.today == "2026-10-26")
            #expect(oslo.week.map(\.day).first == "2026-10-26")
            #expect(oslo.week.map(\.day).last == "2026-11-01")
            let losAngeles = try Self.today(app, Self.sundayNight, Self.losAngeles)
            #expect(losAngeles.today == "2026-10-25")
            #expect(losAngeles.week.map(\.day).first == "2026-10-19")
            // A Sunday ends its week.
            #expect(losAngeles.week.map(\.day).last == "2026-10-25")
            #expect(losAngeles.week.filter(\.isToday).map(\.day) == ["2026-10-25"])
            // And back again: the day moving between calls is read each time.
            #expect(try Self.today(app, Self.sundayNight, Self.oslo).today == "2026-10-26")
        }

        @Test func aRestDayNotesTheNext() throws {
            let screen = try Self.today(try Self.onboarded(), Self.wednesday)
            let session = try #require(screen.session)
            #expect(screen.note == TodayNote(kind: "restDay", nextDay: "2026-10-22", text: nil))
            #expect(session.sessionIndex == nil)
            #expect(session.sessionCount > 0)
        }

        @Test func beforeOnboardingThereIsNoSession() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let screen = try Self.today(app, Self.monday)
            #expect(screen.session == nil)
            #expect(screen.note == nil)
            #expect(!screen.hasBlock)
            #expect(screen.today == "2026-10-19")
            #expect(screen.week.count == 7)
            #expect(screen.week.allSatisfy { !$0.trained && !$0.planned })
        }

        @Test func theStripMarksTheTrainingDaysFromTodayOn() throws {
            let screen = try Self.today(try Self.onboarded(), Self.wednesday)
            // Monday and Tuesday are past; Thursday and Saturday are still to come.
            #expect(screen.week.map(\.planned) == [false, false, false, true, false, true, false])
        }

        @Test func anUnknownZoneIsRefused() throws {
            let app = try LiftApp(path: "", inMemory: true)
            #expect(throws: LiftCoreError.unknownTimeZone("Mars/Olympus")) {
                try app.todayJSON(minutes: 0, nowMillis: Self.monday, zoneID: "Mars/Olympus")
            }
        }
    }
}
