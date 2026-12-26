import Foundation
import SystemCore
import SystemRecords

/// The sample eater: three and a half weeks of a believable person, the same one each time. They log most days, weigh in most
/// mornings and eat a little under a true maintenance of 2,600 kcal. It's what a debug launch fills an empty store with
/// (`-seedSampleData`), on iOS and on Android. It's compiled into release builds too, where nothing calls it.
public enum SampleEater {
    public struct Options: Hashable, Sendable {
        /// The units of the sample's own profile (`-imperial` asks for pounds and inches).
        public var units: UnitPreference
        /// Eats the convenient way instead, for the food-quality views (`-sampleProcessed`).
        public var processed: Bool
        /// Leaves yesterday's food out, for Today's "Catch up" (`-sampleEmptyYesterday`).
        public var skipsYesterday: Bool
        /// Keeps breakfast and lunch as saved meals; false is for Foods' Meals with nothing saved yet (`-sampleNoMeals`).
        public var savesMeals: Bool

        public init(units: UnitPreference, processed: Bool = false, skipsYesterday: Bool = false, savesMeals: Bool = true) {
            self.units = units
            self.processed = processed
            self.skipsYesterday = skipsYesterday
            self.savesMeals = savesMeals
        }
    }

    /// What to save, for a person who has set up.
    public struct Sample: Sendable {
        public var profile: SharedProfile
        public var settings: MacroSettings
        /// By day, each day's in the menu's order.
        public var entries: [FoodEntry]
        public var weighIns: [WeighIn]
        public var statuses: [DayStatus]
        public var savedMeals: [SavedMeal]
    }

    /// The whole days before today the sample covers. Today itself is empty.
    static let days = 24

    /// What, how much (grams), and when (hours): three meals and a couple of snacks on most days.
    private static let cooked: [(query: String, grams: Double, hour: Double)] = [
        ("oats", 80, 8), ("greek yogurt", 170, 8.05), ("banana", 120, 8.1),
        ("chicken breast", 150, 12.5), ("white rice cooked", 200, 12.55), ("broccoli", 90, 12.6),
        ("salmon", 160, 19), ("potato", 250, 19.05), ("olive oil", 12, 19.1),
        ("almonds", 30, 15.5), ("apple", 180, 16.5),
    ]
    private static let convenient: [(query: String, grams: Double, hour: Double)] = [
        ("toaster pastries", 100, 8), ("cola", 370, 8.05),
        ("chicken nuggets", 170, 12.5), ("french fries", 130, 12.55),
        ("pepperoni pizza", 220, 19), ("broccoli", 90, 19.05),
        ("whey protein", 35, 15.5), ("apple", 180, 16.5),
    ]

    /// Breakfast and lunch, saved as the person would from the last time each was eaten whole.
    private static let meals: [(name: String, queries: [String])] = [
        ("Oats and yogurt", ["oats", "greek yogurt", "banana"]), ("Chicken and rice", ["chicken breast", "white rice cooked", "broccoli"]),
    ]

