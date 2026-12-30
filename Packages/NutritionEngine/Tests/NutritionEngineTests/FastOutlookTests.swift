import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A running fast said ahead to its end, for a phone that shows it with the app closed.
struct FastOutlookTests {
    /// Dinner's end, when the fast began.
    private let start = TestZone.newYork.at(Day(year: 2026, month: 3, day: 2), 20)
    private func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }

    private func food(_ hours: Double, _ kcal: Double = 600) -> FoodEntry { TestZone.newYork.food("Food", at(hours), kcal: kcal, updatedAt: start) }

    private let id = UUID()
    private func fast(_ goal: Double = 16, end: Double? = nil) -> Fast {
        Fast(id: id, start: start, goalHours: goal, end: end.map(at), updatedAt: start)
    }

    private func outlook(_ fast: Fast, _ food: [FoodEntry] = [], now: Double = 0.1) -> FastOutlook? {
        FastOutlook(fast, log: FoodLog(food, now: at(now)), now: at(now))
    }

    @Test func nothingForLater() throws {
        let plain = try #require(outlook(fast(36), [food(0)]))
        #expect(plain.parts == [FastOutlook.Part(from: at(0.1), fast: fast(36))] && plain.over == at(48), "twelve hours past its goal")
        #expect(plain.faces.map(\.from) == [0.1, 4, 12, 24].map(at))
        #expect(plain.faces.map(\.face.phase) == [.digesting, .insulinLow, .fatBurning, .ketosis])
        #expect(plain.faces.map(\.face.nextAt) == [4, 12, 24, 72].map(at))
        #expect(plain.reminders.map(\.reminder.milestone.at) == [12, 24, 36].map(at))
        #expect(plain.reminders.map(\.until) == [24, 36, 48].map(at), "late, each is worth saying until the next one, and the last until it's over")
        #expect(plain.reminders.map(\.hour) == ["phase-12", "phase-24", "goal-36"])
        let late = try #require(outlook(fast(36), [food(0)], now: 25))
        #expect(late.faces.map(\.from) == [at(25)] && late.faces.first?.face.phase == .ketosis && late.reminders.map(\.until) == [at(48)])
    }

    @Test func oneThatsOverHasNone() {
        #expect(outlook(fast(), [food(0), food(10)], now: 11) == nil && outlook(fast(end: 9), now: 9) == nil && outlook(fast(), now: 28.1) == nil)
        #expect(outlook(fast(), now: 27.9)?.over == at(28))
    }

    /// The next meal logged for later ends it, and nothing is said from then on.
    @Test func aMealForLaterIsTheEnd() throws {
        let ends = try #require(outlook(fast(36), [food(0), food(5, 20), food(22)], now: 1))
        #expect(ends.over == at(22) && ends.parts.count == 1 && ends.faces.map(\.from) == [1, 4, 12].map(at))
        #expect(ends.reminders.map(\.reminder.milestone.at) == [at(12)] && ends.reminders.map(\.until) == [at(22)])
    }

    /// Ended by hand on a phone whose clock is ahead of this one: nothing is said past that end either, which `Fasting.reminders` alone does.
    @Test func anEndAheadOfTheClockIsTheEnd() throws {
        let ends = try #require(outlook(fast(24, end: 13), [food(0)], now: 11))
        #expect(ends.over == at(13) && ends.reminders.map(\.until) == [at(13)] && ends.faces.map(\.from) == [at(11), at(12)])
        #expect(Fasting.reminders(fast(24, end: 13), nextMeal: nil, now: at(11)).count == 2)
    }

    /// Dessert is logged for later, twice. Each moves the start at its time, and the hours that are said go by the last one, with their ids
    /// what they'll be then.
    @Test func dessertStillToComeMovesTheHours() throws {
        let dinner = [food(0), food(0.5), food(1, 5), food(1.75, 300)]
        let moves = try #require(outlook(fast(), dinner))
        #expect(moves.parts.map(\.from) == [0.1, 0.5, 1, 1.75].map(at) && moves.parts.map(\.fast.start) == [0, 0.5, 1, 1.75].map(at))
        #expect(moves.over == at(1.75 + 28) && moves.reminders.map(\.reminder.milestone.at) == [at(13.75), at(17.75)])
        let then = try #require(outlook(fast(), dinner, now: 3))
        #expect(then.reminders == moves.reminders, "and so none of them is said twice")
        let before = try #require(outlook(fast(), [food(0)]))
        #expect(before.reminders.map(\.hour) == then.reminders.map(\.hour) && before.reminders[0].reminder.id != then.reminders[0].reminder.id)
        #expect(moves.faces.map(\.from) == [0.1, 0.5, 1, 1.75, 5.75, 13.75, 25.75].map(at))
        #expect(moves.faces.map(\.face.goalEnd) == [16, 16.5, 17, 17.75, 17.75, 17.75, 17.75].map(at))
        #expect(moves.faces.map(\.face.phase) == [.digesting, .digesting, .digesting, .digesting, .insulinLow, .fatBurning, .ketosis])
    }

    /// A phase begins at its moment, also for a start that its hours don't come back to: a time is kept as seconds since 2001, which has a
    /// digit fewer after the point from 10 January 2035.
    @Test func aPhaseBeginsAtItsMoment() throws {
        var random = SampleRandom(seed: 5)
        for round in 0..<2_000 {
            let anyDay = start.addingTimeInterval((Double.random(in: 0...1e8, using: &random) * 1000).rounded() / 1000)
            let thatDay = Date(timeIntervalSinceReferenceDate: 1_073_741_824 - Double.random(in: 1...14_000, using: &random))
            let start = round.isMultiple(of: 2) ? anyDay : thatDay
            let faces = try #require(FastOutlook(Fast(start: start, goalHours: 96), log: FoodLog([], now: start), now: start)).faces
            #expect(faces.map(\.face.phase) == FastPhase.allCases)
            let snapshot = MacroSnapshot(day: "", tracksMealTiming: true, fastStart: start, fastGoalHours: 96)
            let outlook = FastOutlook(Fast(start: start, goalHours: 96), log: FoodLog([], now: start), now: start)
            #expect(FastReading.ahead(from: start, snapshot: snapshot, outlook: outlook).map(\.reading.phase) == FastPhase.allCases)
        }
    }

    /// A thousand made-up fasts, with food before, in and after each, most of it still to come: what's said ahead of it, and what the app says
    /// when it's asked at the time, are the same.
    @Test func aheadAgreesWithAsking() throws {
        var random = SampleRandom(seed: 97)
        var (running, moved, said, cut) = (0, 0, 0, 0)
        while running < 1_000 {
            func hours(_ range: ClosedRange<Double>) -> Double { (Double.random(in: range, using: &random) * 3600).rounded() / 3600 }
            let goal = try #require(Fasting.presets.randomElement(using: &random))
            var fast = fast(goal)
            if Int.random(in: 0..<5, using: &random) == 0 { fast.end = at(hours(0...goal + 20)) }
            let food = (0..<Int.random(in: 0...9, using: &random)).map { _ in
                food(
                    hours(Int.random(in: 0..<3, using: &random) > 0 ? -0.5...2 : -30...goal + 30),
                    [3, 25, 40, 90, 600].randomElement(using: &random) ?? 3)
            }
            let now = at(hours(Bool.random(using: &random) ? 0...1 : 0...goal + 14))
            func asked(_ now: Date) -> Fast? { Fasting.active(Fasting.runs([fast], entries: FoodLog(food, now: now).eaten, now: now))?.fast }
            let outlook = FastOutlook(fast, log: FoodLog(food, now: now), now: now)
            #expect((outlook == nil) == (asked(now) == nil))
            guard let outlook else { continue }
            running += 1
            moved += outlook.parts.count > 1 ? 1 : 0

            // Every ten minutes, and around each moment something changes at.
            let edges = outlook.faces.map(\.from) + outlook.reminders.map(\.reminder.milestone.at) + [outlook.over]
            let steps = stride(from: 0, to: outlook.over.timeIntervalSince(now) + 7200, by: 600).map(now.addingTimeInterval)
            for time in Set(steps + edges.flatMap { [$0.addingTimeInterval(-1), $0.addingTimeInterval(1)] }).filter({ $0 >= now }) {
                let there = asked(time)
                #expect((there == nil) == (time > outlook.over), "\(running): \(time)")
                guard let there else { continue }
                #expect(outlook.parts.last { $0.from <= time }?.fast == there)
                #expect(outlook.faces.last { $0.from <= time }?.face == FastFace(Fasting.status(there, now: time)))
            }

            // The hours of the start as it is when each comes, and not one more.
            for (reminder, until) in outlook.reminders.map({ ($0.reminder, $0.until) }) {
                let there = try #require(asked(reminder.milestone.at))
                #expect(Fasting.milestones(there).contains(reminder.milestone) && reminder.milestone.at > now && until > reminder.milestone.at)
                #expect(until <= outlook.over)
                said += 1
            }
            let last = try #require(asked(outlook.over.addingTimeInterval(-0.5)))
            let ahead = Fasting.milestones(last).filter { $0.at > now }
            #expect(outlook.reminders.map(\.reminder.milestone) == ahead.filter { $0.at < outlook.over })
            cut += ahead.count - outlook.reminders.count
        }
        #expect(moved > 50 && said > 500 && cut > 100, "\(moved) moved, \(said) said, \(cut) cut")
    }

    // MARK: The widget's readings

    private func readings(_ fast: Fast?, _ food: [FoodEntry], now: Double, meals: Bool = true, tracks: Bool = true)
        -> [(from: Date, until: Date?, reading: FastReading)]
    {
        let log = FoodLog(food, now: at(now))
        let outlook = fast.flatMap { FastOutlook($0, log: log, now: at(now)) }
        let running = outlook?.parts.first?.fast
        let snapshot = MacroSnapshot(
            day: "", tracksMealTiming: tracks ? true : nil, fastStart: running?.start, fastGoalHours: running?.goalHours,
            lastMealEnd: meals ? MealTiming.lastMeal(before: at(now), entries: log.eaten)?.end : nil,
            later: log.later(through: Day(at(500)), since: running?.start))
        return FastReading.ahead(from: at(now), snapshot: snapshot, outlook: outlook)
    }

    @Test func aWidgetsFastToItsEnd() {
        // Forgotten: from then on it's the time since the last meal.
        let forgotten = readings(fast(), [food(0)], now: 13)
        #expect(forgotten.map(\.from) == [13, 24, 28].map(at) && forgotten.map(\.reading.phase) == [.fatBurning, .ketosis, nil])
        #expect(forgotten.map(\.reading.kind) == [.fasting, .fasting, .since] && forgotten.allSatisfy { $0.until == nil })
        #expect(forgotten.map(\.reading.from) == [start, start, start] && forgotten.map(\.reading.goalHours) == [16, 16, nil])
        // A meal and another, both still to come.
        let meals = readings(fast(), [food(0), food(14), food(18)], now: 13)
        #expect(meals.map(\.from) == [13, 14, 18].map(at) && meals.map(\.reading.from) == [0, 14, 18].map(at))
        #expect(meals.map(\.reading.kind) == [.fasting, .since, .since])
        // Dessert: it counts from there, toward a goal that's as much later.
        let dessert = readings(fast(), [food(0), food(0.5)], now: 0.25)
        #expect(dessert.map(\.from) == [0.25, 0.5, 4.5, 12.5, 24.5, 28.5].map(at) && dessert.prefix(2).map(\.reading.toward) == [16, 16.5].map(at))
        #expect(dessert.last?.reading.from == at(0.5) && dessert.last?.reading.kind == .since)
    }

    @Test func aWidgetBetweenMeals() {
        let between = readings(nil, [food(0), food(3, 30), food(6)], now: 2)
        #expect(between.map(\.from) == [2, 6].map(at) && between.map(\.reading.from) == [0, 6].map(at), "a coffee isn't a meal")
        #expect(between.allSatisfy { $0.reading.kind == .since && $0.reading.goalHours == nil && $0.until == nil })
        #expect(readings(nil, [], now: 2).isEmpty && readings(fast(), [food(0)], now: 2, tracks: false).isEmpty)
    }

    /// With no meal before it, there's nothing to count from once it's over.
    @Test func aFastWithNoMealBeforeIt() {
        let alone = readings(fast(), [], now: 13)
        #expect(alone.map(\.from) == [13, 24].map(at) && alone.map(\.until) == [nil, at(28)])
        let then = readings(fast(), [food(40)], now: 13)
        #expect(then.map(\.from) == [13, 24, 40].map(at) && then.map(\.until) == [nil, at(28), nil] && then.last?.reading.from == at(40))
    }
}
