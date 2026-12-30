import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The next session's widget through the bridge, over the lifter of `TodayScreenTests`: four days a week (Monday, Tuesday, Thursday
    /// and Saturday) from Monday 2026-10-19 in Oslo. What the card holds and which days change it is LiftEngine's
    /// (`NextSessionCardTests`); these are what crosses, and that it's what Today says.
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

        /// The days it changes, how each reads, what's done by then and what stands over it, a line each.
        private func readings(_ card: WidgetCard) -> [String] {
            card.readings.map { reading in
                let badge = reading.badge.map { " \($0.kind)\($0.week.map { " \($0)" } ?? "")\($0.label.map { " \($0)" } ?? "")" }
                return "\(reading.from) \(reading.day)\(reading.weekday.map { " \($0)" } ?? "") \(reading.done)\(badge ?? "")"
            }
        }

        /// The one that holds on a day, as Kotlin takes it.
        private func reading(_ card: WidgetCard, on day: String) throws -> WidgetReading {
            try #require(card.readings.last { $0.from <= day } ?? card.readings.first)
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
            #expect(card.planned == 4)
            #expect(
                readings(card) == [
                    "2026-10-18 next 1 0", "2026-10-19 today 0 assessment 1", "2026-10-20 past 0 assessment 1", "2026-10-26 past 0 assessment 2",
                    "2026-11-16 past 0",
                ])
            #expect(card.readings.map { $0.minutes != nil } == [true, true, false, false, false])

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
                    let now = try reading(card, on: "2026-10-19")
                    #expect(now.badge == badge && card.title == plain.title && now.minutes == session.minutes)
                    // The trip is over on the Sunday, and the block that waited for it begins.
                    let trip = kind == .vacation
                    #expect(readings(card).suffix(2) == ["2026-10-26 past 0 assessment \(trip ? 1 : 2)", "2026-11-\(trip ? 23 : 16) past 0"])
                    if case .crunch = kind {
                        #expect(session.minutes <= 20 && card.exercises != plain.exercises)
                        #expect(session.title == "Upper A · minimum dose" && card.title == "Upper A")
                    }
                }
            }
        }

        /// The Monday's session is done, and a trip begins on the Tuesday. Training days are Monday, Tuesday, Thursday and Saturday.
        @Test func widgetNamesNoDayOfATrip() throws {
            func readings(until end: Int, on day: Int = 0) throws -> [String] {
                let app = try Today.onboarded()
                let tuesday = Day(year: 2026, month: 10, day: 20)
                let trip = LifeModePeriod(kind: .vacation, start: tuesday, end: tuesday.adding(days: end), createdBy: .liftTrack)
                var session = try RecordAnswerTests.session()
                (session.id, session.start) = (UUID(), Date(timeIntervalSince1970: Double(Today.monday) / 1000 - 3 * 3600))
                session.end = session.start.addingTimeInterval(3600)
                (session.mesocycleID, session.dayID) = (
                    try app.database.all(Mesocycle.self).first?.id, try app.database.all(Mesocycle.self).first?.days.first?.id
                )
                try app.database.save([session])
                try app.database.save([LifeModeRecord(trip)])
                return try self.readings(card(app, Today.moment(day: day))).map { String($0.dropFirst(8).prefix(12)) }
            }
            // Home on the Thursday, and only in eight days.
            let short = Array(try readings(until: 1).prefix(4))
            #expect(short == ["18 next 4 0", "19 next 4 1 ", "20 next 4 1 ", "22 today 1 a"])
            let long = try readings(until: 7)
            #expect(long.allSatisfy { $0.contains("upNext") }, "\(long)")
            // On the trip's own Tuesday, and where it's still the Monday.
            let onIt = Array(try readings(until: 7, on: 1).prefix(2))
            #expect(onIt == ["19 upNext 1", "20 today 1 l"])
        }

        @Test func widgetAfterTheSessionIsDone() throws {
            try inAFolder { folder in
                let app = try mondayDone(in: folder)
                let card = try card(app, Live.at(700))
                #expect(card.title == (try Today.today(app, Live.at(700)).session?.title) && card.title != "Upper A")
                #expect(
                    readings(card) == [
                        "2026-10-18 next 2 0", "2026-10-19 next 2 1 assessment 1", "2026-10-20 today 1 assessment 1",
                        "2026-10-21 past 1 assessment 1", "2026-10-26 past 0 assessment 2", "2026-11-16 past 0",
                    ])
            }
        }

        /// The week before the deload, and the deload's own.
        @Test func widgetInAndOutOfADeload() throws {
            try inAFolder { folder in
                let app = try Today.seeded(in: folder, Today.addStandardBlock)
                let before = try card(app, Today.moment(day: 61))
                #expect(
                    readings(before) == [
                        "2026-12-18 next 6 0", "2026-12-19 today 0", "2026-12-20 past 0", "2026-12-21 past 0 deload", "2026-12-28 past 0",
                    ])
                let deload = try card(app, Today.moment(day: 68))
                #expect(
                    readings(deload) == [
                        "2026-12-25 next 6 0 deload", "2026-12-26 today 0 deload", "2026-12-27 past 0 deload", "2026-12-28 past 0",
                    ])
                // The badge says it, by the day.
                let session = try #require(try Today.today(app, Today.moment(day: 68)).session)
                let name = try #require(deload.title)
                #expect(session.title == "\(name) · deload")
            }
        }

        /// The night the clocks went back: Monday in Oslo, still Sunday in Los Angeles, from one and the same handle.
        @Test func widgetInANewZone() throws {
            let app = try Today.onboarded()
            let there = try card(app, Today.sundayNight, Today.losAngeles)
            #expect(
                readings(there) == [
                    "2026-10-24 next 1 0 assessment 1", "2026-10-26 today 0 assessment 2", "2026-10-27 past 0 assessment 2", "2026-11-16 past 0",
                ])
            let home = try card(app, Today.sundayNight)
            #expect(
                readings(home) == [
                    "2026-10-25 next 1 0 assessment 1", "2026-10-26 today 0 assessment 2", "2026-10-27 past 0 assessment 2",
                    "2026-11-02 past 0 assessment 3", "2026-11-16 past 0",
                ])
        }

        /// Asked for in Oslo half an hour into the Monday, and read at that moment in Los Angeles with nobody to ask again: it says of the
        /// Sunday there what Swift would, with the session a day off and the week's own count.
        @Test func widgetReadWhereItsStillTheDayBefore() throws {
            try inAFolder { folder in
                let app = try mondayDone(in: folder)
                let taken = try reading(card(app, Today.sundayNight), on: "2026-10-25")
                let asked = try reading(card(app, Today.sundayNight, Today.losAngeles), on: "2026-10-25")
                #expect(taken.day == "next" && taken.weekday == 1 && taken.done == 1 && taken.minutes != nil)
                #expect(taken.badge == WidgetBadge(kind: "assessment", week: 1, label: nil))
                #expect(asked.day == taken.day && asked.weekday == taken.weekday && asked.done == taken.done && asked.badge == taken.badge)
            }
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
                #expect(
                    readings(ahead) == [
                        "2026-10-21 next 1 1 assessment 1", "2026-10-22 next 1 2 assessment 1", "2026-10-26 today 0 assessment 2",
                        "2026-10-27 past 0 assessment 2", "2026-11-16 past 0",
                    ])
                var days: Set<String> = []
                for hour in 0..<(4 * 24) {
                    let moment = thursday + Int64(hour) * 3_600_000
                    let day = try Today.today(app, moment).today
                    let said = try reading(ahead, on: day)
                    guard said.day != "past" else { continue }
                    let then = try reading(card(app, moment), on: day)
                    #expect(then.day == said.day && then.weekday == said.weekday, "\(hour) h")
                    #expect(then.done == said.done && then.badge == said.badge, "\(hour) h")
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
                let reading = WidgetReading(from: "2026-10-19", day: "upNext", weekday: nil, badge: nil, minutes: nil, done: 0)
                #expect(try card(app) == WidgetCard(title: nil, exercises: [], planned: 0, readings: [reading]))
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
