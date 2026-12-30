import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// The calls for what shows outside the window, as Kotlin makes them.
enum HandOutside {
    static func page(_ app: MacroApp, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroOutside {
        try HandLog.decode(app.outsideJSON(nowMillis: millis, zoneID: zone))
    }

    static func settings(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroReminderSettings {
        try HandLog.decode(app.remindersJSON(nowMillis: millis, zoneID: HandLog.newYork))
    }

    @discardableResult
    static func change(
        _ app: MacroApp, _ kind: String, on: Bool? = nil, _ time: String? = nil, _ minutes: Int? = nil, action: String = UUID().uuidString,
        at millis: Int64 = HandLog.now
    ) throws -> MacroReminderSettings {
        let request = BridgeJSON.string(MacroReminderChange(action: action, kind: kind, on: on, time: time, minutes: minutes))
        return try HandLog.decode(app.changeReminderJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }
}

extension MacroCoreSuites {
    /// What's said, shown and read outside the window, all of it ahead. When a reminder comes, what a widget says at a moment and what a fast
    /// comes to are NutritionEngine's (`DoseRemindersTests`, `FastOutlookTests`, `MacroSnapshotTests`), so these are about which records, which
    /// day and which zone they get, and what crosses.
    @Suite("Macro outside its window")
    struct MacroOutsideTests {
        typealias Hand = HandOutside

        private static let fishOil = HandTrackers.fishOil
        /// Half a tablet at midday and at bedtime.
        private static let vitaminD = HandTrackers.supplement(
            "Vitamin D 2.5", [Dose(time: .midday, count: 0.5), Dose(time: .bedtime, count: 0.5)], unit: "tablet", [("Vitamin D3", 25, "mcg")])
        private static let dinner = HandLog.food("Dinner", 700, at: HandLog.at(19, daysAgo: 1))
        private static let seven = HandLog.at(7)

        /// Somebody with two supplements who is reminded of them, and last night's dinner.
        private static func app(
            _ stack: [Supplement] = [fishOil, vitaminD], entries: [FoodEntry] = [dinner], logs: [SupplementLog] = [], fasts: [Fast] = [],
            path: String? = nil, _ change: (inout MacroSettings) -> Void = { _ in }
        ) throws -> MacroApp {
            try HandTrackers.app(stack, entries: entries, logs: logs, fasts: fasts, path: path) {
                $0.supplementReminders = true
                change(&$0)
            }
        }

        /// On a coach's 2,100 kcal, 180 g of protein, 210 of carbs and 60 of fat.
        private static func coached(_ entries: [FoodEntry]) throws -> MacroApp {
            let app = try app(entries: entries)
            try app.database.save([HandPlan.own(-6, plan: nil)])
            return app
        }

        private static func fast(_ hours: Double = 16, from millis: Int64 = HandLog.at(19, daysAgo: 1), end: Int64? = nil) -> Fast {
            HandTrackers.fast(from: millis, hours: hours, end: end)
        }

        private static func dose(_ supplement: Supplement, _ place: Int, _ count: Double, _ unit: String) -> MacroReminderDose {
            MacroReminderDose(
                supplement: supplement.id.uuidString, dose: supplement.doses[place].id.uuidString, name: supplement.name,
                serving: MacroServing(count: count, unit: unit))
        }

        // MARK: Reminders of doses

        @Test func aMorningsReminders() throws {
            let reminders = try Hand.page(try Self.app(), at: Self.seven).reminders
            let (today, tomorrow) = (HandLog.today, HandTrackers.day(-1))
            #expect(reminders.doses.count == 12 && Set(reminders.doses.map(\.day)) == [today, tomorrow, HandTrackers.day(-2)])
            #expect(
                reminders.doses.prefix(5).map(\.id) == [
                    "dose-\(today)-morning", "dose-\(today)-midday", "dose-\(today)-evening", "dose-\(today)-bedtime", "dose-\(tomorrow)-morning",
                ])
            #expect(
                reminders.doses.prefix(1) == [
                    MacroDoseReminder(
                        id: "dose-2026-12-14-morning", day: today, minutes: 480, untilMinutes: 750, title: "Morning supplements",
                        doses: [Self.dose(Self.fishOil, 0, 2, "softgels")], time: "morning")
                ])
            // The name with its own number, and the amount as one: Kotlin writes that as the phone does.
            #expect(reminders.doses[3].doses == [Self.dose(Self.vitaminD, 1, 0.5, "tablet")] && reminders.doses[3].minutes == 1_350)
            #expect(reminders.doses[2].untilMinutes == 1_350, "till bedtime comes")
            #expect(reminders.doses[3].untilMinutes == 1_470, "two hours after half past ten")
            #expect(reminders.fast.isEmpty)
        }

        @Test func onlyThoseStillToCome() throws {
            let app = try Self.app()
            let reminders = try Hand.page(app).reminders
            #expect(reminders.doses.first?.id == "dose-2026-12-14-midday" && reminders.doses.count == 11)
            #expect(reminders.open.map(\.id).contains("dose-2026-12-14-morning"), "it's in the shade, with its dose open")
            #expect(try Hand.page(app, at: HandLog.at(8)).reminders.doses.count == 11, "nor one whose time is now")
        }

        @Test func offThereAreNone() throws {
            let off = try Hand.page(try Self.app { $0.supplementReminders = nil }, at: Self.seven).reminders
            #expect(off.doses.isEmpty && off.open.count == 8, "off until they're turned on, and one that was given stays")
            #expect(!off.saysDoses, "and what's late isn't given any more")
            let untracked = try Hand.page(try Self.app { $0.tracksSupplements = false }, at: Self.seven).reminders
            #expect(untracked.doses.isEmpty && untracked.open.isEmpty && !untracked.saysDoses)
            var paused = Self.vitaminD
            paused.paused = true
            let one = try Hand.page(try Self.app([Self.fishOil, paused]), at: Self.seven).reminders
            #expect(Set(one.doses.map(\.time)) == ["morning", "evening"] && one.open.count == 4)
        }

        /// Yesterday's, given at half past eleven, is looked at past midnight.
        @Test func aMarkedDoseLeavesOpen() throws {
            let app = try Self.app()
            let yesterday = HandLog.yesterday
            func open() throws -> [String] { try Hand.page(app, at: Self.seven).reminders.open.map(\.id) }
            #expect(
                try open() == [yesterday, HandLog.today].flatMap { day in ["morning", "midday", "evening", "bedtime"].map { "dose-\(day)-\($0)" } })
            _ = try HandTrackers.mark(app, HandTrackers.ids(Self.fishOil, 0), at: Self.seven)
            _ = try HandTrackers.mark(app, HandTrackers.ids(Self.vitaminD, 1), on: yesterday, at: Self.seven)
            let left = try open()
            #expect(left.count == 6 && !left.contains("dose-\(HandLog.today)-morning") && !left.contains("dose-\(yesterday)-bedtime"))
            #expect(try Hand.page(app, at: Self.seven).reminders.doses.first?.time == "midday")
        }

        /// Given late, a reminder has what's open then: nobody is told to take what they've taken.
        @Test func openHasWhatsStillOpen() throws {
            var both = Self.vitaminD
            both.doses.append(Dose(time: .morning, count: 1))
            let app = try Self.app([Self.fishOil, both])
            let ahead = try Hand.page(app, at: Self.seven).reminders
            let today = ahead.open.filter { $0.day == HandLog.today }
            #expect(today == Array(ahead.doses.prefix(4)) && ahead.saysDoses, "the same reminder, before its time and after")
            let late = HandLog.at(8, 20)
            _ = try HandTrackers.mark(app, HandTrackers.ids(Self.fishOil, 0), at: late)
            let morning = try #require(try Hand.page(app, at: late).reminders.open.first { $0.id == "dose-2026-12-14-morning" })
            #expect(morning.doses == [Self.dose(both, 2, 1, "tablet")] && morning.minutes == 480 && morning.untilMinutes == 750)
        }

        @Test func skippedIsMarked() throws {
            let app = try Self.app()
            _ = try HandTrackers.mark(app, HandTrackers.ids(Self.fishOil, 0), "skipped", at: Self.seven)
            let reminders = try Hand.page(app, at: Self.seven).reminders
            #expect(!reminders.open.map(\.id).contains("dose-2026-12-14-morning") && reminders.doses.first?.id == "dose-2026-12-14-midday")
        }

        /// "Taken" on last night's reminder, at twenty past midnight: it's the time of day's "Take all", of what the reminder named.
        @Test func takenFromAReminder() throws {
            let app = try Self.app()
            let given = try #require(try Hand.page(app).reminders.doses.first { $0.id == "dose-2026-12-14-bedtime" })
            let late = HandLog.at(24, 20)
            let taken = try HandTrackers.mark(
                app, given.doses.map { MacroDoseID(supplement: $0.supplement, dose: $0.dose) }, time: given.time, on: given.day, at: late)
            #expect(taken.kind == "saved")
            #expect(try HandTrackers.logs(app).map(\.day) == [HandTrackers.today] && HandTrackers.logs(app).map(\.count) == [0.5])
            #expect(try !Hand.page(app, at: late).reminders.open.map(\.id).contains(given.id))
        }

        // MARK: The fast

        @Test func noFastNoNotice() throws {
            #expect(try Hand.page(try Self.app()).fast == nil)
            let over = try Hand.page(try Self.app(fasts: [Self.fast(end: HandLog.at(8))]))
            #expect(over.fast == nil && over.reminders.fast.isEmpty)
            // One that came with a backup, and meal timing off.
            let off = try Hand.page(try Self.app(fasts: [Self.fast()]) { $0.tracksMealTiming = false })
            #expect(off.fast == nil && off.reminders.fast.isEmpty && off.widgets.fast.isEmpty && !off.widgets.tracksMealTiming)
            #expect(!off.reminders.saysFast)
        }

        @Test func aFastsHours() throws {
            let fast = Self.fast(36)
            let outside = try Hand.page(try Self.app(fasts: [fast]))
            let hours = outside.reminders.fast
            #expect(hours.map(\.hour) == ["phase-24", "goal-36"] && hours.map(\.fast) == [fast.id.uuidString, fast.id.uuidString])
            #expect(hours.map(\.atMillis) == [HandLog.at(19), HandLog.at(31)] && hours.map(\.untilMillis) == [HandLog.at(31), HandLog.at(43)])
            // iOS's own words and ids.
            let reminders = Fasting.reminders(fast, nextMeal: nil, now: MacroCoreSuites.MacroAppTests.date(HandLog.now))
            #expect(hours.map(\.id) == reminders.map(\.id) && hours.map(\.title) == reminders.map(\.milestone.title))
            #expect(hours.map(\.text) == reminders.map(\.milestone.body) && hours[0].text.contains("odium"), "salt matters from a day on")

            let notice = try #require(outside.fast)
            #expect(notice.id == fast.id.uuidString && notice.overMillis == HandLog.at(43) && notice.faces.count == 2)
            #expect(
                notice.faces[0]
                    == MacroFastFace(
                        fromMillis: HandLog.now, startMillis: HandLog.at(19, daysAgo: 1), goalMillis: HandLog.at(31), phase: "Fat burning",
                        next: "Ketosis", nextMillis: HandLog.at(19)))
        }

