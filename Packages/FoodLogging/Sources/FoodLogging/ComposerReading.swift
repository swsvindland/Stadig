import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// What the words typed come to, from the answers known so far: the person's own foods at once, the
/// catalogs' once they've been searched. An answer is what ``search(_:in:personal:)`` found for a
/// query, once the caller has put the person's corrections in it; one with nothing in it says the food
/// isn't there.
public struct ComposerReading: Sendable {
    /// A food the composer could log, with the entry it would make.
    public struct Candidate: Hashable, Identifiable, Sendable {
        /// Quick add, or words no food matched.
        public enum Kind: Hashable, Sendable {
            case food
            case quickAdd
            case unmatched(String)
        }

        public var id: String
        public var entry: FoodEntry
        public var food: Food?
        public var kind: Kind

        /// Words nothing was found for, as typed.
        public static func unmatched(_ words: String, date: Date) -> Candidate {
            let entry = FoodEntry(date: date, name: words, amountLabel: "", nutrients: .zero, source: .description)
            return Candidate(id: "unmatched", entry: entry, food: nil, kind: .unmatched(words))
        }
    }

    /// A part as it would be logged: its best food's entry, or the words nothing matched.
    public struct Resolved: Hashable, Identifiable, Sendable {
        /// The part's place in what's typed.
        public var id: Int
        public var entry: FoodEntry?
        public var unmatched: String?

        public init(id: Int, entry: FoodEntry? = nil, unmatched: String? = nil) {
            self.id = id
            self.entry = entry
            self.unmatched = unmatched
        }
    }

    /// The parts of what's typed, in order.
    public var parts: [AddFoodPart]
    /// What the part being typed could be, best first, at the amount typed.
    public var matches: [Candidate]
    /// The parts before it, as they'd be logged.
    public var earlier: [Resolved]
    /// What everything typed would add, for the header's "→".
    public var adding: Nutrients?
    /// The queries still to search for.
    public private(set) var unanswered: Set<String>

    /// `personal` is the person's foods, with the amounts they last had. The entries are for `date`:
    /// their day is its day in the device's time zone and their `updatedAt` the device's clock, as
    /// ``FoodEntries`` makes them. ``ComposerSubmission/timed(_:from:calendar:)`` gives the ones that
    /// are logged their times and days.
    public init(_ text: String, answers: [String: [FoodMatch]], personal: [PersonalFood], date: Date) {
        let known = KnownFoods(answers: answers, personal: personal, date: date)
        parts = AddFoodText.parse(text)
        let resolved = parts.enumerated().map { index, part in known.resolve(part, index: index) }
        let active = parts.last
        earlier = active.map { _ in Array(resolved.dropLast()) } ?? []
        if let active, active.kind != .typing {
            matches = known.candidates(for: active)
        } else {
            matches = []
        }
        let best = matches.first.flatMap { $0.kind == .food || $0.kind == .quickAdd ? $0.entry : nil }
        let entries = earlier.compactMap(\.entry) + (best.map { [$0] } ?? [])
        adding = entries.isEmpty ? nil : Nutrients.sum(entries.map(\.nutrients))
        unanswered = KnownFoods.unanswered(parts, answers: answers)
    }

    /// The catalogs' answer for a query, with the person's own foods ahead for the same words. The foods
    /// have the catalogs' numbers: put them through ``FoodEntries/corrected(_:by:)`` before keeping them as
    /// an answer. Slow enough to keep off the main thread.
    public static func search(_ query: String, in catalog: FoodCatalog, personal: [PersonalFood]) -> [FoodMatch] {
        let found = catalog.search(query, personal: personal, limit: 12)
        let words = AddFoodText.parse(query).first?.words ?? []
        let scores = Dictionary(personal.map { ($0.food.id, $0.score) }, uniquingKeysWith: max)
        return AddFoodRanking.rank(found, words: words, name: \.food.name, own: { $0.personal ? scores[$0.food.id] ?? 0 : nil })
    }

    /// Whether a part's words are enough to search: the catalogs wait for a last word's second
    /// letter, so a single one isn't yet a food that wasn't found. And one with only words that are
    /// longer than any food's (`FoodCatalog.couldFind(_:)`) is known not to be there without it.
    public static func searchable(_ part: AddFoodPart) -> Bool {
        part.kind == .food && (part.words.last?.count ?? 0) >= 2 && !isNoFoods(part)
    }

    /// Whether no word of a part's could be a food's.
    static func isNoFoods(_ part: AddFoodPart) -> Bool { !part.words.isEmpty && !FoodCatalog.couldFind(part.query) }

