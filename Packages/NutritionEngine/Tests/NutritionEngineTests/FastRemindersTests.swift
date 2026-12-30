import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What's said of a running fast with the app closed: its milestones, the face it wears between them, and when it's over.
struct FastRemindersTests {
    private let start = TestZone.newYork.at(Day(year: 2026, month: 3, day: 2), 20)
    private func at(_ hours: Double) -> Date { start.addingTimeInterval(hours * 3600) }

    private static let goals: [(goal: Double, hours: [Double])] = [
        (13, [12, 13]), (16, [12, 16]), (24, [12, 24]), (36, [12, 24, 36]), (48, [12, 24, 48]), (72, [12, 24, 72]), (168, [12, 24, 72, 168]),
    ]

    @Test(arguments: goals) func eachPhaseToTheGoal(goal: Double, hours: [Double]) {
        let list = Fasting.reminders(Fast(start: start, goalHours: goal), nextMeal: nil, now: start)
        #expect(list.map(\.milestone.at) == hours.map(at))
        let phases = [12.0: "12 h in: fat burning", 24: "24 h in: ketosis", 72: "72 h in: deep ketosis"]
        #expect(list.dropLast().map(\.milestone.title) == hours.dropLast().compactMap { phases[$0] })
        #expect(list.last?.milestone.kind == .goal && list.last?.milestone.title == "\(Int(goal)) h fast done")
        // The words come with it: the salt from a day on, and how to break a fast that long.
        let salt = list.first { $0.milestone.kind == .phase(.ketosis) }?.milestone.body
        #expect(salt == (goal > 24 ? FastSafety.electrolytes(hours: 24) : nil))
        #expect(
            list.last?.milestone.body == FastSafety.refeed(hours: goal)
                ?? "Your goal's reached. End the fast when you eat; logging a meal ends it too.")
        #expect(Fasting.reminders(Fast(start: start, goalHours: goal), nextMeal: nil, now: at(goal)).isEmpty, "at its time it has come")
    }

    @Test func noneAfterTheNextMeal() {
        let fast = Fast(start: start, goalHours: 36)
        func left(_ meal: Double, now: Double = 0) -> [Date] { Fasting.reminders(fast, nextMeal: at(meal), now: at(now)).map(\.milestone.at) }
        #expect(left(100) == [at(12), at(24), at(36)])
        #expect(left(25) == [at(12), at(24)])
        #expect(left(24) == [at(12)], "the meal ends the fast as ketosis would begin")
        #expect(left(25, now: 13) == [at(24)])
        #expect(left(11).isEmpty)
    }

    @Test func theIdHasTheTime() throws {
        let id = try #require(UUID(uuidString: "6D9A7F0E-3C1B-4A52-9E77-0B1C2D3E4F50"))
        func ids(_ fast: Fast, now: Date? = nil) -> [String] { Fasting.reminders(fast, nextMeal: nil, now: now ?? start).map(\.id) }
        // 2 March 2026, 20:00 in New York, is 1,772,499,600 seconds in.
        let sixteen = Fast(id: id, start: start.addingTimeInterval(0.75), goalHours: 16)
        #expect(
            ids(sixteen) == [
                "fast-6D9A7F0E-3C1B-4A52-9E77-0B1C2D3E4F50-0-1772542800", "fast-6D9A7F0E-3C1B-4A52-9E77-0B1C2D3E4F50-1-1772557200",
            ])
        #expect(ids(sixteen, now: at(13)) == ["fast-6D9A7F0E-3C1B-4A52-9E77-0B1C2D3E4F50-1-1772557200"], "each keeps its number")
        #expect(ids(sixteen).allSatisfy { $0.hasPrefix(FastReminder.idPrefix) })
        var longer = sixteen
        longer.goalHours = 18
        #expect(ids(longer).last == "fast-6D9A7F0E-3C1B-4A52-9E77-0B1C2D3E4F50-1-1772564400")
        // Past 2038, where 32 bits of seconds end.
        let later = Fast(id: id, start: Date(timeIntervalSince1970: 4_000_000_000), goalHours: 12)
        #expect(ids(later, now: later.start) == ["fast-6D9A7F0E-3C1B-4A52-9E77-0B1C2D3E4F50-0-4000043200"])
    }

    @Test func whetherTheyreWanted() {
        var settings = MacroSettings()
        #expect(settings.remindsOfFasts && !settings.remindsOfDoses, "a fast's are on until turned off, the doses' off until turned on")
        settings.fastAlerts = false
        settings.supplementReminders = true
        #expect(!settings.remindsOfFasts && settings.remindsOfDoses)
        settings.fastAlerts = true
        settings.supplementReminders = false
        #expect(settings.remindsOfFasts && !settings.remindsOfDoses)
    }

    @Test func aFaceForEachPhase() {
        let fast = Fast(start: start, goalHours: 96)
        let faces: [(hours: Double, phase: FastPhase, next: FastPhase?, nextAt: Double?)] = [
            (0, .digesting, .insulinLow, 4), (4, .insulinLow, .fatBurning, 12), (13.5, .fatBurning, .ketosis, 24), (24, .ketosis, .deepKetosis, 72),
            (72, .deepKetosis, nil, nil), (200, .deepKetosis, nil, nil),
        ]
        for expected in faces {
            let face = FastFace(Fasting.status(fast, now: at(expected.hours)))
            #expect(face.start == start && face.goalEnd == at(96))
            #expect(face.phase == expected.phase && face.next == expected.next && face.nextAt == expected.nextAt.map(at))
            #expect(face.staleDate(nextMeal: nil) == expected.nextAt.map(at))
            #expect(face.staleDate(nextMeal: at(expected.hours + 1)) == at(expected.hours + 1), "a meal before the next phase ends the fast")
            #expect(face.staleDate(nextMeal: at(500)) == at(expected.nextAt ?? 500))
        }
    }

    /// Five hundred made-up fasts, each with food before, in and after it, some of it still to come: what's said ahead of when a fast is
    /// over, and what's found once that time comes, are the same to the second.
    @Test func overAtAgreesWithRuns() throws {
        var random = SampleRandom(seed: 41)
        var running = 0
        var ends = [0, 0, 0, 0]
        var movedStarts = 0
        while running < 500 {
            func hours(_ range: ClosedRange<Double>) -> Double { (Double.random(in: range, using: &random) * 3600).rounded() / 3600 }
            let goal = try #require(Fasting.presets.randomElement(using: &random))
            var fast = Fast(start: start, goalHours: goal, updatedAt: start)
            if Int.random(in: 0..<5, using: &random) == 0 { fast.end = at(hours(0...goal + 20)) }
            // Ended before it began, as only a damaged backup has it, and asked about in between.
            let damaged = Int.random(in: 0..<8, using: &random) == 0
            if damaged { fast.end = at(hours(-2...(-0.01))) }
            let food = (0..<Int.random(in: 0...8, using: &random)).map { _ in
                TestZone.newYork.food(
                    "Food", at(hours(Bool.random(using: &random) ? -1...1 : -30...goal + 30)),
                    kcal: [3, 25, 40, 600].randomElement(using: &random) ?? 3, updatedAt: start)
            }
            let now = at(hours(damaged ? -2...0 : Bool.random(using: &random) ? 0...1 : 0...goal + 14))
            func log(_ now: Date) -> FoodLog { FoodLog(food, now: now) }
            func active(_ now: Date) -> Fast? { Fasting.active(Fasting.runs([fast], entries: log(now).eaten, now: now))?.fast }
            guard var run = active(now) else { continue }
            var meal = log(now).nextMeal(since: run.start)
            var over = Fasting.overAt(run, nextMeal: meal)
            // Dessert still to come, chained to the meal the fast began from, moves the start when its time comes, and the end with it:
            // until it's asked again, the end is that much early.
            while let moved = active(over.addingTimeInterval(-1)), moved.start != run.start {
                run = moved
                meal = log(over.addingTimeInterval(-1)).nextMeal(since: run.start)
                let again = Fasting.overAt(run, nextMeal: meal)
                #expect(again >= over)
                over = again
                movedStarts += 1
            }
            running += 1
            ends[damaged ? 3 : fast.end == over ? 0 : meal == over ? 1 : 2] += 1
            #expect(over > now)
            #expect(active(over.addingTimeInterval(-1)) != nil || over.timeIntervalSince(now) <= 1, "still running a second before")
            #expect(active(over.addingTimeInterval(1)) == nil, "over a second after")
        }
        #expect(ends.allSatisfy { $0 > 40 }, "by hand, by a meal, by being forgotten and before it began: \(ends)")
        #expect(movedStarts > 10)
    }
}
