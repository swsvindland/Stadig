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

        static func today(_ app: LiftApp, _ nowMillis: Int64, _ zone: String = oslo) throws -> TodayScreen {
            try JSONDecoder().decode(TodayScreen.self, from: Data(app.todayJSON(nowMillis: nowMillis, zoneID: zone).utf8))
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
            #expect(throws: LiftCoreError.unknownTimeZone("Mars/Olympus")) { try app.todayJSON(nowMillis: Self.monday, zoneID: "Mars/Olympus") }
        }
    }
}
