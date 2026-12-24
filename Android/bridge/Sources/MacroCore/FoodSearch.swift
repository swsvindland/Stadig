import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine

/// What the composer finds food with: the catalog, the foods the person eats, and what was found for the words typed so far. It's given
/// all it needs and reads nothing of `MacroApp`, so that the whole of it can move to a thread of its own, should a search ever hold up
/// the log.
///
/// Favourites, the person's own foods and their corrections come from records that nothing on Android writes yet: they go in empty.
struct FoodSearch {
    let catalog: FoodCatalog

    /// The foods the person eats, best first, each with the amount they last had.
    private(set) var personal: [PersonalFood] = []

    /// How many answers are kept: a long list, typed letter by letter and gone back over.
    static let kept = 40

    /// The words searched for and what was found, the last asked for at the end.
    private var answers: [(query: String, found: [FoodMatch])] = []

    /// The foods read from the catalog for `personal`, by id.
    private var read: [String: Food] = [:]

    /// Whether the log has changed since `personal` was made of it.
    private var isDue = true

    /// Tests: called with the words just before the catalog is searched for them.
    var beforeSearch: ((String) -> Void)?

    init(catalog: FoodCatalog) { self.catalog = catalog }

    /// Food was logged, changed, deleted or eaten: the person's foods are made again when they're next needed.
    mutating func logChanged() { isDue = true }

    /// Ranks the person's foods, `eaten` in date order, if the log has changed since. The answers go with the old ones: each has the
    /// person's own foods first.
    mutating func follow(_ eaten: [FoodEntry], now: Date) {
        guard isDue else { return }
        isDue = false
        answers = []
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
            if let place = answers.firstIndex(where: { $0.query == query }) {
                found[query] = answers[place].found
                answers.append(answers.remove(at: place))
            } else if searching {
                beforeSearch?(query)
                let answer = ComposerReading.search(query, in: catalog, personal: personal)
                found[query] = answer
                answers.append((query, answer))
                if answers.count > Self.kept { answers.removeFirst() }
            }
        }
        return found
    }

    /// The food with this id, as the person has it or else the catalog.
    func food(_ id: String) -> FoodMatch? {
        if let own = personal.first(where: { $0.food.id == id }) { return FoodMatch(food: own.food, score: own.score, personal: true) }
        return catalog.food(id: id).map { FoodMatch(food: $0, score: 0, personal: false) }
    }

    /// Lets go of what can be found again: the answers, and what the catalog keeps between searches.
    mutating func releaseMemory() {
        answers = []
        catalog.releaseMemory()
    }
}
