import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What a person can set about a fast: the longest it can be, the steps of its goal, and a start held between the last meal and now.
struct FastEditsTests {
    private let today = Day(year: 2026, month: 3, day: 2)
    private var now: Date { today.at(hour: 21, minute: 0) }

    private func meal(_ hoursAgo: Double, kcal: Double = 650) -> FoodEntry {
        let date = now.addingTimeInterval(-hoursAgo * 3600)
        return FoodEntry(
            date: date, name: "Meal", amountLabel: "1", nutrients: Nutrients(kcal: kcal, protein: 35, carbs: 70, fat: 22), source: .search,
            updatedAt: date)
    }

    private func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

    // MARK: The goal

    @Test func theGoalsStepper() {
        let week = Fasting.maxHours
        func up(_ hours: Double, _ longest: Double) -> Double? { Fasting.goal(after: hours, longest: longest) }
        func down(_ hours: Double, _ longest: Double) -> Double? { Fasting.goal(before: hours, longest: longest) }
        #expect(up(16, week) == 17 && down(16, week) == 15)
        #expect(up(47, week) == 48 && up(48, week) == 60 && up(60, week) == 72)
        #expect(down(60, week) == 48 && down(48, week) == 36 && down(36, week) == 35)
        // The ends.
        #expect(down(13, week) == 12 && down(12, week) == nil && up(12, week) == 13)
        #expect(up(156, week) == 168 && up(168, week) == nil && up(160, week) == 168)
        #expect(up(23, 24) == 24 && up(24, 24) == nil && down(24, 24) == 23)
        // Set before the longest came down.
        #expect(down(72, 24) == 24 && up(72, 24) == nil)
        // One a widget or an older version set under the shortest.
        #expect(up(8, week) == 12 && down(8, week) == nil)
    }

    @Test func overADayWaitsForTheNotes() {
        #expect(FastSafety.needsScreen(goalHours: 25, seen: nil) && !FastSafety.needsScreen(goalHours: 24, seen: nil))
        #expect(!FastSafety.needsScreen(goalHours: 72, seen: now))
        #expect(FastSafety.longest(nil, seen: nil) == 24 && FastSafety.longest(nil, seen: now) == 168)
        // Reading them doesn't lift what somebody's age or weight holds.
        #expect(FastSafety.longest(.under18, seen: nil) == 24 && FastSafety.longest(.under18, seen: now) == 24)
        #expect(FastSafety.longest(.underweight(bmi: 17.9), seen: nil) == 24 && FastSafety.longest(.underweight(bmi: 17.9), seen: now) == 24)
    }

    @Test func theTrendsWeightDecides() {
        // At 180 cm a BMI of 18.5 is 59.9 kg.
        let profile = SharedProfile(sex: .male, birthYear: 1990, heightCm: 180, createdBy: .macroTrack, createdAt: now, updatedAt: now)
        func block(trend: Double?, scale: Double?) -> FastSafety.Block? {
            FastSafety.block(
                profile: profile, trend: trend.map { WeightTrend.Point(day: today, trend: $0, scale: nil, counted: true) },
                latest: scale.map { WeighIn(date: now, kg: $0, updatedAt: now) }, today: today)
        }
        #expect(block(trend: 61, scale: 59) == nil, "one low reading isn't somebody's weight")
        #expect(block(trend: 59, scale: 61) == .underweight(bmi: 59 / pow(1.8, 2)))
        #expect(block(trend: nil, scale: 59) == .underweight(bmi: 59 / pow(1.8, 2)), "the scale, before there's a trend")
        #expect(block(trend: nil, scale: 61) == nil && block(trend: nil, scale: nil) == nil)
    }

    /// Born in 2008: 17 on the last day of 2025, whatever day it is where the test runs.
    @Test func theAgeIsTheDaysGiven() {
        let profile = SharedProfile(sex: .female, birthYear: 2008, heightCm: 170, createdBy: .macroTrack, createdAt: now, updatedAt: now)
        func block(_ day: Day) -> FastSafety.Block? { FastSafety.block(profile: profile, trend: nil, latest: nil, today: day) }
        #expect(block(Day(year: 2025, month: 12, day: 31)) == .under18 && block(Day(year: 2026, month: 1, day: 1)) == nil)
    }

