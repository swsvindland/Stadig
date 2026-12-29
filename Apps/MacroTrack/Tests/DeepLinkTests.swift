import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroTrack

/// macrotrack:// links from the widgets, controls and Shortcuts: each lands on its step, in place
/// of whatever sheet was up, on today at now.
@MainActor
struct DeepLinkTests {
    /// Each link's host and the logger it opens.
    nonisolated static let loggers: [(String, String)] = [
        ("log", "search"), ("search", "search"), ("scan", "scan"), ("camera", "camera"), ("photo", "camera"), ("describe", "describe"),
        ("quickadd", "quickAdd"),
    ]

    @Test(arguments: loggers)
    func aLinkOpensItsLogger(host: String, mode: String) throws {
        let model = TestEnvironment().model()
        model.onboard()
        DeepLink.open(try #require(URL(string: "macrotrack://\(host)")), model: model)
        #expect(model.logger == LogMode(rawValue: mode))
        #expect(model.logger != nil)
        #expect(model.loggerTime == nil, "a link logs now")
    }

    @Test func weighOpensTheWeighIn() throws {
        let model = TestEnvironment().model()
        model.onboard()
        DeepLink.open(try #require(URL(string: "macrotrack://weigh")), model: model)
        #expect(model.showWeighIn)
        #expect(model.logger == nil)
    }

    @Test func supplementsAndPlanOpenTheirScreens() throws {
        let model = TestEnvironment().model()
        model.onboard()
        DeepLink.open(try #require(URL(string: "macrotrack://supplements")), model: model)
        #expect(model.showSupplements, "off: the stack opens as a sheet")
        model.showSupplements = false
        DeepLink.open(try #require(URL(string: "macrotrack://plan")), model: model)
        #expect(model.tab == .plan)
        DeepLink.open(try #require(URL(string: "macrotrack://elsewhere")), model: model)
        #expect(model.tab == .today)
    }

    @Test func aLinkReplacesTheSheetThatsUp() throws {
        let model = TestEnvironment().model()
        model.onboard()
        model.showSettings = true
        model.selectedDay = model.today.adding(days: -2)
        model.openLogger(.describe, at: Date().addingTimeInterval(-3600))

        DeepLink.open(try #require(URL(string: "macrotrack://scan")), model: model)
        #expect(!model.showSettings)
        #expect(model.logger == .scan)
        #expect(model.loggerTime == nil)
        #expect(model.selectedDay == model.today, "a widget's tap is for today")

        DeepLink.open(try #require(URL(string: "macrotrack://weigh")), model: model)
        #expect(model.logger == nil, "only one sheet at a time")
        #expect(model.showWeighIn)
    }

    @Test func linksWaitForSetup() throws {
        let model = TestEnvironment().model()
        DeepLink.open(try #require(URL(string: "macrotrack://camera")), model: model)
        #expect(model.logger == nil)
        #expect(!model.showWeighIn)
    }
}

/// The widgets' snapshot: written only when it changes, read back as written, and fresh after midnight.
@MainActor
struct MacroSnapshotTests {
    func later(_ date: Date, kcal: Double) -> LaterFood {
        LaterFood(date: date, nutrients: Nutrients(kcal: kcal, protein: kcal / 20, carbs: kcal / 10, fat: kcal / 40), isMeal: kcal >= 50)
    }

    @Test func laterFoodCountsOnItsDayBeforeItsTime() {
        let dinner = date(2027, 3, 14, 18, 30, in: .current)
        var snapshot = MacroSnapshot(day: MacroSnapshot.isoDay(dinner, calendar: .current), kcal: 1000, kcalTarget: 2300, protein: 60)
        snapshot.later = [later(dinner, kcal: 800)]

        let before = snapshot.current(now: dinner.addingTimeInterval(-3600), calendar: .current)
        #expect(before.kcal == 1800)
        #expect(before.protein == 100)
        #expect(before.kcalLeft == 500)
        #expect(LeftTodayReading(snapshot, at: dinner.addingTimeInterval(-3600), calendar: .current).counted == .logged, "not all of it eaten yet")
        let after = snapshot.current(now: dinner.addingTimeInterval(60), calendar: .current)
        #expect(after.kcal == 1800, "counted once")
        #expect(LeftTodayReading(snapshot, at: dinner.addingTimeInterval(60), calendar: .current).counted == .eaten)
        #expect(after.later?.isEmpty == true)
        // Its time still ends a fast, so it's still on the timeline.
        #expect(snapshot.laterDates(after: dinner.addingTimeInterval(-60), before: dinner.addingTimeInterval(60)) == [dinner])
    }

    @Test func aMealLoggedForLaterEndsTheFast() {
        let dinner = date(2027, 3, 14, 18, 30, in: .current)
        var snapshot = MacroSnapshot(day: MacroSnapshot.isoDay(dinner, calendar: .current))
        snapshot.tracksMealTiming = true
        snapshot.fastStart = dinner.addingTimeInterval(-3600)
        snapshot.fastGoalHours = 16
        snapshot.later = [later(dinner.addingTimeInterval(-600), kcal: 2), later(dinner, kcal: 700)]

        #expect(snapshot.current(now: dinner.addingTimeInterval(-300), calendar: .current).fastStart != nil)
        let after = snapshot.current(now: dinner.addingTimeInterval(1), calendar: .current)
        #expect(after.fastStart == nil)
        #expect(after.lastMealEnd == dinner)
    }

    @Test func tomorrowsFoodCountsTomorrowFromMidnight() {
        let dinner = date(2027, 3, 15, 18, 30, in: .current)
        var snapshot = MacroSnapshot(day: MacroSnapshot.isoDay(dinner.addingTimeInterval(-86_400), calendar: .current), kcal: 1000)
        snapshot.later = [later(dinner, kcal: 700)]
        #expect(snapshot.current(now: date(2027, 3, 14, 23, 0, in: .current), calendar: .current).kcal == 1000, "it isn't today's")
        #expect(snapshot.current(now: date(2027, 3, 15, 0, 5, in: .current), calendar: .current).kcal == 700)
        #expect(snapshot.current(now: dinner.addingTimeInterval(3600), calendar: .current).kcal == 700)
    }

    @Test func aSnapshotFromBeforeLaterFoodStillReads() throws {
        let url = URL.temporaryDirectory.appending(path: "widget-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"day":"2027-03-14","kcal":1240,"protein":96,"carbs":0,"fat":0,"weighedToday":false,"updated":0}"#.utf8).write(to: url)
        let snapshot = MacroSnapshot.load(from: url)
        #expect(snapshot.kcal == 1240)
        #expect(snapshot.later == nil)
    }

    /// The file as version 1.2 wrote it, with everything it can have: the widgets read it until the app is opened after an update.
    @Test func aFileFromTheLastVersionReads() throws {
        let url = URL.temporaryDirectory.appending(path: "widget-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let file = """
            {"fatTarget":70,"tracksMealTiming":true,"day":"2027-03-14","kcalTarget":2300.4,"kcal":1240,"fat":42.25,"fastGoalHours":16,\
            "carbs":130,"carbsTarget":240,"later":[{"isMeal":true,"date":826783200,"nutrients":{"kcal":700,"fat":20,"carbs":70,"protein":40,\
            "fiber":6}}],"badge":"Day 5 of 21","lastMealEnd":826711200,"proteinTarget":170,"fastStart":826711200,"weighedToday":true,\
            "protein":96.5,"updated":826761600}
            """
        try Data(file.utf8).write(to: url)
        let start = Date(timeIntervalSinceReferenceDate: 826_711_200)
        var expected = MacroSnapshot(
            day: "2027-03-14", kcal: 1_240, kcalTarget: 2_300.4, protein: 96.5, proteinTarget: 170, carbs: 130, carbsTarget: 240, fat: 42.25,
            fatTarget: 70)
        expected.badge = "Day 5 of 21"
        expected.weighedToday = true
        expected.tracksMealTiming = true
        expected.fastStart = start
        expected.fastGoalHours = 16
        expected.lastMealEnd = start
        expected.later = [
            LaterFood(
                date: start.addingTimeInterval(20 * 3600), nutrients: Nutrients(kcal: 700, protein: 40, carbs: 70, fat: 20, fiber: 6), isMeal: true)
        ]
        expected.updated = start.addingTimeInterval(14 * 3600)
        #expect(MacroSnapshot.load(from: url) == expected)
    }

    @Test func roundTripsThroughItsFile() {
        let url = TestEnvironment().widgetURL
        var snapshot = MacroSnapshot(day: "2027-03-14", kcal: 1240, kcalTarget: 2300, protein: 96, proteinTarget: 170)
        snapshot.badge = "Day 5 of 21"
        snapshot.weighedToday = true
        #expect(snapshot.save(to: url))
        #expect(MacroSnapshot.load(from: url) == snapshot)
    }

    @Test func savesOnlyWhatChanged() {
        let url = TestEnvironment().widgetURL
        var snapshot = MacroSnapshot(day: "2027-03-14", kcal: 1240, kcalTarget: 2300)
        #expect(snapshot.save(to: url))
        // When it was written doesn't count as a change, so timelines aren't reloaded for nothing.
        snapshot.updated = snapshot.updated.addingTimeInterval(600)
        #expect(!snapshot.save(to: url))
        snapshot.kcal = 1500
        #expect(snapshot.save(to: url))
        #expect(!snapshot.save(to: nil), "no App Group, nothing written")
    }

    @Test func aNewDayStartsFromNothingEaten() {
        let snapshot = MacroSnapshot(
            day: Day(date(2027, 3, 14, 20), timeZone: .current).iso, kcal: 2100, kcalTarget: 2300, protein: 150,
            proteinTarget: 170, weighedToday: true)
        let sameDay = snapshot.current(now: date(2027, 3, 14, 23, 30, in: .current), calendar: .current)
        #expect(sameDay == snapshot)

        let next = snapshot.current(now: date(2027, 3, 15, 0, 5, in: .current), calendar: .current)
        #expect(next.day == "2027-03-15")
        #expect(next.kcal == 0 && next.protein == 0 && !next.weighedToday)
        #expect(next.kcalTarget == 2300, "the targets carry over until the app writes the new day's")
        #expect(next.kcalLeft == 2300)
    }

    @Test func theWidgetsDayIsTheAppsDay() {
        // The widgets compare this with the day the app wrote (`Day.iso`, Gregorian whatever the
        // phone's calendar: SystemCore's tests cover that), so the two must be the same string.
        let now = date(2027, 3, 14, 9, in: .current)
        #expect(MacroSnapshot.isoDay(now, calendar: .current) == "2027-03-14")
        #expect(MacroSnapshot.isoDay(now, calendar: .current) == Day(now).iso)
    }
}
