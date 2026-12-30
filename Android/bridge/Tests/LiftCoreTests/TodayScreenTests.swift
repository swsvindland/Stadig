import ExerciseLibrary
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
            for minutes: Int32 in [-5, 601] {
                #expect(throws: LiftCoreError.invalidRequest("A session isn't that many minutes")) {
                    try Self.today(app, Self.monday, minutes: minutes)
                }
            }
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

        /// A rest day with a trip from tomorrow: the next day is the first after it, and none is named when that's more than a week away.
        @Test(arguments: [(23, "2026-10-24"), (30, nil)] as [(Int, String?)])
        func aRestDayBeforeATripSkipsIt(last: Int, next: String?) throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder) { app in
                let trip = LifeModePeriod(
                    kind: .vacation, start: Day(year: 2026, month: 10, day: 22), end: Day(year: 2026, month: 10, day: last), createdBy: .liftTrack,
                    updatedAt: Self.noonDate)
                try app.database.save([LifeModeRecord(trip)])
            }
            #expect(try Self.today(app, Self.wednesday).note == TodayNote(kind: "restDay", nextDay: next, text: nil))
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
            // Nor any row: every list is there and empty, and every question unasked.
            #expect(screen.banners.isEmpty && !screen.reentry && screen.scores.isEmpty && screen.actions.isEmpty && screen.quests.isEmpty)
            #expect(screen.declared.isEmpty && screen.logged.isEmpty)
            #expect(screen.assessment == nil && screen.recovery == nil && screen.weekQuestions == nil)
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

        // MARK: The rest of the page

        /// Wednesday 2026-12-16 12:00 in Oslo: when the rest of the page is read, unless a test says otherwise.
        static let december16: Int64 = 1_797_418_800_000

        static func december(_ day: Int) -> Day { Day(year: 2026, month: 12, day: day) }

        /// The moment of a day of December 2026 in Oslo, noon if nothing else is said.
        static func decemberAt(_ day: Int, _ hour: Int = 12, _ minute: Int = 0, second: Int = 0) throws -> Int64 {
            let zone = try #require(TimeZone(identifier: oslo))
            return Int64(december(day).at(hour: hour, minute: minute, timeZone: zone).timeIntervalSince1970 * 1000) + Int64(second) * 1000
        }

        /// An app in memory, set up at `moment`, with what `seed` then saves on it.
        static func setUp(
            at moment: Int64 = december16, _ answers: OnboardingAnswers = answers, _ seed: (LiftApp) throws -> Void = { _ in }
        ) throws -> LiftApp {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, answers, nowMillis: moment)
            try seed(app)
            return app
        }

        /// `answers` with a BJJ class on Tuesday evenings.
        static let bjjID = "7C9E6679-7425-40DE-944B-E07FC1F90AE7"
        static var withBJJ: OnboardingAnswers {
            var answers = Self.answers
            answers.recurring = [RecurringAnswer(id: bjjID, activity: "bjj", weekdays: [2], minutes: 90, intensity: 8, timeOfDay: "evening")]
            return answers
        }

        static func lifeMode(_ kind: LifeModeKind, _ start: Int, _ end: Int?) -> LifeModeRecord {
            LifeModeRecord(
                LifeModePeriod(kind: kind, start: december(start), end: end.map { december($0) }, createdBy: .liftTrack, updatedAt: noonDate))
        }

        /// A session of one bench press set, begun at 18:00 in Oslo.
        static func session(_ day: Int, _ title: String) throws -> SessionRecord {
            let start = Date(timeIntervalSince1970: Double(try decemberAt(day, 18)) / 1000)
            let set = LoggedSet(
                exerciseID: "barbell-bench-press", date: start.addingTimeInterval(600), kind: .working, loadKg: 40, reps: 5, targetReps: 5,
                rating: .orange, bodyweightKg: 80, stoppedAtFormBreakdown: false, restBeforeSeconds: nil, heartRatePeak: nil, seconds: nil,
                style: nil)
            return SessionRecord(
                start: start, end: start.addingTimeInterval(3000), title: title,
                exercises: [ExerciseLog(slotID: UUID(), exerciseID: "barbell-bench-press", sets: [set])], timeZoneID: oslo)
        }

        static func log(_ type: ActivityType, _ day: Int, _ hour: Int, _ minute: Int = 0, minutes: Int = 60, intensity: Int = 6) throws
            -> ActivityRecord
        {
            ActivityRecord(
                log: ActivityLog(
                    type: type, start: Date(timeIntervalSince1970: Double(try decemberAt(day, hour, minute)) / 1000), minutes: minutes,
                    intensity: intensity))
        }

        @Test func aVacationInForceIsABanner() throws {
            let app = try Self.setUp { try $0.save([Self.lifeMode(.vacation, 14, 20)]) }
            let screen = try Self.today(app, Self.december16)
            let banner = try #require(screen.banners.first)
            #expect(screen.banners.count == 1)
            #expect(banner.kind == "vacation" && banner.until == "2026-12-20" && banner.id == app.read?.lifeModes.first?.id.uuidString)
            // Nothing of the other kinds crosses with it.
            #expect(banner.parts.isEmpty && banner.severity == nil && banner.crunchMinutes == nil && banner.illness == nil)
            #expect(!screen.reentry)
            // It is over the day after its last.
            #expect(try Self.today(app, Self.decemberAt(21)).banners.isEmpty)
        }

        @Test func aCrunchBannerCarriesItsDials() throws {
            let dials = CrunchDials(minutesAvailable: 20, equipment: .hotelGym, exemptFromDiscipline: false)
            let app = try Self.setUp { try $0.save([Self.lifeMode(.crunch(dials), 14, 20)]) }
            let banner = try #require(try Self.today(app, Self.december16).banners.first)
            #expect(banner.kind == "crunch" && banner.until == "2026-12-20")
            #expect(banner.crunchMinutes == 20 && banner.equipment == EquipmentAccess.hotelGym.label && banner.exempt == false)
        }

        @Test func anInjuryAndAnIllnessSayWhatTheyAre() throws {
            let injury = Injury(parts: [InjuredPart(.knee, side: .left), InjuredPart(.lowerBack)], severity: .moderate)
            let app = try Self.setUp { try $0.save([Self.lifeMode(.injury(injury), 10, nil), Self.lifeMode(.illness(.aboveNeck), 15, nil)]) }
            let banners = try Self.today(app, Self.december16).banners
            let hurt = try #require(banners.first { $0.kind == "injury" })
            #expect(hurt.parts == injury.parts.map(\.label) && hurt.severity == InjurySeverity.moderate.label && hurt.until == nil)
            let ill = try #require(banners.first { $0.kind == "illness" })
            #expect(ill.illness == "aboveNeck" && ill.illnessLabel == IllnessKind.aboveNeck.label && ill.until == nil)
        }

        @Test func theFirstWeekBackSaysSo() throws {
            let app = try Self.setUp { try $0.save([Self.lifeMode(.vacation, 7, 13)]) }
            let screen = try Self.today(app, Self.december16)
            #expect(screen.reentry && screen.banners.isEmpty)
            #expect(try !Self.today(app, Self.decemberAt(28)).reentry)
        }

        @Test func theAssessmentShowsItsWeekAndNote() throws {
            let app = try Self.setUp()
            let screen = try Self.today(app, Self.december16)
            let assessment = try #require(screen.assessment)
            let status = try #require(app.read?.analysis?.assessment)
            #expect(assessment.week == 1 && !assessment.complete && !assessment.canFinishEarly)
            #expect(assessment.totalWeeks == status.totalWeeks && assessment.progress == status.progress && assessment.progress < 1)
            #expect(assessment.learned == status.learned && !assessment.learned.isEmpty)
            // The plan's own first note, which the hero leaves to this page.
            #expect(assessment.note != nil && assessment.note == app.read?.snapshot?.plan()?.notes.first)
            #expect(screen.note?.text != assessment.note)
        }

        @Test func anAssessmentThatIsOverIsWhole() throws {
            // Set up in October, and past its last week by December: there's no week of it for a note to be about.
            let app = try Self.setUp(at: Self.monday)
            let assessment = try #require(try Self.today(app, Self.december16).assessment)
            #expect(assessment.complete && assessment.progress == 1)
        }

        @Test func aBlockHasNoAssessmentAndTheDeloadItsCheckIn() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Self.seeded(in: folder, Self.addStandardBlock)
            // The block's sixth week, then its deload.
            #expect(try Self.today(app, Self.moment(day: 56)).assessment == nil)
            let deload = try Self.today(app, Self.moment(day: 63))
            #expect(deload.session?.stage == "deload" && deload.assessment == nil && deload.scores.count == 4)
            let checkIn = try #require(deload.actions.first { $0.kind == "checkIn" })
            #expect(checkIn.actionable && checkIn.title == app.read?.analysis?.actions.first { $0.kind == .checkIn }?.title)
        }

        @Test func theNextStepsAreTheEnginesFirstThree() throws {
            // Four days into the assessment, every session done, with the tests and the tape still to do and a hip that hurt.
            var unmeasured = Self.answers
            unmeasured.bodyweightKg = nil
            let app = try Self.setUp(at: try Self.decemberAt(12), unmeasured) { app in
                try app.save([try Self.session(12, "Upper A"), try Self.session(14, "Lower A"), try Self.session(15, "Upper B")])
                try app.save([MobilityRecord(MobilityResult(test: .hip9090, day: Self.december(14), value: 1, painful: true))])
            }
            let screen = try Self.today(app, Self.december16)
            let actions = TodayRows.actions(try #require(app.read?.analysis).actions)
            #expect(actions.count == 3)
            #expect(screen.actions.map(\.id) == actions.map(\.id) && screen.actions.map(\.kind) == actions.map(\.kind.rawValue))
            #expect(screen.actions.map(\.title) == actions.map(\.title) && screen.actions.map(\.detail) == actions.map(\.detail))
            #expect(screen.actions.map(\.action) == actions.map(\.action))
            #expect(screen.actions.map(\.kind) == ["physio", "checkIn", "measure"])
            #expect(screen.actions.map(\.actionable) == [false, true, true])
        }

        /// The store as a phone set up before setup asked about rooms left it: with its gym or without one, and with its block or
        /// between blocks.
        static func beforeTheQuestion(savingGym: Bool, planned: Bool = true) throws -> LiftApp {
            let app = try LiftApp(path: "", inMemory: true)
            let records = try OnboardingRecords(answers, over: nil, today: december(16), now: noonDate)
            let gym = Gym.preset(.fullGym, unit: .kg)
            var settings = LiftSettings()
            settings.id = LiftSettings.singletonID
            settings.onboardedAt = noonDate
            settings.gymID = gym.id
            try app.save([ProfileRecord(records.profile)])
            try app.save([settings])
            if savingGym { try app.save([gym]) }
            guard planned else { return app }
            _ = try today(app, december16)
            var block = try #require(app.read?.snapshot).generate(kind: .assessment, start: december(14))
            block.createdAt = noonDate
            block.updatedAt = noonDate
            try app.save([block])
            return app
        }

        @Test func aStandInGymIsNeverAsked() throws {
            // No stored gym: an answer would save the stand-in as a new gym over the person's own.
            let standIn = try Self.beforeTheQuestion(savingGym: false)
            let screen = try Self.today(standIn, Self.december16)
            #expect(screen.recovery == nil && screen.session != nil && standIn.read?.gym.asksAboutRecovery == true)

            let app = try Self.beforeTheQuestion(savingGym: true)
            let asked = try #require(try Self.today(app, Self.december16).recovery)
            #expect(asked.rooms.map(\.id) == ["sauna", "steamRoom"])
            #expect(asked.rooms.map(\.label) == [Apparatus.sauna.label, Apparatus.steamRoom.label])
            #expect(asked.popUp)

            // With a session running the row stays, and nothing pops up over it.
            _ = try LiveSessionTests.send(app, LiveSessionTests.request("start"), at: Self.december16)
            let running = try Self.today(app, Self.december16)
            #expect(running.live != nil && running.recovery == RecoveryQuestionView(rooms: asked.rooms, popUp: false))
        }

        @Test func aGymThatSaidItsRoomsIsNotAsked() throws {
            // Setup asked: "neither" is an answer too.
            #expect(try Self.today(try Self.setUp(), Self.december16).recovery == nil)
        }

        @Test func aClassLoggedTodayShowsLogged() throws {
            let tuesday = try Self.decemberAt(15)
            let app = try Self.setUp(at: tuesday, Self.withBJJ)
            let before = try Self.today(app, tuesday)
            #expect(
                before.declared == [
                    DeclaredView(recurringID: Self.bjjID, activity: ActivityType.bjj.label, timeOfDay: TimeOfDay.evening.label, logged: false)
                ])
            #expect(before.logged.isEmpty)

            let run = try Self.log(.running, 15, 8, minutes: 35, intensity: 7)
            try app.save([try Self.log(.bjj, 15, 18), run])
            let after = try Self.today(app, try Self.decemberAt(15, 20))
            #expect(after.declared.map(\.logged) == [true])
            #expect(after.logged == [LoggedView(id: run.id.uuidString, activity: ActivityType.running.label, minutes: 35, intensity: 7)])
            // Wednesday has no class, and nothing logged.
            let wednesday = try Self.today(app, Self.december16)
            #expect(wednesday.declared.isEmpty && wednesday.logged.isEmpty)
        }

        /// The day is the same in both zones, and the run isn't: half past midnight in Oslo is the evening before in London.
        @Test func aLogsDayFollowsTheZoneOfTheCall() throws {
            let app = try Self.setUp { try $0.save([try Self.log(.running, 16, 0, 30)]) }
            let oslo = try Self.today(app, Self.december16)
            let london = try Self.today(app, Self.december16, "Europe/London")
            #expect(oslo.today == "2026-12-16" && london.today == oslo.today)
            #expect(oslo.logged.count == 1 && london.logged.isEmpty)
        }

        /// A flight that lands on the same day: Thursday's class at half past midnight in Oslo was Wednesday's in New York, a day
        /// after Tuesday's, which is then no longer asked about. The status has to move, or no page would ask again.
        @Test func aZoneThatKeepsTheDayMovesTheRevision() throws {
            try LiftCoreSuites.preservingTZ {
                func call(from zone: String) throws -> (status: AppStatus, screen: TodayScreen) {
                    // Kotlin tells Foundation of the new zone before any call carries it (`DeviceZone`).
                    setenv("TZ", zone, 1)
                    _ = systemZoneChanged()
                    let status = try LiftAppTests.status(app.statusJSON(nowMillis: Self.december16, zoneID: zone))
                    return (status, try Self.today(app, Self.december16, zone))
                }
                let app = try Self.setUp(at: try Self.decemberAt(7), Self.withBJJ) { app in
                    try app.save([try Self.log(.bjj, 10, 0, 30), try Self.log(.running, 16, 0, 30)])
                }
                let oslo = try call(from: Self.oslo)
                #expect(oslo.screen.weekQuestions?.classes.map(\.day) == ["2026-12-08"] && oslo.screen.logged.count == 1)

                let newYork = try call(from: "America/New_York")
                #expect(newYork.status.today == oslo.status.today && newYork.screen.today == oslo.screen.today)
                #expect(newYork.status.revision == oslo.status.revision + 1)
                #expect(newYork.screen.weekQuestions == nil && newYork.screen.logged.isEmpty)
                // Asked again from there, nothing has moved; back home, it moves again.
                #expect(try call(from: "America/New_York").status == newYork.status)
                let home = try call(from: Self.oslo)
                #expect(home.status.revision == newYork.status.revision + 1 && home.screen == oslo.screen)
            }
        }

        @Test func theWeeksQuestionsAskAboutLastWeek() throws {
            let app = try Self.setUp(at: try Self.decemberAt(7), Self.withBJJ) { app in
                try app.save([try Self.session(10, "Lower A"), try Self.session(8, "Upper A")])
            }
            let week = try #require(try Self.today(app, Self.december16).weekQuestions)
            #expect(week.week == "2026-12-07" && week.end == "2026-12-13")
            #expect(week.sessions.map(\.day) == ["2026-12-08", "2026-12-10"] && week.sessions.map(\.title) == ["Upper A", "Lower A"])
            #expect(week.sessions.allSatisfy { $0.effort == nil } && week.recovered == nil)
            #expect(week.efforts == SessionEffort.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(week.recoveredQuestion == WeekAnswers.recoveredQuestion)
            #expect(week.recoveredChoices == Recovered.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            // Tuesday's class has nothing logged near it.
            #expect(
                week.classes == [
                    WeekClassView(
                        recurringID: Self.bjjID, day: "2026-12-08", activity: ActivityType.bjj.label, timeOfDay: TimeOfDay.evening.label)
                ])
        }

        @Test func theWeeksAnswersCross() throws {
            let first = try Self.session(8, "Upper A")
            let answers = WeekAnswers(week: Self.december(7), recovered: .mostly).setting(.tooMuch, for: first.id)
            let app = try Self.setUp { app in
                try app.save([first, try Self.session(10, "Lower A")])
                try app.save([answers])
            }
            let week = try #require(try Self.today(app, Self.december16).weekQuestions)
            #expect(week.sessions.map(\.id).first == first.id.uuidString)
            #expect(week.sessions.map(\.effort) == ["tooMuch", nil] && week.recovered == "mostly" && week.classes.isEmpty)
            // Put away, it isn't asked.
            try app.save([answers.puttingAway()])
            #expect(try Self.today(app, Self.december16).weekQuestions == nil)
        }

        @Test func aWeekOfClassesAloneDoesNotAskAboutRecovering() throws {
            let app = try Self.setUp(at: try Self.decemberAt(7), Self.withBJJ)
            let week = try #require(try Self.today(app, Self.december16).weekQuestions)
            #expect(week.sessions.isEmpty && week.recoveredQuestion == nil && week.classes.count == 1)
        }

        /// The board's lines for the four Today shows, from this app's own summary.
        static func lines(_ app: LiftApp, _ now: Date) throws -> [StatLine] {
            let state = try #require(app.read)
            let lift = LiftState(
                profile: try #require(state.profile), settings: state.settings, gym: state.gym, catalog: app.catalog, sessions: state.sessions,
                activities: state.activities, measurements: state.measurements, mobility: state.mobility, benchmarks: state.benchmarks,
                mesocycles: state.mesocycles, lifeModes: state.lifeModes, weeks: state.weeks, today: state.analysedOn, now: now)
            var summary = Analyst.summary(lift, try #require(state.analysis))
            summary.updated = now
            let lines = StatsBoard.lines(lift: summary, macro: nil, today: state.analysedOn)
            return TodayRows.scores.compactMap { stat in lines.first { $0.stat == stat } }
        }

        static let sixTests = MobilityTest.current.map {
            MobilityRecord(MobilityResult(test: $0, day: december(14), value: $0 == .deepSquatHold ? 45 : 2))
        }

        @Test func theScoresAreFourAndLiftsOwn() throws {
            let app = try Self.setUp { app in
                try app.save([try Self.session(8, "Upper A"), try Self.session(10, "Upper A")])
                try app.save(Self.sixTests)
            }
            let scores = try Self.today(app, Self.december16).scores
            #expect(scores.map(\.stat) == ["strength", "endurance", "agility", "discipline"])
            #expect(scores.map(\.label) == TodayRows.scores.map(\.label))
            let lines = try Self.lines(app, Date(timeIntervalSince1970: Double(Self.december16) / 1000))
            #expect(scores.map(\.score) == lines.map(\.score) && scores.map(\.trend) == lines.map(\.trend.rawValue))
            // The bench press and the tests scored theirs. Set up today, there's nothing planned yet for Discipline to go on.
            #expect(scores.first?.score != nil && scores.first { $0.stat == "agility" }?.score != nil)
            #expect(scores.last == ScoreView(stat: "discipline", label: StatKind.discipline.label, score: nil, trend: "notEnoughData", change: nil))
        }

        /// A month of scores behind it: the sample lifter's three weeks count from their first day.
        @Test func theScoresSayHowFarTheyMoved() throws {
            let app = try PlanScreenTests.seeded()
            let scores = try Self.today(app, Self.december16).scores
            #expect(scores.allSatisfy { $0.change?.period == "thisMonth" })
            #expect(try #require(scores.first?.change).points > 0)
            #expect(scores.map(\.change) == TodayRows.scores.map { app.read?.standings?.changes(over: .month)[$0].map(ScoreChangeView.init) })
        }

        /// The board drops a summary a month old. This one is made now, whatever the machine's clock says "now" is.
        @Test func theScoresGoByTheCallsMomentNotTheClock() throws {
            // 2060-01-05 12:00 UTC.
            let later: Int64 = 2_840_616_000_000
            let app = try Self.setUp(at: later) { app in
                try app.save(MobilityTest.current.map { MobilityRecord(MobilityResult(test: $0, day: Day(year: 2060, month: 1, day: 4), value: 2)) })
            }
            #expect(try Self.today(app, later).scores.first { $0.stat == "agility" }?.score != nil)
        }

        @Test func laterTodayIsTheDaysThenWhatMoved() throws {
            // The tests are in and the hips are the weakest: on a rest day, ten minutes for them this evening. In a crunch the
            // session's cardio is off the plan too, and a walk stands in for it.
            let app = try Self.setUp { app in
                try app.save(
                    MobilityTest.current.map { test in
                        MobilityRecord(
                            MobilityResult(test: test, day: Self.december(14), value: test == .hip9090 ? 0 : test == .deepSquatHold ? 60 : 3))
                    })
                try app.save([Self.lifeMode(.crunch(CrunchDials(minutesAvailable: 45)), 14, 20)])
            }
            let screen = try Self.today(app, Self.december16)
            let state = try #require(app.read)
            let days = try #require(state.analysis).quests
            let moved = TodayRows.moved(plan: state.snapshot?.plan(), dayQuests: days)
            #expect(days.count == 1 && moved.count == 1)
            #expect(screen.quests == days.map { QuestView($0, moved: false) } + moved.map { QuestView($0, moved: true) })
            let walk = try #require(moved.first)
            #expect(
                screen.quests.last == QuestView(id: walk.id, title: walk.title, detail: walk.detail, minutes: walk.minutes, moved: true))

            // What moved is the plan's to say, and nothing is planned while a session runs: the day's own stay.
            _ = try LiveSessionTests.send(app, LiveSessionTests.request("start"), at: Self.december16)
            #expect(try Self.today(app, Self.december16).quests == days.map { QuestView($0, moved: false) })
        }

        @Test func aShorterLineNamesFewerLifts() throws {
            let app = try Self.setUp(at: Self.monday)
            let session = try #require(try Self.today(app, Self.monday).session)
            let snapshot = try #require(app.read?.snapshot)
            let plan = try #require(snapshot.plan())
            let facts = [2, 1].map { HeroFacts.contents(plan: plan, catalog: snapshot.catalog, names: $0) }
            #expect(session.shorterLifts == facts.map { LiftNamesView(liftNames: $0.liftNames, moreLifts: $0.moreLifts) })
            #expect(session.liftNames.count == 3 && session.shorterLifts.map(\.liftNames.count) == [2, 1])
            // However many are named, they and the rest are all the lifts.
            #expect(session.shorterLifts.allSatisfy { $0.liftNames.count + $0.moreLifts == 3 + session.moreLifts })
        }

        @Test func aSessionRunningKeepsTheRestOfThePage() throws {
            let app = try Self.setUp(at: try Self.decemberAt(15), Self.withBJJ) { app in
                try app.save([Self.lifeMode(.illness(.aboveNeck), 15, nil)])
                try app.save([try Self.session(8, "Upper A")])
                try app.save([try Self.log(.running, 15, 8)])
            }
            let noon = try Self.decemberAt(15)
            let before = try Self.today(app, noon)
            _ = try LiveSessionTests.send(app, LiveSessionTests.request("start"), at: noon)
            let running = try Self.today(app, noon)
            #expect(running.live != nil && running.session == nil)
            #expect(running.banners.count == 1 && running.logged.count == 1 && running.declared.count == 1)
            #expect(running.banners == before.banners)
            #expect(running.logged == before.logged)
            #expect(running.declared == before.declared)
            #expect(running.actions == before.actions)
            #expect(running.scores == before.scores)
            #expect(running.weekQuestions != nil)
            #expect(running.weekQuestions == before.weekQuestions)
            // The assessment's row stays; its note is the plan's, and nothing is planned while a session runs, as on iOS.
            #expect(before.assessment?.note != nil && running.assessment?.note == nil)
            #expect(running.assessment?.week == before.assessment?.week)
        }

        @Test func aFinishedDayKeepsThePage() throws {
            let folder = try Self.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try LiveSessionTests.started(in: folder)
            var clock = 0
            let done = try LiveSessionTests.logEverything(app, from: start, clock: &clock)
            _ = try LiveSessionTests.finish(app, try #require(done.live?.id), at: LiveSessionTests.at(3000))
            let screen = try Self.today(app, LiveSessionTests.at(3060))
            #expect(screen.live == nil && screen.week.first?.trained == true)
            #expect(screen.assessment?.week == 1 && screen.scores.count == 4 && screen.scores.first?.score != nil)
            // Its own week's questions wait for Sunday.
            #expect(screen.weekQuestions == nil)
        }

        @Test func withoutABlockTheRestOfThePageStays() throws {
            let app = try Self.beforeTheQuestion(savingGym: true, planned: false)
            try app.save([Self.lifeMode(.vacation, 14, 20)])
            try app.save([try Self.session(8, "Upper A")])
            try app.save([try Self.log(.running, 16, 8)])
            let screen = try Self.today(app, Self.december16)
            #expect(!screen.hasBlock && screen.session == nil && screen.note == nil && screen.assessment == nil)
            #expect(screen.banners.count == 1 && screen.recovery?.popUp == true && screen.logged.count == 1)
            #expect(screen.weekQuestions?.sessions.count == 1 && screen.scores.count == 4 && screen.scores.first?.score != nil)
        }

        @Test func oneHandleAcrossMidnightAnswersTheNewDay() throws {
            let app = try Self.setUp(at: try Self.decemberAt(1)) { app in
                try app.save([try Self.session(8, "Upper A"), try Self.session(10, "Lower A")])
            }
            // 23:59:30 on Sunday, a minute later, and the clock set back again.
            let sunday = try Self.today(app, try Self.decemberAt(13, 23, 59, second: 30))
            let monday = try Self.today(app, try Self.decemberAt(14, 0, 0, second: 30))
            let back = try Self.today(app, try Self.decemberAt(13, 23, 59, second: 30))
            #expect(sunday.today == "2026-12-13" && sunday.week.first?.day == "2026-12-07")
            #expect(monday.today == "2026-12-14" && monday.week.first?.day == "2026-12-14")
            // Sunday asks about the week ending, Monday about the one before: the same week.
            #expect(sunday.weekQuestions?.week == "2026-12-07" && monday.weekQuestions?.week == "2026-12-07")
            #expect(back == sunday)
        }
    }
}
