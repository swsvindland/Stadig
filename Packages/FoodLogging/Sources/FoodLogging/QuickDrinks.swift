import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// A drink one tap logs: a catalog food at a usual size.
public struct QuickDrink: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    /// Its picture's name on Apple's platforms.
    public var symbol: String
    public var foodID: String
    /// Millilitres (grams) of the usual size.
    public var ml: Double

    /// Brewed coffee, a double espresso and black or green tea, from USDA, which lists their caffeine.
    public static let standard = [
        QuickDrink(id: "coffee", name: "Coffee", symbol: "cup.and.saucer.fill", foodID: "usda:171890", ml: 237),
        QuickDrink(id: "espresso", name: "Espresso", symbol: "cup.and.heat.waves.fill", foodID: "usda:171891", ml: 59),
        QuickDrink(id: "tea", name: "Tea", symbol: "mug.fill", foodID: "usda:173227", ml: 237),
        QuickDrink(id: "green-tea", name: "Green tea", symbol: "leaf.fill", foodID: "usda:171917", ml: 245),
    ]

    /// The drink as food drunk at `date`, so its calories and caffeine count. `food` is the catalog's under `foodID`.
    public func entry(for food: Food, at date: Date, calendar: Calendar) -> FoodEntry {
        // The unit nearest the usual size, in a whole or half count of it.
        let unit =
            FoodUnits.units(for: food).filter { $0.kind != .energy && $0.amount > 0 }
            .min { abs(log2($0.amount / ml)) < abs(log2($1.amount / ml)) } ?? PortionUnit(id: "g", label: "g", kind: .mass, amount: 1)
        let count = max(0.5, (ml / unit.amount * 2).rounded() / 2)
        var entry = FoodEntries.entry(for: food, count: count, unit: unit, source: .drink, date: date)
        entry.name = name
        entry.day = Day(date, calendar: calendar)
        return entry
    }
}

/// The person's own drinks, for a tap that logs the same again.
public enum UsualDrinks {
    /// The most logged first, as they were last logged: six at most, over two months, a drink counting half as much every three
    /// weeks. The standard ones are left out, since they have taps of their own. Two that come out the same go by name and then by
    /// their food, so that they don't change places from one launch to the next.
    public static func of(_ entries: [FoodEntry], now: Date) -> [FoodEntry] {
        let standard = Set(QuickDrink.standard.map(\.foodID))
        var seen = Set(QuickDrink.standard.map { $0.name.lowercased() })
        var scored: [String: (score: Double, entry: FoodEntry)] = [:]
        for entry in entries where entry.date > now.addingTimeInterval(-60 * 86400) && Hydration.fluid(of: entry) != nil {
            if let id = entry.foodID, standard.contains(id), entry.source == .drink { continue }
            let key = entry.foodID ?? entry.name.lowercased()
            let weight = pow(0.5, now.timeIntervalSince(entry.date) / (21 * 86400))
            let current = scored[key]
            scored[key] = ((current?.score ?? 0) + weight, current.map { $0.entry.date > entry.date ? $0.entry : entry } ?? entry)
        }
        let ranked = scored.sorted { a, b in
            if a.value.score != b.value.score { return a.value.score > b.value.score }
            return a.value.entry.name != b.value.entry.name ? a.value.entry.name < b.value.entry.name : a.key < b.key
        }
        return Array(ranked.map(\.value.entry).filter { seen.insert($0.name.lowercased()).inserted }.prefix(6))
    }
}