    /// An amount as typed in one of a food's units. A unit the food can't be counted in falls back
    /// to the usual amount, times the count.
    public static func portion(
        _ amount: AddFoodAmount, food: Food, usual: (unit: PortionUnit, count: Double)
    ) -> (unit: PortionUnit, count: Double) {
        let units = FoodUnits.units(for: food)
        let counted = usual.unit.kind == .portion || usual.unit.kind == .serving
        func unit(_ id: String) -> PortionUnit? { units.first { $0.id == id } }
        let times = (usual.unit, usual.count * amount.count)
        switch amount.portion(counted: counted) {
        case .times(let factor):
            return (usual.unit, usual.count * factor)
        case .basis(let grams):
            // Grams or millilitres, whichever the food is counted in. A food counted only in
            // servings can't take a weight: it's the usual amount, never 300 servings.
            let own = food.basis == .g || food.basis == .ml ? unit(food.basis.rawValue) : nil
            if let basis = own ?? unit("g") ?? unit("ml") { return (basis, grams) }
            return usual
        case .measure(let id, let count):
            // A drink's ounces are fluid ounces.
            if let measure = (id == "oz" && food.basis == .ml ? unit("floz") : nil) ?? unit(id) { return (measure, count) }
            // Ounces and pounds are grams by another name, and a spoon or a cup is millilitres.
            let grams = ["oz": 28.3495, "lb": 453.592][id]
            let millilitres = ["oz": 29.5735, "cup": 240.0, "tbsp": 15, "tsp": 5][id]
            if let grams, food.basis != .ml, let g = unit("g") { return (g, count * grams) }
            if let millilitres, let ml = unit("ml") ?? unit("g") { return (ml, count * millilitres) }
            return count <= AddFoodAmount.mostPieces ? times : usual
        case .pieces(let word, let count):
            let portions = units.filter { $0.kind == .portion }
            if let word, let named = portions.first(where: { $0.label.lowercased().contains(word) }) { return (named, count) }
            if counted { return (usual.unit, count) }
            if let piece = portions.first ?? unit("serving") { return (piece, count) }
            return count <= AddFoodAmount.mostPieces ? times : usual
        }
    }

    /// Calories typed as calories, named by the words with them. Its day is `date`'s in the device's
    /// time zone, and its `updatedAt` the device's clock.
    public static func quickAdd(_ part: AddFoodPart, kcal: Double, date: Date) -> FoodEntry {
        FoodEntry(
            date: date, name: quickAddName(part), amountLabel: "1 serving", nutrients: Nutrients(kcal: kcal, protein: 0, carbs: 0, fat: 0),
            source: .quickAdd)
    }

    /// The name calories typed as calories have in the log: the words with them, "Coffee" for "coffee 120 cal".
    public static func quickAddName(_ part: AddFoodPart) -> String {
        part.words.isEmpty ? "Quick add" : part.words.joined(separator: " ").capitalized
    }
}

/// What the composer knows of the foods typed: the answers so far, and the person's own foods.
struct KnownFoods {
    var answers: [String: [FoodMatch]]
    var personal: [PersonalFood]
    var date: Date

    /// The best foods for a part: what's been found for its words, or meanwhile the person's own
    /// foods that match them.
    func foods(for part: AddFoodPart) -> [FoodMatch] {
        if let found = answers[part.query] { return found }
        let own = personal.filter { AddFoodRanking.matches(part.words, name: $0.food.name) }.sorted { $0.score > $1.score }
        return own.prefix(3).map { FoodMatch(food: $0.food, score: $0.score, personal: true) }
    }

    /// A part's food at the amount typed: grams, a measure, so many of its own portion, or a
    /// multiple of the usual amount (the last one logged, else the food's own portion).
    func entry(_ part: AddFoodPart, food: Food) -> FoodEntry {
        let usual = PersonalFoods.portion(of: food, in: personal)
        let amount = part.amount.map { ComposerReading.portion($0, food: food, usual: usual) } ?? usual
        return FoodEntries.entry(for: food, count: amount.count, unit: amount.unit, source: .search, date: date)
    }

    /// Whether a part no food was found for is one that isn't there, rather than one that isn't found yet: only once the
    /// catalogs have answered, unless there was nothing in it to ask them.
    func isNowhere(_ part: AddFoodPart) -> Bool {
        ComposerReading.searchable(part) ? answers[part.query] != nil : ComposerReading.isNoFoods(part)
    }

    func resolve(_ part: AddFoodPart, index: Int) -> ComposerReading.Resolved {
        switch part.kind {
        case .typing: return .init(id: index)
        case .quickAdd(let kcal): return .init(id: index, entry: ComposerReading.quickAdd(part, kcal: kcal, date: date))
        case .food:
            guard !part.words.isEmpty else { return .init(id: index) }
            if let best = foods(for: part).first { return .init(id: index, entry: entry(part, food: best.food)) }
            return .init(id: index, unmatched: isNowhere(part) ? part.text : nil)
        }
    }

    func candidates(for part: AddFoodPart) -> [ComposerReading.Candidate] {
        switch part.kind {
        case .typing: return []
        case .quickAdd(let kcal):
            return [.init(id: "quickAdd", entry: ComposerReading.quickAdd(part, kcal: kcal, date: date), food: nil, kind: .quickAdd)]
        case .food:
            guard !part.words.isEmpty else { return [] }
            let found = foods(for: part).prefix(3)
            if found.isEmpty, isNowhere(part) { return [.unmatched(part.text, date: date)] }
            return found.map { .init(id: $0.food.id, entry: entry(part, food: $0.food), food: $0.food, kind: .food) }
        }
    }

    /// The queries of what's typed that haven't been searched for.
    static func unanswered(_ parts: [AddFoodPart], answers: [String: [FoodMatch]]) -> Set<String> {
        Set(parts.filter(ComposerReading.searchable).map(\.query)).filter { answers[$0] == nil }
    }
}
