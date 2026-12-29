import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Fasts in the app: started from the last meal, ended by a meal (and back with its Undo) or by
/// hand, kept over a relaunch, gated over a day, notified, exported, and shown to the widgets.
@MainActor
struct FastingAppTests {
    /// Set up, meal timing on, and a banana eaten `hoursAgo`.
    func model(hoursAgo: Double = 3) throws -> (AppModel, TestEnvironment, FoodEntry) {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        model.setTracksMealTiming(true)
        let banana = try model.entry(foodID: Foods.bananaID, grams: 200, date: Date().addingTimeInterval(-hoursAgo * 3600))
        model.log([banana])
        return (model, environment, banana)
    }

    @Test func aFastStartsAtTheEndOfTheLastMeal() throws {
        let (model, _, banana) = try model()
        #expect(same(model.suggestedFastStart(), banana.date))
        model.startFast(goalHours: 16)
        let status = try #require(model.analysis?.fast)
        #expect(same(status.fast.start, banana.date) && status.fast.goalHours == 16)
        #expect(status.phase == .digesting)
        #expect(model.toast?.message.hasPrefix("Fasting from") == true)
    }

    @Test func aMealEndsTheFastAndItsUndoBringsItBack() throws {
        let (model, _, _) = try model()
        model.startFast(goalHours: 16)
        // Coffee doesn't break it.
        model.log([try model.entry(foodID: Foods.coffeeID, grams: 237)])
        #expect(model.analysis?.fast != nil)
        model.log([try model.entry(foodID: Foods.bananaID, grams: 150)])
        #expect(model.analysis?.fast == nil)
        #expect(model.toast?.message.contains("ended your") == true)
        let toast = try #require(model.toast)
        model.undo(toast)
        #expect(model.analysis?.fast != nil)
    }

    @Test func aStartBeforeTheLastMealIsMovedAfterIt() throws {
        let (model, _, banana) = try model()
        model.startFast(goalHours: 16, start: Date().addingTimeInterval(-5 * 3600))
        #expect(same(model.analysis?.fast?.fast.start, banana.date))
        model.updateFast(start: Date().addingTimeInterval(-6 * 3600))
        #expect(same(model.analysis?.fast?.fast.start, banana.date))
        model.updateFast(start: Date().addingTimeInterval(-3600))
        #expect(model.analysis?.fast != nil)
    }

