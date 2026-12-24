import FoodDatabase
import Foundation
import HealthBridge
import NutritionEngine
import Observation
import SystemCore
import SystemStore

@testable import MacroTrack

/// Where a test's model keeps things: an in-memory store with no iCloud, and a fresh folder for
/// the shared files and the widgets' snapshot. Nothing reaches the real App Group, iCloud or Health.
@MainActor
struct TestEnvironment {
    let folder: URL
    let store: RecordStore
    let shared: SharedContainer
    let widgetURL: URL

    init(store: RecordStore? = nil) {
        // The test host disables Health at launch; this keeps a test honest on its own too.
        HealthBridge.shared.disable()
        folder = URL.temporaryDirectory.appending(path: "MacroTrackTests \(UUID().uuidString)", directoryHint: .isDirectory)
        self.store = store ?? RecordStore(name: "MacroTrackTests-\(UUID().uuidString)", cloudKitContainer: nil, inMemory: true)
        shared = SharedContainer(directory: folder.appending(path: "SystemShared", directoryHint: .isDirectory))
        widgetURL = folder.appending(path: "widget.json")
    }

    /// A model over this environment. Another model over the same store reads what the first wrote,
    /// as the app does after a relaunch.
    func model() -> AppModel {
        AppModel(store: store, shared: shared, widgetURL: widgetURL, defaults: nil, catalog: Catalogs.food, supplementCatalog: nil)
    }

    /// A model held at `day`, whatever day the tests run on (`AppModel.pinnedDay`), from its first
    /// analysis, so another over the same store is one relaunched that day, not on the clock's.
    func model(on day: Day) -> AppModel {
        AppModel.pinningNextModel = day
        defer { AppModel.pinningNextModel = nil }
        return model()
    }

    /// Someone (the sample profile, with `goals`) set up on `since`, eating a steady 2,600 kcal a day
    /// at 84 kg from then through the day before `today`, every day complete and weighed each
    /// morning through `today`. Every record is stamped from its own day, so two environments seeded
    /// alike hold the same numbers.
    func seedSteadyEater(since: Day, today: Day, goals: [OutcomeGoal] = [.leaner]) {
        var profile = SharedProfile.sample(updatedAt: since.date())
        profile.goals = goals
        store.save(ProfileRecord(profile))
        store.save(MacroSettings(id: MacroSettings.singletonID, onboardedAt: since.date(), assessmentStart: since, updatedAt: since.date()))
        var entries: [FoodEntry] = []
        var statuses: [DayStatus] = []
        for day in DayRange(since, today.adding(days: -1)).days {
            let noon = day.at(hour: 12, minute: 0)
            entries.append(
                FoodEntry(
                    date: noon, name: "The day's food", amountLabel: "1", nutrients: Nutrients(kcal: 2_600, protein: 160, carbs: 320, fat: 80),
                    source: .search, updatedAt: noon))
            statuses.append(DayStatus(day: day, state: .complete, updatedAt: noon))
        }
        store.save(entries)
        store.save(statuses)
        store.save(DayRange(since, today).days.map { WeighIn(date: $0.at(hour: 7, minute: 0), kg: 84, updatedAt: $0.at(hour: 7, minute: 0)) })
    }
}

/// The catalogs every test shares: opening them is the slow part, and they're read-only.
enum Catalogs {
    static let food = FoodCatalog.standard()
}

/// USDA foods the tests log, from the catalog bundled in FoodDatabase (always there).
enum Foods {
    /// Bananas, raw: 89 kcal and 1.09 g protein per 100 g.
    static let bananaID = "usda:173944"
    /// Brewed coffee, with "1 cup (8 fl oz)" at 237 g.
    static let coffeeID = "usda:171890"
}

extension SharedProfile {
    /// Someone set up in kilograms, as onboarding leaves them.
    static func sample(createdBy app: AppID = .macroTrack, updatedAt: Date = Date()) -> SharedProfile {
        SharedProfile(
            goals: [.leaner], schedule: TrainingSchedule(daysPerWeek: 4), experience: .intermediate, sex: .male, birthYear: 1990,
            heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: app, updatedAt: updatedAt)
    }
}

extension AppModel {
    /// Through onboarding with the sample profile and a first weigh-in.
    func onboard(weightKg: Double? = 82) {
        completeOnboarding(profile: .sample(), weightKg: weightKg)
    }

    /// A catalog food at a weight in grams, ready to log.
    func entry(foodID: String, grams: Double, source: EntrySource = .search, date: Date? = nil) throws -> FoodEntry {
        let food = try requireFood(foodID)
        let unit = try requireUnit(food, "g")
        return entry(for: food, count: grams, unit: unit, source: source, date: date)
    }

    func requireFood(_ id: String) throws -> Food {
        guard let food = food(id: id) else { throw TestFailure("\(id) isn't in the catalog") }
        return food
    }

    func requireUnit(_ food: Food, _ id: String) throws -> PortionUnit {
        guard let unit = FoodUnits.units(for: food).first(where: { $0.id == id }) else { throw TestFailure("\(food.name) has no \(id) unit") }
        return unit
    }
}

struct TestFailure: Error, CustomStringConvertible {
    var description: String
    init(_ description: String) { self.description = description }
}

/// Waits on the main actor, letting other work run, until `condition` holds or the time runs out.
@MainActor
func eventually(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while !condition() {
        if clock.now > deadline { return false }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return true
}

/// The first value `read` has, woken by a change to what it reads rather than by the clock, however long
/// that takes: a task of utility priority, as the one that ranks the personal foods is, may not start for
/// most of a minute on a busy Mac. Nil only once the test is cancelled, which the test plan does at 120
/// seconds, so one waiting for what never comes fails and the rest still run.
func firstValue<Value: Sendable>(_ read: @escaping @MainActor @Sendable () -> Value?) async -> Value? {
    for await value in Observations(read) {
        if let value { return value }
    }
    return nil
}

/// Waits for `condition` to hold, as `firstValue` waits; false only once the test is cancelled.
func waitUntil(_ condition: @escaping @MainActor @Sendable () -> Bool) async -> Bool {
    await firstValue { condition() ? true : nil } ?? false
}

extension TimeZone {
    static let newYork = TimeZone(identifier: "America/New_York") ?? .gmt
}

extension Calendar {
    /// Gregorian in a time zone: how the tests build fixed dates.
    static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

/// A fixed moment, by the clock in a time zone.
func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, in timeZone: TimeZone = .newYork) -> Date {
    Calendar.gregorian(timeZone).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
}
