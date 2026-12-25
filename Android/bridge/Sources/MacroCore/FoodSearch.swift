import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine

/// What the composer and the logger find food with: the catalog, the foods the person eats, and what was found for the words typed so
/// far. It's given all it needs and reads nothing of `MacroApp`, so that the whole of it can move to a thread of its own, should a search
/// ever hold up the log.
///
/// Favourites, the person's own foods and their corrections come from records that nothing on Android writes yet: they go in empty.
struct FoodSearch {
    let catalog: FoodCatalog

    /// Whether the catalog's file could be opened. Without it only the person's own foods are found.
    let hasCatalog: Bool

    /// The foods the person eats, best first, each with the amount they last had.
    private(set) var personal: [PersonalFood] = []

    /// A composer's answers: the few best foods for each food typed.
    private var answers = Answers()

    /// The logger's: a page of foods for the one that's typed, in the catalog's own order.
    private var lists = Answers()

    /// No catalog, which finds the person's own foods in the order they have in a catalog's answer.
    private let ownOnly = FoodCatalog(usda: nil, off: nil)

    /// The foods read from the catalog for `personal`, by id.
    private var read: [String: Food] = [:]

    /// Whether the log has changed since `personal` was made of it.
    private var isDue = true

    /// Tests: called with the words just before the catalog is searched for them.
    var beforeSearch: ((String) -> Void)?

    init(catalog: FoodCatalog) {
        self.catalog = catalog
        hasCatalog = !catalog.sources.isEmpty
    }

    /// Food was logged, changed, deleted or eaten: the person's foods are made again when they're next needed.
    mutating func logChanged() { isDue = true }

    /// Ranks the person's foods, `eaten` in date order, if the log has changed since. The answers go with the old ones: each has the
    /// person's own foods first.
    mutating func follow(_ eaten: [FoodEntry], now: Date) {
        guard isDue else { return }
        isDue = false
        answers = Answers()
        lists = Answers()
        let ranked = PersonalFoods.ranked(
            eaten, favorites: [], own: [], corrections: [:], known: read, now: now, food: { [catalog] in catalog.food(id: $0) })
        guard let ranked else { return }
        personal = ranked.foods
        read = ranked.read
    }

    /// What was found for each of the words in `text` that are enough to search for (`ComposerReading.searchable`). With `searching` the
    /// catalog is asked for those that have no answer yet; without it they're left out.
    mutating func answers(to text: String, searching: Bool) -> [String: [FoodMatch]] {
        var found: [String: [FoodMatch]] = [:]
        for query in ComposerSubmission.unanswered(text, answers: [:]).sorted() {
            found[query] = answers.found(for: query)
            guard found[query] == nil, searching else { continue }
            beforeSearch?(query)
            let answer = ComposerReading.search(query, in: catalog, personal: personal)
            found[query] = answer
            answers.keep(answer, for: query)
        }
        return found
    }

    /// What the logger lists for `query`, best first, with the person's own foods ahead of the catalog's. Nil when it hasn't been searched
    /// for, and isn't to be now. What has no word that could be a food's is known to find nothing without it (`FoodCatalog.couldFind`).
    mutating func list(for query: String, searching: Bool) -> [FoodMatch]? {
        guard FoodCatalog.couldFind(query) else { return [] }
        if let found = lists.found(for: query) { return found }
        guard searching else { return nil }
        beforeSearch?(query)
        let found = catalog.search(query, personal: personal, limit: LoggerList.mostFoods)
        lists.keep(found, for: query)
        return found
    }

    /// The person's own foods for `query`, to list until the catalog has answered: it has them first too, in this order.
    func own(for query: String) -> [FoodMatch] { ownOnly.search(query, personal: personal, limit: LoggerList.mostFoods) }

    /// A food of the catalog's by its id; nil for one it hasn't got.
    func food(_ id: String) -> Food? { read[id] ?? catalog.food(id: id) }

    /// Lets go of what can be found again: the answers, and what the catalog keeps between searches.
    mutating func releaseMemory() {
        answers = Answers()
        lists = Answers()
        catalog.releaseMemory()
    }
}

extension FoodSearch {
    /// The words searched for and what was found, the last asked for at the end.
    struct Answers {
        /// How many are kept: a long list, typed letter by letter and gone back over.
        static let kept = 40

        private var held: [(query: String, found: [FoodMatch])] = []

        mutating func found(for query: String) -> [FoodMatch]? {
            guard let place = held.firstIndex(where: { $0.query == query }) else { return nil }
            held.append(held.remove(at: place))
            return held.last?.found
        }

        mutating func keep(_ found: [FoodMatch], for query: String) {
            held.append((query, found))
            if held.count > Self.kept { held.removeFirst() }
        }
    }
}