    @Test func startingAndEndingAFastBothUndo() throws {
        let (model, _, _) = try model()
        model.startFast(goalHours: 16)
        model.undo(try #require(model.toast))
        #expect(model.analysis?.fast == nil && model.fasts.isEmpty)
        model.startFast(goalHours: 16)
        model.endFast()
        #expect(model.analysis?.fast == nil)
        model.undo(try #require(model.toast))
        #expect(model.analysis?.fast?.fast.goalHours == 16)
    }

    @Test func turningMealTimingOffEndsTheFast() throws {
        let (model, _, _) = try model()
        model.startFast(goalHours: 16)
        model.setTracksMealTiming(false)
        #expect(model.analysis?.fast == nil && model.pastFasts.count == 1)
    }

    @Test func endingByHandKeepsTheFastOverARelaunch() throws {
        let (model, environment, _) = try model(hoursAgo: 14)
        model.startFast(goalHours: 13)
        #expect(model.analysis?.fast?.goalReached == true)
        model.endFast()
        #expect(model.analysis?.fast == nil)
        let again = environment.model()
        #expect(again.pastFasts.count == 1)
        #expect(abs((again.pastFasts.first?.duration(at: Date()) ?? 0) - 14 * 3600) < 120)
        again.delete(fast: try #require(again.pastFasts.first?.id))
        #expect(again.pastFasts.isEmpty)
    }

    @Test func goalsOverADayAskOnceAndArentOfferedUnder18() throws {
        let (model, _, _) = try model()
        #expect(model.needsFastingScreen(goalHours: 36) && !model.needsFastingScreen(goalHours: 24))
        // Until the notes are read, nothing sets a goal past a day.
        model.startFast(goalHours: 36)
        #expect(model.analysis?.fast?.fast.goalHours == 24)
        model.acknowledgeFastingScreen()
        #expect(!model.needsFastingScreen(goalHours: 36))
        model.updateFast(goalHours: 36)
        #expect(model.analysis?.fast?.fast.goalHours == 36)
        #expect(model.fastingBlock == nil)
        var teen = SharedProfile.sample()
        teen.birthYear = model.today.year - 16
        model.save(profile: teen)
        #expect(model.fastingBlock == .under18)
        // One fast at a time: a start while one runs does nothing.
        #expect(!model.startFast(goalHours: 48))
        model.endFast()
        model.startFast(goalHours: 48)
        #expect(model.analysis?.fast?.fast.goalHours == 24)
    }

    @Test func theTrendsWeightDecidesWhatsOffered() throws {
        func model(_ kg: Double, thenToday today: Double) throws -> AppModel {
            let model = TestEnvironment().model()
            model.onboard(weightKg: nil)
            for days in (1...20).reversed() { model.weighIn(kg: kg, date: model.today.adding(days: -days).at(hour: 7, minute: 0)) }
            model.weighIn(kg: today, date: Date())
            #expect(model.latestWeighIn?.kg == today)
            return model
        }
        // At 180 cm a BMI of 18.5 is 59.9 kg.
        #expect(try model(61, thenToday: 59.5).fastingBlock == nil)
        guard case .underweight(let bmi) = try model(58.5, thenToday: 60.2).fastingBlock else {
            Issue.record("one higher reading isn't somebody's weight")
            return
        }
        #expect(bmi < 18.5 && bmi > 18)
    }

    @Test func durationsReadAsTheyDid() {
        let hour = 3600.0
        let read: [(TimeInterval, String)] = [
            (0, "0 m"), (59, "0 m"), (45 * 60, "45 m"), (3 * hour, "3 h"), (3 * hour + 600, "3 h 10 m"), (24 * hour + 40 * 60, "24 h"),
            (48 * hour - 60, "47 h"), (48 * hour, "2 d"), (52 * hour, "2 d 4 h"), (72 * hour, "3 d"), (-600, "0 m"),
        ]
        for (interval, words) in read { #expect(Format.duration(interval) == words) }
    }

    @Test func goalsInHoursAndDays() {
        let read: [(Double, String)] = [
            (12, "12 h"), (16.4, "16 h"), (24, "24 h"), (36, "36 h"), (47, "47 h"), (48, "2 days"), (60, "60 h"), (72, "3 days"), (168, "7 days"),
        ]
        for (hours, words) in read { #expect(Format.goal(hours) == words) }
    }

    @Test func notificationsAtEachPhaseToTheGoalWhileAlertsAreOn() throws {
        let (model, _, _) = try model()
        model.acknowledgeFastingScreen()
        model.startFast(goalHours: 36)
        let wanted = FastReminders.wanted(model)
        #expect(wanted.values.map(\.kind).sorted { $0.order < $1.order } == [.phase(.fatBurning), .phase(.ketosis), .goal])
        model.setFastAlerts(false)
        #expect(FastReminders.wanted(model).isEmpty)
        model.setFastAlerts(true)
        model.setTracksMealTiming(false)
        #expect(FastReminders.wanted(model).isEmpty)
    }

    @Test func notificationsStopAtTheNextMealLoggedForLater() throws {
        let (model, _, _) = try model()
        model.acknowledgeFastingScreen()
        model.startFast(goalHours: 36)
        let all = FastReminders.wanted(model).values.map(\.at)
        let first = try #require(all.min())
        // A meal between the first milestone and the rest: it ends the fast at its time.
        model.log([
            FoodEntry(
                date: first.addingTimeInterval(60), name: "Dinner", amountLabel: "1",
                nutrients: Nutrients(kcal: 700, protein: 40, carbs: 70, fat: 20),
                source: .search)
        ])
        #expect(FastReminders.wanted(model).values.map(\.at) == [first])
    }

    @Test func smallFoodsTogetherLoggedForLaterStopThem() throws {
        let (model, _, _) = try model()
        model.acknowledgeFastingScreen()
        model.startFast(goalHours: 36)
        let first = try #require(FastReminders.wanted(model).values.map(\.at).min())
        // Milk in a coffee and a square of chocolate: neither's a meal, and together they are.
        model.log(
            ["Milk", "Chocolate"].enumerated().map { index, name in
                FoodEntry(
                    date: first.addingTimeInterval(60 + Double(index)), name: name, amountLabel: "1",
                    nutrients: Nutrients(kcal: 30, protein: 1, carbs: 3, fat: 1), source: .search)
            })
        #expect(FastReminders.wanted(model).values.map(\.at) == [first])
    }

    /// The time is in the id, so a goal or a start that's changed takes the place of what was asked for. An update of the app finds the
    /// last version's by these too.
    @Test func theIdHasTheTime() throws {
        let (model, _, _) = try model()
        model.acknowledgeFastingScreen()
        model.startFast(goalHours: 36)
        let fast = try #require(model.analysis?.fast?.fast)
        func id(_ index: Int, _ hours: Double, start: Date) -> String {
            "fast-\(fast.id.uuidString)-\(index)-\(Int(start.addingTimeInterval(hours * 3600).timeIntervalSince1970))"
        }
        let wanted = FastReminders.wanted(model)
        #expect(Set(wanted.keys) == [id(0, 12, start: fast.start), id(1, 24, start: fast.start), id(2, 36, start: fast.start)])
        #expect(wanted[id(0, 12, start: fast.start)]?.title == "12 h in: fat burning")
        #expect(wanted[id(1, 24, start: fast.start)]?.title == "24 h in: ketosis")
        #expect(wanted[id(2, 36, start: fast.start)]?.title == "36 h fast done")

        // One that has come isn't wanted, and the rest keep the numbers they had.
        let later = FastReminders.wanted(model, now: fast.start.addingTimeInterval(12 * 3600))
        #expect(Set(later.keys) == [id(1, 24, start: fast.start), id(2, 36, start: fast.start)])

        model.updateFast(goalHours: 16)
        #expect(Set(FastReminders.wanted(model).keys) == [id(0, 12, start: fast.start), id(1, 16, start: fast.start)])
        let start = fast.start.addingTimeInterval(1800)
        model.updateFast(start: start)
        #expect(Set(FastReminders.wanted(model).keys) == [id(0, 12, start: start), id(1, 16, start: start)])
    }

    #if os(iOS)
    @Test func aFaceForEachPhase() {
        let start = date(2027, 3, 14, 20, 0, in: .current)
        func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }
        let fast = Fast(start: start, goalHours: 96)
        let faces: [(hours: Double, phase: String, symbol: String, next: String?, nextAt: Double?)] = [
            (0, "Digesting", "fork.knife", "Insulin low", 4), (4, "Insulin low", "drop", "Fat burning", 12),
            (13.5, "Fat burning", "flame", "Ketosis", 24), (24, "Ketosis", "bolt.heart", "Deep ketosis", 72),
            (72, "Deep ketosis", "sparkles", nil, nil),
        ]
        for face in faces {
            let status = Fasting.status(fast, now: at(face.hours))
            let next = face.nextAt.map(at)
            let shown = FastActivityAttributes.ContentState(
                start: start, goalEnd: at(96), phase: face.phase, symbol: face.symbol, nextPhase: face.next, nextPhaseAt: next)
            #expect(FastActivityBridge.content(status) == shown)
            // Out of date from the next phase, or from a meal before it.
            #expect(FastActivityBridge.Sent(status, nextMeal: nil).staleDate == next)
            #expect(FastActivityBridge.Sent(status, nextMeal: at(face.hours + 1)).staleDate == at(face.hours + 1))
            #expect(FastActivityBridge.Sent(status, nextMeal: at(500)).staleDate == next ?? at(500))
        }
    }

    @Test func aMealPlannedWithinAPhaseReachesTheLiveActivity() throws {
        let (model, _, _) = try model()
        model.startFast(goalHours: 16)
        let status = try #require(model.analysis?.fast)
        let sent = FastActivityBridge.Sent(status, nextMeal: model.foodLog.nextMeal(since: status.fast.start))
        // Before the next phase, so nothing the activity shows changes.
        let lunch = try #require(status.nextPhaseAt).addingTimeInterval(-600)
        model.log([
            FoodEntry(date: lunch, name: "Lunch", amountLabel: "1", nutrients: Nutrients(kcal: 700, protein: 40, carbs: 70, fat: 20), source: .search)
        ])

        let planned = FastActivityBridge.Sent(try #require(model.analysis?.fast), nextMeal: model.foodLog.nextMeal(since: status.fast.start))
        #expect(planned.state == sent.state)
        #expect(same(planned.staleDate, lunch))
        #expect(planned != sent, "it has to hear that it goes out of date at lunch")

        model.delete(entries: model.foodLog.upcoming.map(\.id))
        let removed = FastActivityBridge.Sent(try #require(model.analysis?.fast), nextMeal: model.foodLog.nextMeal(since: status.fast.start))
        #expect(removed == sent, "and that it no longer does")
    }
    #endif

    @Test func aDrinkLoggedForLaterDoesntStopThem() throws {
        let (model, _, _) = try model()
        model.acknowledgeFastingScreen()
        model.startFast(goalHours: 36)
        let count = FastReminders.wanted(model).count
        let first = try #require(FastReminders.wanted(model).values.map(\.at).min())
        model.log([
            FoodEntry(
                date: first.addingTimeInterval(60), name: "Black coffee", amountLabel: "1",
                nutrients: Nutrients(kcal: 2, protein: 0, carbs: 0, fat: 0),
                source: .search)
        ])
        #expect(FastReminders.wanted(model).count == count)
    }

    @Test func theWidgetsSeeTheFastAndTheExportHasIt() throws {
        let (model, environment, banana) = try model()
        model.startFast(goalHours: 16)
        let snapshot = MacroSnapshot.load(from: environment.widgetURL)
        #expect(snapshot.tracksMealTiming == true && same(snapshot.fastStart, banana.date) && snapshot.fastGoalHours == 16)
        #expect(same(snapshot.lastMealEnd, banana.date))
        // And Stadig Lift's copy of the summary carries it.
        #expect(same(environment.shared.read(.nutrition)?.fast?.start, banana.date))
        model.endFast()
        let files = try model.exportCSV()
        #expect(files.contains { $0.lastPathComponent == "fasts.csv" })
        model.setTracksMealTiming(false)
        #expect(MacroSnapshot.load(from: environment.widgetURL).fastStart == nil)
    }

    @Test func aDaysGapsAreKeyedByTheMealAfterThemOnceItsComplete() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let yesterday = model.today.adding(days: -1)
        let first = try model.entry(foodID: Foods.bananaID, grams: 200, date: yesterday.at(hour: 12, minute: 0))
        let second = try model.entry(foodID: Foods.bananaID, grams: 200, date: yesterday.at(hour: 13, minute: 20))
        model.log([first, second])
        model.setTracksMealTiming(true)
        // Not yet marked complete: the day's log isn't trusted, so it shows no gaps.
        #expect(model.gapsBefore(on: yesterday).isEmpty)
        model.setState(.complete, for: yesterday)
        let gaps = model.gapsBefore(on: yesterday)
        #expect(gaps[second.id]?.band == .close && gaps[first.id] == nil)
        // Off: none.
        model.setTracksMealTiming(false)
        #expect(model.gapsBefore(on: yesterday).isEmpty)
    }

    @Test func anHourHoldsTheGapBeforeEachMealThatStartsInIt() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        model.onboard()
        let yesterday = model.today.adding(days: -1)
        let food: (Int, Int) throws -> FoodEntry = { hour, minute in
            try model.entry(foodID: Foods.bananaID, grams: 200, date: yesterday.at(hour: hour, minute: minute))
        }
        let breakfast = try food(8, 0)
        // Two meals starting within an hour, the second running into the next.
        let snack = try food(10, 0)
        let lunch = try food(10, 50)
        let lunchEnds = try food(11, 20)
        model.log([breakfast, snack, lunch, lunchEnds])
        model.setTracksMealTiming(true)
        model.setState(.complete, for: yesterday)

        let before = model.gapsBefore(on: yesterday)
        let hours = DayHours.groups(on: yesterday, entries: model.allEntries(on: yesterday))
        func gaps(at hour: Int) -> [TimeInterval] { hours.first { $0.hour == hour }?.gaps(before).map(\.duration) ?? [] }

        #expect(gaps(at: 8).isEmpty, "the day's first meal has nothing before it")
        #expect(gaps(at: 10) == [2 * 3600, 50 * 60], "in the order they were eaten")
        #expect(gaps(at: 11).isEmpty, "a meal's gap is on the hour it started")
    }

    @Test func theFastLinkOpensTheFastScreenOnlyWithMealTimingOn() throws {
        let (model, _, _) = try model()
        DeepLink.open(URL(string: "macrotrack://fast")!, model: model)
        #expect(model.showFast)
        model.showFast = false
        model.setTracksMealTiming(false)
        DeepLink.open(URL(string: "macrotrack://fast")!, model: model)
        #expect(!model.showFast && model.tab == .today)
    }
}

/// The same moment to the millisecond, which is what the store keeps.
func same(_ a: Date?, _ b: Date) -> Bool {
    guard let a else { return false }
    return abs(a.timeIntervalSince(b)) < 0.001
}

extension FastMilestone.Kind {
    /// The order they come in, for comparing.
    var order: Int {
        switch self {
        case .phase(let phase): phase.rawValue
        case .goal: 100
        }
    }
}
