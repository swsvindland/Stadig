import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The sample person a debug launch fills an empty store with. The numbers over a real catalog are pinned where there's one:
/// the iOS app's AppModelTests and MacroCore's MacroSampleTests.
@Suite("The sample eater")
struct SampleEaterTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Pacific/Kiritimati")!
        return calendar
    }()
    static let today = Day(year: 2026, month: 12, day: 14)
    static var now: Date { today.at(hour: 20, minute: 30, calendar: calendar) }
    static let metric = UnitPreference(weight: .kg, length: .cm)

    static func sample(
        profile: SharedProfile? = nil, _ options: SampleEater.Options = .init(units: metric),
        food: (String, Double, Date) -> FoodEntry? = { _, _, _ in nil }
    ) -> SampleEater.Sample {
        SampleEater.sample(profile: profile, today: today, now: now, calendar: calendar, options: options, food: food)
    }

    /// A catalog that has every food, at a kilocalorie a gram.
    static func anyFood(_ query: String, _ grams: Double, _ date: Date) -> FoodEntry? {
        FoodEntry(
            date: date, day: Day(date, calendar: calendar), name: query, foodID: "test:\(query)", amountLabel: "", grams: grams,
            nutrients: Nutrients(kcal: grams, protein: 0, carbs: 0, fat: 0), source: .search, updatedAt: date)
    }

    /// An entry without its id, which is new each time.
    struct Eaten: Equatable {
        var date: Date
        var day: Day
        var name: String
        var grams: Double?
        var nutrients: Nutrients

        init(_ entry: FoodEntry) {
            (date, day, name, grams, nutrients) = (entry.date, entry.day, entry.name, entry.grams, entry.nutrients)
        }
    }

    @Test func twentyFourDaysUpToYesterday() throws {
        let sample = Self.sample()
        let days = DayRange(Self.today.adding(days: -24), Self.today.adding(days: -1)).days
        #expect(days.count == 24)
        #expect(sample.settings.assessmentStart == days.first && sample.settings.onboardedAt == days.first?.date(calendar: Self.calendar))
        #expect(sample.settings.id == MacroSettings.singletonID)
        #expect(MacroReading.onboarded(profile: sample.profile, settings: sample.settings))
        #expect(sample.profile.updatedAt == Self.now)

        // Most days logged and most mornings weighed, and none of it today, by the calendar given.
        let eaten = Set(sample.entries.map(\.day))
        #expect(eaten.isSubset(of: days) && eaten.count == sample.statuses.count)
        #expect(Set(sample.statuses.map(\.day)) == eaten && sample.statuses.allSatisfy { $0.state == .complete })
        #expect(sample.entries.allSatisfy { Day($0.date, calendar: Self.calendar) == $0.day && $0.foodID == nil })
        let first = try #require(sample.weighIns.first)
        #expect(first.date == days.first?.at(hour: 7, minute: 0, calendar: Self.calendar))
        #expect(sample.weighIns.allSatisfy { days.contains(Day($0.date, calendar: Self.calendar)) })
    }

    /// The draws come out the same on every platform the package is built for.
    @Test func theDrawsAreTheSameEverywhere() throws {
        let sample = Self.sample()
        #expect(sample.entries.count == 205)
        #expect(sample.weighIns.count == 22)
        #expect(sample.statuses.count == 22)
        #expect(abs(sample.entries.map(\.nutrients.kcal).reduce(0, +) - 46_672.5388) < 0.01)
        let last = try #require(sample.weighIns.last).kg
        #expect(abs(last - 82.1665) < 0.0001)
        var rng = SampleRandom(seed: 2_600)
        #expect([rng.next(), rng.next()] == [14_880_135_269_932_697_570, 1_381_454_725_361_793_291])
    }

    @Test func theSamePersonTwice() {
        let (one, two) = (Self.sample(), Self.sample())
        #expect(one.entries.map(Eaten.init) == two.entries.map(Eaten.init))
        #expect(one.weighIns.map(\.kg) == two.weighIns.map(\.kg) && one.weighIns.map(\.date) == two.weighIns.map(\.date))
        #expect(one.statuses.map(\.day) == two.statuses.map(\.day))
        #expect(one.profile == two.profile && one.settings == two.settings)
    }

    @Test func skippingYesterdayChangesNoOtherDay() {
        let whole = Self.sample()
        let skipped = Self.sample(.init(units: Self.metric, skipsYesterday: true))
        let yesterday = Self.today.adding(days: -1)
        #expect(whole.entries.contains { $0.day == yesterday }, "there's something to leave out")
        #expect(skipped.entries.map(Eaten.init) == whole.entries.filter { $0.day != yesterday }.map(Eaten.init))
        #expect(skipped.statuses.map(\.day) == whole.statuses.map(\.day).filter { $0 != yesterday })
        #expect(skipped.weighIns.map(\.kg) == whole.weighIns.map(\.kg))
    }

    @Test func breakfastAndLunchAreSavedAsMeals() throws {
        let sample = Self.sample(food: Self.anyFood)
        #expect(sample.savedMeals.map(\.name) == ["Oats and yogurt", "Chicken and rice"])
        #expect(
            sample.savedMeals.map { $0.foods.map(\.name) } == [
                ["oats", "greek yogurt", "banana"], ["chicken breast", "white rice cooked", "broccoli"],
            ])
        // From the last time each was eaten whole, and stamped then.
        let breakfast = try #require(sample.savedMeals.first)
        #expect(breakfast.updatedAt == breakfast.foods.last?.date)

        #expect(Self.sample(.init(units: Self.metric, savesMeals: false), food: Self.anyFood).savedMeals.isEmpty)
        // Foods the catalog hasn't got have no id to know a meal by.
        #expect(
            Self.sample(food: { query, grams, date in query == "banana" ? nil : Self.anyFood(query, grams, date) }).savedMeals.map(\.name) == [
                "Chicken and rice"
            ])
    }

    /// `-sampleProcessed`: the same draws over the convenient foods, so its numbers are its own.
    @Test func theConvenientWayEatsOtherFoods() {
        let sample = Self.sample(.init(units: Self.metric, processed: true))
        let names = Set(sample.entries.map(\.name))
        #expect(names.contains("Pepperoni Pizza") && !names.contains("Salmon"))

        #expect(sample.entries.count == 144)
        #expect(abs(sample.entries.map(\.nutrients.kcal).reduce(0, +) - 32_662.9231) < 0.01)
        // Yesterday's, each at its meal's time and three minutes after the one before it.
        let yesterday = sample.entries.filter { $0.day == Self.today.adding(days: -1) }
        let times = yesterday.map { entry in
            let clock = Self.calendar.dateComponents([.hour, .minute], from: entry.date)
            return "\(clock.hour ?? 0):\(clock.minute ?? 0) \(entry.name)"
        }
        #expect(
            times == [
                "8:0 Toaster Pastries", "8:3 Cola", "12:30 Chicken Nuggets", "19:0 Pepperoni Pizza", "19:3 Broccoli", "15:30 Whey Protein",
                "16:30 Apple",
            ])
    }

    @Test func aProfileAlreadyThereIsKept() {
        let pounds = UnitPreference(weight: .lb, length: .inch)
        #expect(Self.sample(.init(units: pounds)).profile.units == pounds)
        let theirs = SharedProfile(goals: [.fitter], units: Self.metric, createdBy: .liftTrack, createdAt: .distantPast, updatedAt: .distantPast)
        var expected = theirs
        expected.updatedAt = Self.now
        #expect(Self.sample(profile: theirs, .init(units: pounds)).profile == expected)
    }

    @Test func todayIsYesterdayUpToFive() {
        let yesterday = Self.today.adding(days: -1)
        func entry(_ hour: Int, _ minute: Int) -> FoodEntry {
            FoodEntry(
                date: yesterday.at(hour: hour, minute: minute, calendar: Self.calendar), day: yesterday, name: "\(hour):\(minute)",
                foodID: "test:1", amountLabel: "1", nutrients: Nutrients(kcal: 100, protein: 1, carbs: 1, fat: 1), source: .search)
        }
        let eaten = [entry(8, 3), entry(12, 30), entry(16, 59), entry(17, 0), entry(19, 0)]
        func today(at hour: Int, _ minute: Int) -> [FoodEntry] {
            SampleEater.today(
                like: eaten, today: Self.today, now: Self.today.at(hour: hour, minute: minute, calendar: Self.calendar), calendar: Self.calendar)
        }
        let evening = today(at: 23, 0)
        #expect(evening.map(\.name) == ["8:3", "12:30", "16:59"])
        #expect(evening.map(\.date) == [(8, 3), (12, 30), (16, 59)].map { Self.today.at(hour: $0, minute: $1, calendar: Self.calendar) })
        #expect(evening.allSatisfy { $0.day == Self.today && $0.foodID == "test:1" })
        #expect(evening.allSatisfy { $0.updatedAt == Self.today.at(hour: 23, minute: 0, calendar: Self.calendar) })
        #expect(Set(evening.map(\.id)).isDisjoint(with: eaten.map(\.id)), "new entries, not yesterday's moved")
        #expect(today(at: 12, 30).map(\.name) == ["8:3"], "only what's past")
        #expect(today(at: 7, 0).isEmpty)
    }
}
