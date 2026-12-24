import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// The Log tab's line for a day in its own words, what the weigh-in opens with and takes, and a day marked done. Which it is and
/// every number in it are NutritionEngine's (`DaySummaryTests`, `WeighInFormTests`, `DayStateEditTests`).
@MainActor
struct DayLineTests {
    /// A Wednesday in the past, so what the app stamps by the clock is later than what's stored here.
    static let today = Day(year: 2026, month: 6, day: 17)
    static let tomorrow = today.adding(days: 1)
    static let yesterday = today.adding(days: -1)

    // MARK: The line

    static func targets(kcal: Double? = 2_200, protein: Double? = 180) -> DailyTargets {
        DailyTargets(mode: .phase, kcal: kcal, protein: protein, carbs: nil, fat: nil, note: "")
    }

    static func intake(_ kcal: Double, _ protein: Double = 0, later: Double = 0, laterProtein: Double = 0) -> DayIntake {
        DayIntake(
            eaten: Nutrients(kcal: kcal, protein: protein, carbs: 0, fat: 0), later: Nutrients(kcal: later, protein: laterProtein, carbs: 0, fat: 0))
    }

    /// The line's parts as they're worded, in order.
    func line(_ intake: DayIntake, _ targets: DailyTargets?, on day: Day = today) -> [String] {
        let summary = DaySummary(intake, targets: targets, day: day, today: Self.today)
        let kcal = "\(summary.kcal.formatted()) \(DaySummaryLine.caloriesUnit(summary))"
        let protein = summary.protein.map { "\($0.formatted()) \(DaySummaryLine.proteinUnit(summary))" }
        return [kcal, protein, DaySummaryLine.later(summary)].compactMap(\.self)
    }

    @Test func whatsLeftIsSaidOnceForBoth() {
        #expect(line(Self.intake(599, 78), Self.targets()) == ["1,601 kcal", "102 g protein left"])
        #expect(line(Self.intake(2_200, 180), Self.targets()) == ["0 kcal", "0 g protein left"])
        #expect(line(Self.intake(599, 200), Self.targets()) == ["1,601 kcal", "20 g protein over"])
        #expect(line(Self.intake(599), Self.targets(protein: nil)) == ["1,601 kcal left"], "with no protein to say it for them")
    }

    @Test func overIsSaid() {
        #expect(line(Self.intake(2_250, 78), Self.targets()) == ["50 kcal over", "102 g protein left"])
        #expect(line(Self.intake(2_200.4, 180.4), Self.targets()) == ["0 kcal over", "0 g protein over"])
        #expect(line(Self.intake(2_250), Self.targets(protein: nil)) == ["50 kcal over"])
    }

    @Test func withoutACalorieTargetItsTheDaysOwn() {
        #expect(line(Self.intake(1_240), nil) == ["1,240 kcal eaten"])
        #expect(line(Self.intake(1_240, 95), Self.targets(kcal: nil)) == ["1,240 kcal eaten", "85 g protein left"])
        #expect(line(Self.intake(1_240, later: 624), nil) == ["1,864 kcal logged", "624 planned"])
        #expect(line(Self.intake(1_240), nil, on: Self.yesterday) == ["1,240 kcal eaten"])
        #expect(line(Self.intake(0, later: 700), nil, on: Self.tomorrow) == ["700 kcal planned"])
        #expect(line(.init(eaten: .zero, later: .zero), nil, on: Self.tomorrow) == ["0 kcal planned"])
    }

    /// Counted already, not room to spare; and on a day to come all of it is, so it isn't said.
    @Test func foodForLaterIsSaidOnTodayAlone() {
        let day = Self.intake(1_240, 95, later: 624, laterProtein: 45)
        #expect(line(day, Self.targets()) == ["336 kcal", "40 g protein left", "624 planned"])
        #expect(line(day, Self.targets(), on: Self.tomorrow) == ["336 kcal", "40 g protein left"])
        #expect(line(Self.intake(1_240, later: 0.5), nil) == ["1,241 kcal logged", "1 planned"])
        #expect(line(Self.intake(1_240, later: 0.4), nil) == ["1,240 kcal eaten"])
    }

    @Test func aTargetOfNothingIsStillATarget() {
        #expect(line(Self.intake(12, 3), Self.targets(kcal: 0, protein: 0)) == ["12 kcal over", "3 g protein over"])
    }

    // MARK: Weighing in

    static func weighIn(_ kg: Double, on day: Day, excluded: Bool = false) -> WeighIn {
        WeighIn(date: day.at(hour: 7, minute: 10), kg: kg, excluded: excluded, updatedAt: day.at(hour: 7, minute: 10))
    }

    @Test func aNudgeIsATenthOfAKiloOrTwoOfAPound() {
        #expect(WeighInSheet.nudged("82.3", by: 1, in: .kg) == "82.4")
        #expect(WeighInSheet.nudged("82,3", by: -1, in: .kg) == "82.2")
        #expect(WeighInSheet.nudged("181.4", by: 1, in: .lb) == "181.6")
        #expect(WeighInSheet.nudged("", by: 1, in: .kg) == "0.1")
        #expect(WeighInSheet.nudged("heavy", by: 1, in: .lb) == "0.2")
        #expect(WeighInSheet.nudged("0.05", by: -1, in: .kg) == "0")
    }