    @Test func theReasonIsInTheCallersNumbers() {
        let thin = FastSafety.Block.underweight(bmi: 17.94)
        #expect(
            thin.reason(locale: Locale(identifier: "en_US"))
                == "Fasts over a day aren't offered at a BMI of 17.9: there's too little in reserve.")
        #expect(thin.reason(locale: Locale(identifier: "nb_NO")).contains("BMI of 17,9:"))
        #expect(thin.reason == thin.reason(locale: .current))
        #expect(FastSafety.Block.under18.reason(locale: Locale(identifier: "nb_NO")) == FastSafety.Block.under18.reason)
    }

    @Test func theStopSentence() {
        #expect(
            FastSafety.stopSentence
                == "Stop and eat if you're dizzy or faint on standing, heart racing or skipping, confused, or unusually weak, vomiting, or unable to keep water down."
        )
    }

    // MARK: The fast

    @Test func aStartIsHeldAfterTheLastMeal() {
        let id = UUID()
        func started(_ start: Date?, _ entries: [FoodEntry]) -> Fast {
            FastEdits.started(id: id, goalHours: 16, from: start, entries: entries, longest: 24, now: now)
        }
        let dinner = [meal(5), meal(2.5), meal(2), meal(0.5, kcal: 5)]
        #expect(started(nil, dinner) == Fast(id: id, start: ago(2), goalHours: 16, updatedAt: now), "from the meal's last food, not the coffee")
        #expect(started(ago(4), dinner).start == ago(2), "a meal after the start would end it at once")
        #expect(started(ago(1), dinner).start == ago(1))
        #expect(started(now.addingTimeInterval(3600), dinner).start == now, "never ahead")
        // A meal over a day ago isn't what a new fast begins from, but a start can still be picked back to it.
        #expect(started(nil, [meal(30)]).start == now)
        #expect(started(ago(40), [meal(30)]).start == ago(30))
        // No meal in the week.
        #expect(started(ago(400), []).start == ago(168) && started(ago(400), [meal(170)]).start == ago(168))
        #expect(Fasting.earliestStart(entries: dinner, now: now) == ago(2) && Fasting.earliestStart(entries: [], now: now) == ago(168))
    }

    @Test func aGoalIsHeldToTheLongest() {
        func goal(_ hours: Double, _ longest: Double) -> Double {
            FastEdits.started(id: UUID(), goalHours: hours, from: now, entries: [], longest: longest, now: now).goalHours
        }
        #expect(goal(36, 24) == 24 && goal(36, 168) == 36 && goal(500, 168) == 168 && goal(0, 24) == 1)
        #expect(goal(5_000, 10_000) == 168, "a week, whatever the caller says")
        let fast = Fast(start: ago(3), goalHours: 16, updatedAt: ago(3))
        #expect(FastEdits.changed(fast, goalHours: 48, start: nil, entries: [], longest: 24, now: now).goalHours == 24)
        #expect(FastEdits.changed(fast, goalHours: 5_000, start: nil, entries: [], longest: 10_000, now: now).goalHours == 168)
    }

    @Test func aFastEndsNoEarlierThanItBegan() {
        let fast = Fast(start: ago(3), goalHours: 16, updatedAt: ago(3))
        #expect(FastEdits.ended(fast, at: now).end == now)
        #expect(FastEdits.ended(fast, at: ago(5)).end == ago(3), "a clock set back since")
        #expect(FastEdits.running(FastEdits.ended(fast, at: now)) == fast, "taken back, it's as it was")
        #expect(FastEdits.ended(fast, at: now).updatedAt == ago(3), "whoever saves it stamps it")
    }

    @Test func changingTheGoalLeavesTheStart() {
        // Begun before a meal that's been logged since for an earlier hour: only a new start is held after it.
        let fast = Fast(start: ago(6), goalHours: 16, updatedAt: ago(6))
        func changed(_ goal: Double?, _ start: Date?) -> Fast {
            FastEdits.changed(fast, goalHours: goal, start: start, entries: [meal(4)], longest: 24, now: now)
        }
        #expect(changed(18, nil) == Fast(id: fast.id, start: ago(6), goalHours: 18, updatedAt: ago(6)))
        #expect(changed(nil, ago(5)) == Fast(id: fast.id, start: ago(4), goalHours: 16, updatedAt: ago(6)))
        #expect(changed(nil, ago(-1)).start == now)
        #expect(changed(nil, nil) == fast)
        // Nor does it touch the end.
        var over = fast
        over.end = ago(1)
        #expect(FastEdits.changed(over, goalHours: 18, start: nil, entries: [], longest: 24, now: now).end == ago(1))
    }

    // MARK: The call's zone

    /// In both zones, so one of them is never the machine's.
    @Test(arguments: TestZone.both) func bedtimeInTheCallsZone(_ zone: TestZone) {
        var settings = MacroSettings(assessmentStart: today)
        settings.doseTimes = [.bedtime: 23 * 60 + 15]
        let state = MacroState(profile: profile(), settings: settings, today: today, now: zone.at(today, 12))
        let caffeine = MacroAnalyst.analyse(state, calendar: zone.calendar).caffeine
        #expect(caffeine?.bedtime == zone.at(today, 23, 15))
    }

    /// The word about the scale lasts three of the call's days after a long fast.
    @Test(arguments: TestZone.both) func aLongFastsWaterInTheCallsZone(_ zone: TestZone) {
        func says(endedOn day: Day, _ hour: Int) -> Bool {
            let end = zone.at(day, hour, 30)
            let fast = Fast(start: end.addingTimeInterval(-40 * 3600), goalHours: 36, end: end, updatedAt: end)
            let state = MacroState(
                profile: profile(), settings: MacroSettings(assessmentStart: today.adding(days: -40)), fasts: [fast], today: today,
                now: zone.at(today, 12))
            return MacroAnalyst.analyse(state, calendar: zone.calendar).actions.contains { $0.kind == .fastWater }
        }
        #expect(says(endedOn: today.adding(days: -3), 0), "just into the third day before")
        #expect(!says(endedOn: today.adding(days: -4), 23), "just out of it")
    }

    /// The days that water keeps out of the trend are the call's too: the trend is what says somebody is underweight.
    @Test(arguments: TestZone.both) func aLongFastsWaterStaysOutOfTheTrend(_ zone: TestZone) {
        // At 180 cm a BMI of 18.5 is 59.9 kg.
        let person = SharedProfile(sex: .male, birthYear: 1990, heightCm: 180, createdBy: .macroTrack, createdAt: now, updatedAt: now)
        // A steady 60.2 kg, and 58 on the scale this morning.
        let weighIns = (0...20).map { WeighIn(date: today.adding(days: -$0).at(hour: 8, minute: 0), kg: $0 == 0 ? 58 : 60.2, updatedAt: now) }
        func block(endedOn day: Day, _ hour: Int) -> FastSafety.Block? {
            let end = zone.at(day, hour, 30)
            let fast = Fast(start: end.addingTimeInterval(-40 * 3600), goalHours: 36, end: end, updatedAt: end)
            let state = MacroState(
                profile: person, settings: MacroSettings(assessmentStart: today.adding(days: -40)), weighIns: weighIns, fasts: [fast],
                today: today, now: zone.at(today, 12))
            let trend = MacroAnalyst.analyse(state, calendar: zone.calendar).trend
            return FastSafety.block(profile: person, trend: trend.latest, latest: weighIns[0], today: today)
        }
        #expect(block(endedOn: today.adding(days: -3), 0) == nil, "this morning's reading is the fast's water")
        #expect(block(endedOn: today.adding(days: -4), 23) != nil, "the water is back, so it's weight")
    }
}
