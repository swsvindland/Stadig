import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine

/// What the composer and the logger find food with: the catalog, the foods the person eats, and what was found for the words typed so
/// far. It's given all it needs and reads nothing of `MacroApp`, so that the whole of it can move to a thread of its own, should a search
/// ever hold up the log.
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

    /// The person's own numbers for the catalog's foods, which every food found here has.
    private var corrections: [String: Food] = [:]

    /// Whether the log, or the person's own foods, have changed since `personal` was made of them.
    private var isDue = true

    /// Tests: called with the words just before the catalog is searched for them.
    var beforeSearch: ((String) -> Void)?

    init(catalog: FoodCatalog) {
        self.catalog = catalog
        hasCatalog = !catalog.sources.isEmpty
    }

    /// One over another `catalog`. Nothing found in the one before goes with it: the person's foods are made again when they're next needed,
    /// with those that only the new one has a name for.
    func over(_ catalog: FoodCatalog) -> FoodSearch {
        var search = FoodSearch(catalog: catalog)
        search.beforeSearch = beforeSearch
        return search
    }

    /// Food was logged, changed, deleted or eaten, or one of the person's own foods, stars or corrections has changed: the person's foods
    /// are made again when they're next needed.
    mutating func logChanged() { isDue = true }

    /// Ranks the person's foods, from what's `eaten` in date order and their `own`, if either has changed since. The answers go with the
    /// old ones: each has the person's own foods first, at the person's numbers.
    mutating func follow(_ eaten: [FoodEntry], own: OwnFoods, now: Date) {
        guard isDue else { return }
        isDue = false
        answers = Answers()
        lists = Answers()
        let ranked = PersonalFoods.ranked(
            eaten, favorites: own.favorites, own: own.foods, corrections: own.corrections, known: read, now: now,
            food: { [catalog] in catalog.food(id: $0) })
        guard let ranked else { return }
        personal = ranked.foods
        corrections = own.corrections
        // The catalog's alone: one of the person's own is `own`'s to say, and would be found here after it's gone.
        read = ranked.read.filter { CustomFoodRecord.recordID(fromFoodID: $0.key) == nil }
    }

    /// What was found for each of the words in `text` that are enough to search for (`ComposerReading.searchable`). With `searching` the
    /// catalog is asked for those that have no answer yet; without it they're left out.
    mutating func answers(to text: String, searching: Bool) -> [String: [FoodMatch]] {
        var found: [String: [FoodMatch]] = [:]
        for query in ComposerSubmission.unanswered(text, answers: [:]).sorted() {
            found[query] = answers.found(for: query)
            guard found[query] == nil, searching else { continue }
            beforeSearch?(query)
            let answer = FoodEntries.corrected(ComposerReading.search(query, in: catalog, personal: personal), by: corrections)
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
        let found = FoodEntries.corrected(catalog.search(query, personal: personal, limit: LoggerList.mostFoods), by: corrections)
        lists.keep(found, for: query)
        return found
    }

    /// The person's own foods for `query`, to list until the catalog has answered: it has them first too, in this order.
    func own(for query: String) -> [FoodMatch] { ownOnly.search(query, personal: personal, limit: LoggerList.mostFoods) }

    /// A food by its id, which is all that asks the catalog for one: the person's own or their correction of it, as `own` has it now, else
    /// the catalog's. Nil for one that neither has.
    func food(_ id: String, own: OwnFoods) -> Food? { own.food(id) ?? catalogFood(id) }

    /// The catalog's own, whatever the person has made of it.
    func catalogFood(_ id: String) -> Food? { read[id] ?? catalog.food(id: id) }

    /// Lets go of what can be found again: the answers, and what the catalog keeps between searches.
    mutating func releaseMemory() {
        answers = Answers()
        lists = Answers()
        catalog.releaseMemory()
    }

    /// Lets go of everything that was made of the person's records, for others to take their place.
    mutating func forget() {
        answers = Answers()
        lists = Answers()
        personal = []
        read = [:]
        corrections = [:]
        isDue = true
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