    /// The sheet's weight and date once it appears, over the ones it had: when it's new, no weight and the moment it opened.
    static let opened = today.at(hour: 6, minute: 40)
    func opening(
        _ weighIns: [WeighIn], in unit: WeightUnit = .kg, day: Day = today, over value: String = "", _ date: Date = opened
    ) -> (value: String, date: Date) {
        WeighInSheet.opening(value, date, weighIns: weighIns, in: unit, day: day, today: Self.today)
    }

    @Test func itOpensWithTheLastWeightKept() {
        let now = Self.opened
        let kept = Self.weighIn(82.44, on: Self.yesterday)
        #expect(opening([Self.weighIn(83, on: Self.yesterday.adding(days: -1)), kept]) == ("82.4", now))
        #expect(opening([kept], in: .lb) == ("181.7", now))
        #expect(opening([kept, Self.weighIn(95, on: Self.today, excluded: true)]) == ("82.4", now), "an ignored one is no place to start")
        #expect(opening([Self.weighIn(95, on: Self.today, excluded: true)]) == ("", now))
        #expect(opening([], day: Self.yesterday) == ("", Self.yesterday.at(hour: 7, minute: 0)))
        #expect(opening([kept], day: Self.tomorrow) == ("82.4", Self.tomorrow.at(hour: 7, minute: 0)))
    }

    /// It can appear again over what's been typed and picked.
    @Test func appearingAgainKeepsWhatsThere() {
        let kept = Self.weighIn(82.44, on: Self.yesterday)
        let picked = Self.today.at(hour: 5, minute: 15)
        #expect(opening([kept], over: "81,9", picked) == ("81,9", picked))
        #expect(opening([], over: "81,9", picked) == ("81,9", picked))
        #expect(opening([kept], over: "", picked) == ("82.4", picked), "a weight cleared is filled in again")
        #expect(opening([kept], day: Self.yesterday, over: "81,9", picked) == ("81,9", Self.yesterday.at(hour: 7, minute: 0)))
    }

    @Test func itTakesAWeightAPersonCouldBe() {
        #expect(WeighInSheet.kg("82,5", in: .kg) == 82.5)
        #expect(WeighInSheet.kg("20", in: .kg) == nil && WeighInSheet.kg("400", in: .kg) == nil)
        #expect(WeighInSheet.kg("20.1", in: .kg) == 20.1)
        #expect(WeighInSheet.kg("44", in: .lb) == nil)
        #expect(WeighInSheet.kg("45", in: .lb) == WeightUnit.lb.toKilograms(45))
        #expect(WeighInSheet.kg("", in: .kg) == nil && WeighInSheet.kg("heavy", in: .kg) == nil)
    }

    @Test func anIgnoredReadingLeavesTheTileAskingForOne() throws {
        let model = TestEnvironment().model(on: Self.today)
        let yesterdays = Self.weighIn(82.4, on: Self.yesterday)
        model.store.save([yesterdays, Self.weighIn(95, on: Self.today, excluded: true)])
        model.reload()
        #expect(model.weightGlance == .weighIn(last: yesterdays))
        #expect(model.latestWeighIn == yesterdays)

        // The later of two kept today is the one shown.
        let evening = WeighIn(date: Self.today.at(hour: 20, minute: 0), kg: 83, updatedAt: Self.today.at(hour: 20, minute: 0))
        model.store.save([Self.weighIn(82, on: Self.today), evening])
        model.reload()
        #expect(model.weightGlance == .weighed(evening, weeklyChange: model.analysis?.weeklyChange))
    }

    // MARK: A day marked done

    /// Two devices can each have marked the day: one record is left, under the first's id, however often it's marked again.
    @Test func markingADayWithTwoRecordsKeepsTheFirstsId() throws {
        let model = TestEnvironment().model(on: Self.today)
        let records = (0..<2).map { DayStatus(day: Self.yesterday, state: .partial, updatedAt: Self.today.at(hour: 8, minute: $0)) }
        let other = DayStatus(day: Self.today, state: .partial, updatedAt: Self.today.at(hour: 8, minute: 0))
        model.store.save(records + [other])
        model.reload()
        let first = try #require(model.dayStatus.first { $0.day == Self.yesterday })
        #expect(model.dayStatus.count == 3)

        // Several times over: a save stamped before the delete it follows is lost only when a millisecond turns between them.
        for state in Array(repeating: [DayState.complete, .fasting, .partial, .complete], count: 6).joined() {
            model.setState(state, for: Self.yesterday)
            #expect(model.state(of: Self.yesterday) == state, "saved after the delete it follows, not lost to it")
            #expect(model.dayStatus.filter { $0.day == Self.yesterday }.map(\.id) == [first.id])
        }
        #expect(model.state(of: Self.today) == .partial, "another day's is left alone")

        model.setState(nil, for: Self.yesterday)
        #expect(model.state(of: Self.yesterday) == nil)
        #expect(model.dayStatus.map(\.id) == [other.id])
        #expect(model.store.all(DayStatus.self).count == 1)
    }
}