    /// The person as of `today`. `profile` is the one they already have (from Stadig Lift), kept but for its stamp; nil makes the
    /// sample's own. `food` gives the entry for an amount of what a query finds in the catalog; nil uses the sample's own round
    /// numbers, and a meal with such a food in it isn't saved, since only catalog foods have an id to know it by.
    ///
    /// The draws are seeded and always made in the same order, which is what makes the person the same each time: a draw added,
    /// moved or made only sometimes makes somebody else of every day after it.
    public static func sample(
        profile: SharedProfile?, today: Day, now: Date, calendar: Calendar, options: Options,
        food: (_ query: String, _ grams: Double, _ date: Date) -> FoodEntry?
    ) -> Sample {
        var person =
            profile
            ?? SharedProfile(
                goals: [.biggerAndStronger, .leaner], schedule: TrainingSchedule(daysPerWeek: 4), experience: .intermediate, sex: .male,
                birthYear: 1991, heightCm: 180, units: options.units, createdBy: .macroTrack, createdAt: now)
        person.updatedAt = now
        let start = today.adding(days: -days)
        let menu = options.processed ? convenient : cooked
        let skipped = options.skipsYesterday ? today.adding(days: -1) : nil

        var rng = SampleRandom(seed: 2_600)
        var kg = 84.0
        var entries: [FoodEntry] = []
        var weighIns: [WeighIn] = []
        var statuses: [DayStatus] = []
        // The catalog's food for each query, by id.
        var found: [String: String] = [:]
        for i in 0..<days {
            let day = start.adding(days: i)
            if Double.random(in: 0...1, using: &rng) < 0.9 {
                let water = i < 7 ? 0.8 * (1 - Double(i) / 7) : 0
                weighIns.append(
                    WeighIn(
                        date: day.at(hour: 7, minute: 0, calendar: calendar), kg: kg + water + Double.random(in: -0.5...0.5, using: &rng),
                        updatedAt: now))
            }
            var eaten = 0.0
            // The draw is made either way, so the other days stay the same person's.
            if Double.random(in: 0...1, using: &rng) < 0.85, day != skipped {
                for item in menu where Double.random(in: 0...1, using: &rng) < 0.85 {
                    let date = day.at(minutes: Int((item.hour * 60).rounded()), calendar: calendar)
                    let scale = Double.random(in: 0.8...1.25, using: &rng)
                    let entry =
                        food(item.query, item.grams * scale, date)
                        ?? FoodEntry(
                            date: date, day: day, name: item.query.capitalized, amountLabel: "\(Int(item.grams)) g", grams: item.grams,
                            nutrients: Nutrients(kcal: 220 * scale, protein: 15 * scale, carbs: 22 * scale, fat: 7 * scale), source: .search,
                            updatedAt: date)
                    eaten += entry.nutrients.kcal
                    found[item.query] = entry.foodID
                    entries.append(entry)
                }
                statuses.append(DayStatus(day: day, state: .complete, updatedAt: now))
            }
            kg += ((eaten > 0 ? eaten : 2300) - 2600) / Energy.kcalPerKg
        }

        return Sample(
            profile: person,
            settings: MacroSettings(
                id: MacroSettings.singletonID, onboardedAt: start.date(calendar: calendar), assessmentStart: start, dietHistory: .none,
                updatedAt: now),
            entries: entries, weighIns: weighIns, statuses: statuses,
            savedMeals: options.savesMeals ? savedMeals(entries, found: found) : [])
    }

    private static func savedMeals(_ entries: [FoodEntry], found: [String: String]) -> [SavedMeal] {
        let moments = Timeline.moments(entries)
        return meals.compactMap { name, queries in
            let ids = Set(queries.compactMap { found[$0] })
            guard ids.count == queries.count,
                let moment = moments.last(where: { ids.isSubset(of: $0.entries.compactMap(\.foodID)) })
            else { return nil }
            return SavedMeal(name: name, from: moment.entries.filter { $0.foodID.map(ids.contains) ?? false }, updatedAt: moment.end)
        }
    }

    /// Yesterday's food from before 17:00, at the same times today where they've passed (`-seedToday`): breakfast, lunch and the
    /// afternoon snacks, so an evening has dinner left to fit.
    public static func today(like yesterday: [FoodEntry], today: Day, now: Date, calendar: Calendar) -> [FoodEntry] {
        yesterday.compactMap { entry in
            let clock = calendar.dateComponents([.hour, .minute], from: entry.date)
            guard let hour = clock.hour, let minute = clock.minute, hour < 17 else { return nil }
            let date = today.at(hour: hour, minute: minute, calendar: calendar)
            guard date < now else { return nil }
            var copy = LogAgain.copy(entry, to: date)
            copy.day = today
            copy.updatedAt = now
            return copy
        }
    }
}

/// Seeded randomness for sample data (SplitMix64): the same draws every launch, so screens and tests see the same weeks.
public struct SampleRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension SampleEater {
    /// The scores each day from `start` to yesterday, as the person's store would have recorded them,
    /// arriving at today's: Discipline up as the targets settled, Vitality down a point with the odd
    /// day missed. The same path every launch.
    public static func scores(arrivingAt lines: [StatLine], since start: Day, today: Day, timeZone: TimeZone) -> [ScoreDayRecord] {
        let rise: [StatKind: Double] = [.discipline: 2.6, .vitality: -1.3]
        let now = lines.compactMap { line in line.sources.first { $0.app == .macroTrack }?.exact.map { (stat: line.stat, score: $0) } }
        let span = Double(max(1, start.days(until: today)))
        return stride(from: start.days(until: today), to: 0, by: -1).map { back in
            let day = today.adding(days: -back)
            var scores: [StatKind: Double] = [:]
            for (stat, score) in now {
                let wobble = 0.2 * sin(Double(day.ordinal + 7 * stat.rawValue.count))
                scores[stat] = ((score - (rise[stat] ?? 0) * Double(back) / span + wobble) * 10).rounded() / 10
            }
            return ScoreDayRecord(day: day, scores: scores, updatedAt: day.at(hour: 21, minute: 0, timeZone: timeZone))
        }
    }
}
