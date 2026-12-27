import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The next session's widget through the bridge, over the lifter of `TodayScreenTests`: four days a week (Monday, Tuesday, Thursday
    /// and Saturday) from Monday 2026-10-19 in Oslo. What the card holds is LiftEngine's (`NextSessionCardTests`) and which days change it
    /// SystemCore's (`NextSessionDayTests`); these are what crosses, and that it's what Today says.
    @Suite("The next session's widget")
    struct WidgetScreenTests: SheetSuite {
        typealias Live = LiveSessionTests

        private func widget(_ app: LiftApp, _ millis: Int64 = Today.monday, _ zone: String = Today.oslo) throws -> WidgetScreen {
            try Self.decoded(app.widgetJSON(nowMillis: millis, zoneID: zone))
        }

        private func card(_ app: LiftApp, _ millis: Int64 = Today.monday, _ zone: String = Today.oslo) throws -> WidgetCard {
            try #require(try widget(app, millis, zone).card)
        }

        private func inAFolder(_ body: (URL) throws -> Void) throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            try body(folder)
        }

        /// The days it changes, how each reads and what's done by then, a line each.
        private func readings(_ card: WidgetCard) -> [String] {
            card.readings.map { "\($0.from) \($0.day)\($0.weekday.map { " \($0)" } ?? "") \($0.done)" }
        }

        /// Monday's session kept, a set of it done.
        private func mondayDone(in folder: URL) throws -> LiftApp {
            let (app, id, _) = try Live.logged(in: folder)
            #expect(try Live.finish(app, id, at: Live.at(600)).summaryID == id)
            return app
        }

        @Test func widgetBeforeSetupHasNoCard() throws {
            #expect(try widget(LiftApp(path: "", inMemory: true)).card == nil)
        }

        @Test func widgetSaysWhatTodaySays() throws {
            let app = try Today.onboarded()
            let session = try #require(try Today.today(app, Today.monday).session)
            let card = try card(app)
            #expect(card.title == session.title && card.readings.first?.minutes == session.minutes && session.minutes > 0)
            #expect(card.exercises.count == min(5, session.liftNames.count + session.moreLifts))
            #expect(card.badge == WidgetBadge(kind: "assessment", week: 1, label: nil) && card.planned == 4)
            #expect(readings(card) == ["2026-10-19 today 0", "2026-10-20 past 0", "2026-10-26 past 0"])
            #expect(card.readings.map { $0.minutes != nil } == [true, false, false])

            // The lifts are the ones that Start brings, and the widget says no other for one running.
            let live = try #require(try Live.send(app, Live.request("start")).live)
            #expect(Array(live.others.map(\.name).prefix(card.exercises.count)) == card.exercises)
            #expect(try self.card(app) == card)
        }

        /// A crunch cuts today's session down, on Today and here, and a trip keeps from training.
        @Test func widgetGoesByTheLifeModes() throws {
            let plain = try card(Today.onboarded())
            for (kind, badge) in [
                (LifeModeKind.crunch(CrunchDials(minutesAvailable: 20, equipment: .hotelGym)), WidgetBadge(kind: "assessment", week: 1, label: nil)),
                (.vacation, WidgetBadge(kind: "life", week: nil, label: "Vacation")),
            ] {
                try inAFolder { folder in
                    let app = try Today.seeded(in: folder) { first in
                        let monday = Day(year: 2026, month: 10, day: 19)
                        let period = LifeModePeriod(kind: kind, start: monday, end: monday.adding(days: 6), createdBy: .liftTrack)
                        try first.database.save([LifeModeRecord(period)])
                    }
                    let session = try #require(try Today.today(app, Today.monday).session)
                    let card = try card(app)
                    #expect(card.badge == badge && card.title == session.title && card.readings.first?.minutes == session.minutes)
                    if case .crunch = kind { #expect(session.minutes <= 20 && card.exercises != plain.exercises) }
                }
            }
        }

        @Test func widgetAfterTheSessionIsDone() throws {
            try inAFolder { folder in
                let app = try mondayDone(in: folder)
                let card = try card(app, Live.at(700))
                #expect(card.title == (try Today.today(app, Live.at(700)).session?.title) && card.title != "Upper A")
                #expect(readings(card) == ["2026-10-19 next 2 1", "2026-10-20 today 1", "2026-10-21 past 1", "2026-10-26 past 0"])
            }
        }

        /// The night the clocks went back: Monday in Oslo, still Sunday in Los Angeles, from one and the same handle.
        @Test func widgetInANewZone() throws {
            let app = try Today.onboarded()
            let there = try card(app, Today.sundayNight, Today.losAngeles)
            #expect(readings(there) == ["2026-10-25 next 1 0", "2026-10-26 today 0", "2026-10-27 past 0"])
            let home = try card(app, Today.sundayNight)
            #expect(readings(home) == ["2026-10-26 today 0", "2026-10-27 past 0", "2026-11-02 past 0"])
        }

        /// What was said ahead on the Thursday, with the week's two sessions done, is what's said each hour from then until the Monday's is
        /// over, through the night with an hour more.
        @Test func widgetReadingsAcrossTheEndOfSummerTime() throws {
            try inAFolder { folder in
                var answers = Today.answers
                answers.daysPerWeek = 2
                answers.preferredDays = [1, 4]
                let app = try Today.seeded(in: folder, answers: answers) { first in
                    let block = try #require(try first.database.all(Mesocycle.self).first)
                    try first.database.save(
                        [19, 22].enumerated().map { index, day in
                            let start = Date(timeIntervalSince1970: Double(Today.moment(day: day - 19)) / 1000)
                            return SessionRecord(
                                start: start, end: start.addingTimeInterval(3600), title: block.days[index].name, mesocycleID: block.id,
                                dayID: block.days[index].id, exercises: [])
                        })
                }
                // Thursday the 22nd, an hour after the week's second.
                let thursday = Today.moment(day: 3) + 2 * 3_600_000
                let ahead = try card(app, thursday)
                #expect(readings(ahead) == ["2026-10-22 next 1 2", "2026-10-26 today 0", "2026-10-27 past 0"])
                var days: Set<String> = []
                for hour in 0..<(4 * 24) {
                    let moment = thursday + Int64(hour) * 3_600_000
                    let day = try Today.today(app, moment).today
                    let reading = try #require(ahead.readings.last { $0.from <= day })
                    guard reading.day != "past" else { continue }
                    let then = try #require(try card(app, moment).readings.first)
                    #expect(then.from == day, "\(hour) h")
                    #expect(then.day == reading.day && then.weekday == reading.weekday && then.done == reading.done, "\(hour) h")
                    days.insert(day)
                }
                #expect(days.sorted() == (22...26).map { "2026-10-\($0)" })
            }
        }

        /// Set up, and with no block to plan from.
        @Test func widgetWithNothingNextHasNoTitle() throws {
            try inAFolder { folder in
                let app = try Today.seeded(in: folder) { first in
                    try first.delete(Mesocycle.self, ids: first.database.all(Mesocycle.self).map(\.id), now: Today.noonDate)
                }
                let reading = WidgetReading(from: "2026-10-19", day: "upNext", weekday: nil, minutes: nil, done: 0)
                #expect(try card(app) == WidgetCard(title: nil, badge: nil, exercises: [], planned: 0, readings: [reading]))
            }
        }

        @Test func anEraseLeavesNoCard() throws {
            try inAFolder { folder in
                let app = try mondayDone(in: folder)
                #expect(try card(app, Live.at(700)).title != nil)
                _ = try app.debugErase(nowMillis: Live.at(800), zoneID: Today.oslo)
                #expect(try widget(app, Live.at(900)).card == nil)
            }
        }

        @Test func askedFirstItClosesAnOldSession() throws {
            try Self.expectClosesAnOldSession([("the widget", { app, late in _ = try self.widget(app, late) })])
        }
    }
}
