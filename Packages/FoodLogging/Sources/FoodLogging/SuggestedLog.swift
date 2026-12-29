import FoodDatabase
import NutritionEngine

/// The log as the suggestions read it (`OwnFoods.asSuggested`), kept from one change to the next: after a food logged only that one is worked
/// out, and after a correction only that food's. Years of entries would take too long to go over after each.
public struct SuggestedLog: Sendable {
    /// The entries, those of a corrected food at the person's numbers.
    public private(set) var foods: [FoodEntry]

    /// The entries as they are in the log.
    private(set) var logged: [FoodEntry]
    private var corrections: [String: Food]

    /// Tests: how many times a food at an amount has been worked out.
    private(set) var timesWorkedOut = 0

    public init(_ logged: [FoodEntry], corrections: [String: Food]) {
        (self.logged, self.corrections) = (logged, corrections)
        var numbers = CorrectedEntries(corrections)
        foods = logged.map { numbers($0) }
        timesWorkedOut = numbers.timesWorkedOut
    }

    /// The log as it is now. The entries before the first that changed and after the last stay as they were made.
    public mutating func take(logged entries: [FoodEntry]) {
        // Two that are one array are equal at once, however long, so an equal one is kept for the next time.
        guard entries != logged else {
            logged = entries
            return
        }
        let shorter = min(logged.count, entries.count)
        var (before, after) = (0, 0)
        while before < shorter, logged[before] == entries[before] { before += 1 }
        while after < shorter - before, logged[logged.count - 1 - after] == entries[entries.count - 1 - after] { after += 1 }
        var numbers = CorrectedEntries(corrections)
        foods.replaceSubrange(before..<(foods.count - after), with: entries[before..<(entries.count - after)].map { numbers($0) })
        logged = entries
        timesWorkedOut += numbers.timesWorkedOut
    }

    /// The person's corrections as they are now. Only the entries of a food whose correction came, went or changed are made again.
    public mutating func take(corrections new: [String: Food]) {
        let changed = Set(corrections.keys).union(new.keys).filter { corrections[$0] != new[$0] }
        corrections = new
        guard !changed.isEmpty else { return }
        var numbers = CorrectedEntries(new)
        for index in logged.indices {
            guard let food = logged[index].foodID, changed.contains(food) else { continue }
            foods[index] = numbers(logged[index])
        }
        timesWorkedOut += numbers.timesWorkedOut
    }
}

/// Entries at the person's numbers for their foods, each food and amount worked out once and used for every entry like it: the same
/// breakfast is in the log a thousand times.
struct CorrectedEntries {
    private let corrections: [String: Food]
    private var worked: [Amount: FoodEntry] = [:]
    private(set) var timesWorkedOut = 0

    /// All that's read of an entry to work it out. What else it says is its own.
    private struct Amount: Hashable {
        var food: String
        var unit: String?
        var count: Double?
        var grams: Double?
        /// Its label says so.
        var isEstimate: Bool
    }

    init(_ corrections: [String: Food]) { self.corrections = corrections }

    /// An entry with the person's numbers for its food (`FoodEntries.withCorrection`).
    mutating func callAsFunction(_ entry: FoodEntry) -> FoodEntry {
        guard let id = entry.foodID, let food = corrections[id], entry.grams != nil || entry.count != nil else { return entry }
        var fresh = made(entry, of: food, id)
        guard fresh.nutrients != entry.nutrients || fresh.name != entry.name || fresh.brand != entry.brand else { return entry }
        (fresh.id, fresh.date, fresh.day) = (entry.id, entry.date, entry.day)
        (fresh.source, fresh.confidence) = (entry.source, entry.confidence)
        (fresh.updatedAt, fresh.loggedAt) = (entry.updatedAt, entry.loggedAt)
        return fresh
    }

    private mutating func made(_ entry: FoodEntry, of food: Food, _ id: String) -> FoodEntry {
        let like = Amount(food: id, unit: entry.unitID, count: entry.count, grams: entry.grams, isEstimate: entry.isEstimate)
        if let made = worked[like] { return made }
        timesWorkedOut += 1
        let amount = FoodUnits.logged(for: food, unitID: entry.unitID, count: entry.count, amount: entry.grams)
        let made = FoodEntries.entry(
            for: food, count: amount.count, unit: amount.unit, source: entry.source, confidence: entry.confidence, date: entry.date)
        worked[like] = made
        return made
    }
}