        /// The notice isn't the alerts': as on the iPhone, it stays with them off.
        @Test func alertsOffKeepsTheNotice() throws {
            let outside = try Hand.page(try Self.app(fasts: [Self.fast()]) { $0.fastAlerts = false })
            #expect(outside.fast != nil && outside.reminders.fast.isEmpty && !outside.reminders.doses.isEmpty)
            #expect(!outside.reminders.saysFast && outside.reminders.saysDoses, "each has its own")
        }

        @Test func aMealForLaterIsTheEnd() throws {
            let lunch = HandLog.food("Lunch", 500, at: HandLog.at(12))
            let app = try Self.app(entries: [Self.dinner, lunch], fasts: [Self.fast(36)])
            let outside = try Hand.page(app)
            #expect(outside.fast?.overMillis == HandLog.at(12) && outside.fast?.faces.count == 1)
            #expect(outside.reminders.fast.isEmpty, "the day and the goal come after it")
            #expect(
                outside.widgets.fast.map(\.kind) == ["fasting", "since"] && outside.widgets.fast.map(\.fromMillis) == [HandLog.now, HandLog.at(12)])
            #expect(outside.widgets.fast[1].countsFromMillis == HandLog.at(12))
            // Taken off again, the fast's hours are back.
            try app.delete(FoodEntry.self, ids: [lunch.id], try HandLog.moment())
            #expect(try Hand.page(app).reminders.fast.count == 2)
        }

        /// The dessert that's logged for nine moves the hours by as much, and they're said ahead as they'll be.
        @Test func dessertForLaterMovesTheHours() throws {
            let (evening, dessert) = (HandLog.at(20, 30, daysAgo: 1), HandLog.food("Dessert", 200, at: HandLog.at(21, daysAgo: 1)))
            let app = try Self.app(
                entries: [HandLog.food("Dinner", 700, at: HandLog.at(20, 20, daysAgo: 1)), dessert], fasts: [Self.fast(from: evening)])
            let ahead = try Hand.page(app, at: evening)
            #expect(ahead.reminders.fast.map(\.atMillis) == [HandLog.at(9), HandLog.at(13)])
            #expect(ahead.fast?.faces.prefix(2).map(\.startMillis) == [evening, HandLog.at(21, daysAgo: 1)])
            let then = try Hand.page(app, at: HandLog.at(22, daysAgo: 1))
            #expect(then.reminders.fast == ahead.reminders.fast && then.fast?.overMillis == ahead.fast?.overMillis)
        }

        /// The last bite of a dessert that has begun is too small for a meal alone, and moves the start with what's been eaten of it: so it's
        /// worked out from the fast as it's stored, not from the start that the first of it has moved already.
        @Test func theRestOfADessertIsWithTheFirst() throws {
            let evening = HandLog.at(20, 30, daysAgo: 1)
            let app = try Self.app(
                entries: [
                    HandLog.food("Dinner", 700, at: HandLog.at(20, 20, daysAgo: 1)), HandLog.food("Dessert", 200, at: HandLog.at(21, daysAgo: 1)),
                    HandLog.food("Milk", 30, at: HandLog.at(21, 30, daysAgo: 1)),
                ], fasts: [Self.fast(from: evening)])
            let ahead = try Hand.page(app, at: HandLog.at(21, 15, daysAgo: 1))
            #expect(ahead.fast?.faces.prefix(2).map(\.startMillis) == [HandLog.at(21, daysAgo: 1), HandLog.at(21, 30, daysAgo: 1)])
            #expect(ahead.reminders.fast.map(\.atMillis) == [HandLog.at(9, 30), HandLog.at(13, 30)])
            #expect(try Hand.page(app, at: HandLog.at(22, daysAgo: 1)).reminders.fast == ahead.reminders.fast)
        }

        @Test func forgottenTwelveHoursPast() throws {
            let app = try Self.app(fasts: [Self.fast()])
            let outside = try Hand.page(app)
            #expect(outside.fast?.overMillis == HandLog.at(23) && outside.widgets.fast.map(\.kind) == ["fasting", "fasting", "since"])
            #expect(outside.widgets.fast.map(\.phase) == ["Fat burning", "Ketosis", nil])
            #expect(outside.widgets.fast.map(\.symbol) == ["flame", "bolt.heart", "fork.knife"])
            #expect(outside.widgets.fast.map(\.goalHours) == [16, 16, nil] && outside.widgets.fast[0].towardMillis == HandLog.at(11))
            #expect(outside.widgets.fast[2].countsFromMillis == HandLog.at(19, daysAgo: 1) && outside.widgets.fast[2].fromMillis == HandLog.at(23))
            #expect(outside.widgets.fast.allSatisfy { $0.untilMillis == nil })
            let past = try Hand.page(app, at: HandLog.at(23, 1))
            #expect(past.fast == nil && past.reminders.fast.isEmpty && past.widgets.fast.map(\.kind) == ["since"])
            // With no meal before it, there's nothing to count from then.
            let alone = try Hand.page(try Self.app(entries: [], fasts: [Self.fast()])).widgets.fast
            #expect(alone.map(\.kind) == ["fasting", "fasting"] && alone.map(\.untilMillis) == [nil, HandLog.at(23)])
        }

        /// A long fast's end can be days ahead, further than the widgets' two days of food.
        @Test func aMealInThreeDaysIsTheEnd() throws {
            let lunch = HandLog.food("Lunch", 500, at: HandLog.at(12, daysAgo: -3))
            let outside = try Hand.page(try Self.app(entries: [Self.dinner, lunch], fasts: [Self.fast(96)]))
            #expect(outside.fast?.overMillis == HandLog.at(12, daysAgo: -3))
            let last = try #require(outside.widgets.fast.last)
            #expect(last.kind == "since" && last.fromMillis == HandLog.at(12, daysAgo: -3) && last.countsFromMillis == last.fromMillis)
        }

        @Test func pastADayTheNextPhase() throws {
            let notice = try #require(try Hand.page(try Self.app(fasts: [Self.fast(96)]), at: HandLog.at(20)).fast)
            #expect(notice.faces.map(\.phase) == ["Ketosis", "Deep ketosis"] && notice.faces.map(\.next) == ["Deep ketosis", nil])
            #expect(notice.faces.map(\.nextMillis) == [HandLog.at(67), nil] && notice.faces[1].fromMillis == HandLog.at(67))
        }

        // MARK: The widgets

        @Test func twoDaysOfReadings() throws {
            let app = try Self.coached([
                Self.dinner, HandLog.food("Eggs", 300, at: HandLog.at(8)), HandLog.food("Dinner", 800, at: HandLog.at(19)),
                HandLog.food("Lunch", 600, at: HandLog.at(36)), HandLog.food("Lunch", 500, at: HandLog.at(60)),
            ])
            let widgets = try Hand.page(app).widgets
            #expect(widgets.today.day == HandLog.today && widgets.tomorrow.day == HandTrackers.day(-1))
            #expect(widgets.today.readings.map(\.fromMillis) == [nil, HandLog.at(19)] && widgets.today.readings.map(\.eaten) == [1_100, 1_100])
            #expect(widgets.today.readings.map(\.counted) == ["logged", "eaten"] && widgets.today.readings.map(\.kind) == ["left", "left"])
            #expect(widgets.today.readings[0].kcal == 1_000 && widgets.today.readings[0].target == 2_100)
            #expect(abs((widgets.today.readings[0].fraction ?? 0) - 1_100 / 2_100) < 0.000_1)
            #expect(widgets.today.readings[0].macros.map(\.key) == ["protein", "carbs", "fat"])
            #expect(
                widgets.today.readings[0].macros.map(\.grams) == [136, 122, 27] && widgets.today.readings[0].macros.allSatisfy { $0.kind == "left" })
            #expect(widgets.tomorrow.readings.map(\.fromMillis) == [nil, HandLog.at(36)] && widgets.tomorrow.readings.map(\.eaten) == [600, 600])
            // One reading for every day after, so without the lunch on the first of them.
            #expect(widgets.after.eaten == 0 && widgets.after.kcal == 2_100 && widgets.after.target == 2_100 && widgets.after.fromMillis == nil)
            #expect(widgets.after.counted == "eaten" && widgets.after.kind == "left")
        }

        @Test func aDayThatsOver() throws {
            let reading = try #require(
                try Hand.page(try Self.coached([HandLog.food("Feast", 9_000, at: HandLog.at(8))])).widgets.today.readings.first)
            #expect(reading.kind == "over" && reading.kcal == 6_900 && reading.eaten == 9_000 && reading.fraction == 1)
            #expect(reading.macros.map(\.grams) == [0, 0, 0] && reading.macros.allSatisfy { $0.kind == "left" && $0.fraction == 1 })
        }

        /// What the iPhone's widgets would say of the same records, once everything is worked out.
        @Test func asTheIPhonesSay() throws {
            let app = try Self.app(
                entries: [Self.dinner, HandLog.food("Eggs", 300, at: HandLog.at(0, 30)), HandLog.food("Dinner", 800, at: HandLog.at(19))],
                fasts: [Self.fast(from: HandLog.at(1))])
            try app.put([WeighIn(date: MacroAppTests.date(HandLog.at(8)), kg: 81, updatedAt: MacroAppTests.date(HandLog.now))], try HandLog.moment())
            _ = try HandLog.settle(app)
            let widgets = try Hand.page(app).widgets
            let (records, moment) = (try #require(app.records), try HandLog.moment())
            let snapshot = MacroSnapshot(
                try #require(app.analysed?.analysis), today: moment.today, weighIns: records.weighIns, log: records.foodLog, tracksMealTiming: true,
                calendar: moment.calendar, updated: moment.now)
            for (reading, time) in zip(widgets.today.readings, [HandLog.now, HandLog.at(19)]) {
                let theirs = LeftTodayReading(snapshot, at: MacroAppTests.date(time), calendar: moment.calendar)
                #expect(reading.kind == theirs.kind.rawValue && reading.kcal == theirs.kcal && reading.eaten == theirs.eaten)
                #expect(reading.counted == theirs.counted.rawValue && reading.macros.map(\.grams) == theirs.macros.map(\.grams))
                #expect(reading.badge == theirs.badge && reading.weighed == theirs.weighedToday && reading.weighed)
            }
            #expect(widgets.tomorrow.readings.map(\.weighed) == [false])
            for reading in widgets.fast {
                let theirs = try #require(FastReading.at(MacroAppTests.date(reading.fromMillis + 1), snapshot: snapshot))
                #expect(reading.kind == theirs.kind.rawValue && reading.countsFromMillis == theirs.from.wholeMilliseconds)
                #expect(reading.phase == theirs.phase?.title && reading.symbol == theirs.symbol)
            }
            #expect(widgets.fast.count == 3)
        }

        /// A tap's food, dose or fast is in the shade and in the widgets at once: none of it waits until the day has been worked out again.
        @Test func nothingWaitsForSettle() throws {
            let gummy = HandTrackers.gummy
            let app = try Self.app([Self.fishOil, gummy])
            _ = try HandLog.settle(app)
            func isTheSameSettled(_ of: String, eaten: Int) throws {
                var before = try Hand.page(app)
                let analyses = app.analyses
                #expect(before.widgets.today.readings[0].eaten == eaten, "\(of)")
                _ = try HandLog.settle(app)
                #expect(app.analyses == analyses + 1, "\(of): it hadn't settled")
                let after = try Hand.page(app)
                before.revision = after.revision
                #expect(before == after, "\(of)")
            }
            try app.put([HandLog.food("Toast", 200, at: HandLog.at(8, 30))], try HandLog.moment())
            try isTheSameSettled("food", eaten: 200)
            _ = try HandTrackers.mark(app, HandTrackers.ids(gummy))
            try isTheSameSettled("a dose with calories in it", eaten: 230)
            try app.put([HandLog.food("Lunch", 600, at: HandLog.at(13))], try HandLog.moment())
            try isTheSameSettled("food for later", eaten: 830)
            _ = try HandFast.start(app, HandFast.draft())
            try isTheSameSettled("a fast", eaten: 830)
            #expect(try Hand.page(app).fast?.overMillis == HandLog.at(13))
        }

        // MARK: Clocks, zones and setup

        /// The night New York's clocks go forward, on 14 March 2027: a dose stays at its time on the clock, and a fast's hours are hours.
        @Test func theClocksChangeTonight() throws {
            let evening = try #require(try? Date("2027-03-13T20:00:00-05:00", strategy: .iso8601)).wholeMilliseconds
            let dinner = HandLog.food("Dinner", 700, at: evening)
            let lunch = HandLog.food("Lunch", 500, at: evening + 15 * HandLog.hour)
            let app = try Self.app(entries: [dinner, lunch], fasts: [Self.fast(from: evening)])
            let outside = try Hand.page(app, at: evening + HandLog.hour)
            let morning = try #require(outside.reminders.doses.first { $0.time == "morning" })
            #expect(morning.day == "2027-03-14" && morning.minutes == 480 && morning.untilMinutes == 750)
            #expect(outside.reminders.fast.map(\.atMillis) == [evening + 12 * HandLog.hour], "nine o'clock, on a clock an hour ahead")
            // Lunch is at noon, in a day that's 23 hours long.
            #expect(
                outside.widgets.tomorrow.day == "2027-03-14"
                    && outside.widgets.tomorrow.readings.map(\.fromMillis) == [nil, lunch.date.wholeMilliseconds])
            #expect(outside.widgets.tomorrow.readings.map(\.counted) == ["logged", "eaten"])
        }

        /// Eleven in the morning in New York is one the next morning in Tokyo.
        @Test func anotherZoneAnotherDay() throws {
            let app = try Self.app(entries: [Self.dinner, HandLog.food("Eggs", 300, at: HandLog.at(8))], fasts: [Self.fast(from: HandLog.at(8, 10))])
            let (home, away) = (try Hand.page(app, at: HandLog.at(11)), try Hand.page(app, at: HandLog.at(11), zone: "Asia/Tokyo"))
            let tomorrow = HandTrackers.day(-1)
            #expect(home.widgets.today.day == HandLog.today && away.widgets.today.day == tomorrow)
            #expect(home.widgets.today.readings[0].eaten == 300 && away.widgets.today.readings[0].eaten == 0, "the eggs are Monday's")
            #expect(away.reminders.doses.first?.id == "dose-\(tomorrow)-morning")
            #expect(away.reminders.open.map(\.id).contains("dose-\(HandLog.today)-morning"))
            #expect(away.reminders.fast == home.reminders.fast && away.fast?.overMillis == home.fast?.overMillis, "and a fast's hours are the same")
        }

        @Test func beforeSetupIsEmpty() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let outside = try Hand.page(app)
            #expect(outside.reminders == .empty && outside.fast == nil)
            #expect(outside.widgets.fast.isEmpty && !outside.widgets.tracksMealTiming)
            let nothing = MacroLeftReading(
                kind: "eaten", kcal: 0, eaten: 0, counted: "eaten", macros: [MacroLeftMacro(key: "protein", kind: "eaten", grams: 0)], weighed: false)
            #expect(outside.widgets.today == MacroLeftDay(day: HandLog.today, readings: [nothing]) && outside.widgets.after == nothing)
            #expect(outside.widgets.tomorrow == MacroLeftDay(day: HandTrackers.day(-1), readings: [nothing]))
            // Stopped half way through setup there's a profile, and still nobody to remind.
            var half = try Hand.page(try Self.app(fasts: [Self.fast()]) { $0.onboardedAt = nil })
            half.revision = outside.revision
            #expect(half == outside)
        }

        // MARK: Which there are

        @Test func theSettingsOfReminders() throws {
            let app = try Self.app { ($0.supplementReminders, $0.doseTimes) = (nil, [.midday: 750, .afternoon: 900]) }
            let settings = try Hand.settings(app)
            #expect(!settings.on && settings.fastAlerts && settings.tracksMealTiming && settings.revision == app.revision)
            #expect(settings.times.map(\.time) == ["morning", "midday", "evening", "bedtime"], "nothing is taken in the afternoon")
            #expect(settings.times[1] == MacroReminderTime(time: "midday", label: "Midday", symbol: "sun.max", minutes: 750))
            #expect(try Hand.change(app, "reminders", on: true).on && Hand.change(app, "fastAlerts", on: false).fastAlerts == false)
            let moved = try Hand.change(app, "doseTime", "midday", 0)
            #expect(moved.times.map(\.minutes) == [480, 0, 1_140, 1_350] && moved.on && !moved.fastAlerts && moved.revision == app.revision)
            #expect(try Hand.settings(app) == moved)
            let stored = try HandSettings.stored(app)
            #expect(stored.doseTimes == [.midday: 0, .afternoon: 900] && stored.supplementReminders == true && stored.fastAlerts == false)
            #expect(try Hand.page(app).reminders.doses.first?.id == "dose-2026-12-14-evening", "midday's is a minute past midnight's now")
            let midday = try Hand.page(app).reminders.doses.first { $0.time == "midday" }
            #expect(midday?.day == "2026-12-15" && midday?.minutes == 0 && midday?.untilMinutes == 480, "till the morning's, by their own times")
            #expect(try !Hand.settings(try Self.app { $0.tracksMealTiming = false }).tracksMealTiming)
        }

        @Test func reminderSettingsTwice() throws {
            try MacroAppTests.withFolder { path in
                let app = try Self.app(path: path) { $0.supplementReminders = false }
                let action = UUID().uuidString
                #expect(try Hand.change(app, "reminders", on: true, action: action).on)
                var revision = app.revision
                #expect(try Hand.change(app, "reminders", on: true, action: action).on && Hand.change(app, "reminders", on: true).on)
                #expect(app.revision == revision, "nothing to write")
                // Turned off since, the first tap sent again doesn't turn them on.
                #expect(try !Hand.change(app, "reminders", on: false).on)
                #expect(try !Hand.change(app, "reminders", on: true, action: action).on)
                // The answer was lost with the app: it's so already.
                let back = try MacroApp(path: path, catalogPath: "", inMemory: false)
                try back.records(at: try HandLog.moment())
                revision = back.revision
                #expect(try !Hand.change(back, "reminders", on: false).on && back.revision == revision)
            }
        }

        /// Five years of food aren't read again for a tap in Settings, and nothing is analysed.
        @Test func aReminderTimeAsksNothingBig() throws {
            let app = try Self.app(fasts: [Self.fast()])
            _ = try HandLog.settle(app)
            app.beforeRead = { .storage("read again") }
            let analyses = app.analyses
            try Hand.change(app, "doseTime", "morning", 9 * 60 + 5)
            try Hand.change(app, "reminders", on: false)
            #expect(try Hand.page(app).reminders.doses.isEmpty)
            try Hand.change(app, "reminders", on: true)
            try Hand.change(app, "fastAlerts", on: false)
            let reminders = try Hand.page(app).reminders
            #expect(reminders.doses.first?.minutes == 545 && reminders.doses.first?.day == HandLog.today && reminders.fast.isEmpty)
            #expect(app.analyses == analyses)
        }

        /// And none of what was asked for is in the error, which ends in the log.
        @Test func whatNoPageAsksIsRefused() throws {
            let app = try Self.app()
            let asked: [(String, Bool?, String?, Int?)] = [
                ("doseTime", nil, "morning", -1), ("doseTime", nil, "morning", 1_440), ("doseTime", nil, "morning", nil), ("doseTime", nil, nil, 485),
                ("doseTime", nil, "tea", 485), ("doseTime", true, "morning", 485), ("reminders", nil, nil, nil), ("reminders", true, "morning", nil),
                ("reminders", true, nil, 485), ("fastAlerts", nil, nil, nil), ("fastAlerts", true, nil, 485), ("tea", true, nil, nil),
            ]
            for (kind, on, time, minutes) in asked {
                do {
                    try Hand.change(app, kind, on: on, time, minutes)
                    Issue.record("\(kind) \(String(describing: time)) went through")
                } catch {
                    let words = "\(error)"
                    #expect(!["485", "1440", "-1", "tea", "morning"].contains { words.contains($0) }, "\(words)")
                }
            }
            #expect(throws: MacroCoreError.self) { try Hand.change(app, "reminders", on: false, action: "again") }
            #expect(try HandSettings.stored(app).remindsOfDoses && HandSettings.stored(app).doseTimes == nil)
        }

        @Test func aReminderThatIsntSavedSaysSo() throws {
            let app = try Self.app()
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try Hand.change(app, "reminders", on: false) }
            #expect(try Hand.settings(app).on)
            // The store has settings only a newer version of the app can read, and passes this one's over.
            try app.putNewer(HandSettings.stored(app), MacroSettings.kind)
            #expect(throws: MacroCoreError.self) { try Hand.change(app, "reminders", on: false) }
        }
    }
}
