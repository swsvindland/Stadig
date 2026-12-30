import FoodDatabase
import FoodLogging
import NutritionEngine
import SystemCore

/// The foods found for what the week's food calls for, and those a tap can log. On iOS the app model holds the two that are found, and a
/// button the food itself.
///
/// Looking for one reads the catalog, so what was found is kept, nothing found among it, until the person's own foods change: theirs come
/// first. The one found before is shown while it's looked for again.
struct FixesOnOffer {
    enum Want: Hashable {
        /// By its key.
        case nutrient(String)
        case fermented
    }

    struct Fix: Equatable {
        var food: Food
        var unit: PortionUnit
        var count: Double
        var yours: Bool
        /// How much of the nutrient it has.
        var adds: MacroQuantity?
    }

    /// Nil for one that nothing was found for.
    private var found: [Want: Fix?] = [:]
    /// The day each was looked for since the person's foods last changed.
    private var known: [Want: Day] = [:]
    /// What of the person's foods the search uses, as it was then.
    private var foods: [String] = []
    private var offers = Offers<Fix>(kept: 8)

    /// Tests: called just before a food is looked for.
    var beforeLooking: ((Want) -> Void)?

    subscript(want: Want) -> Fix? { found[want] ?? nil }

    /// Whether a food for it has to be looked for, for the first time or again. Where there was none, a new day looks again: what the
    /// person needs in a day may have moved.
    func isDue(_ want: Want, on today: Day) -> Bool { known[want].map { self[want] == nil && $0 != today } ?? true }

    mutating func keep(_ fix: Fix?, for want: Want, on today: Day) {
        found[want] = .some(fix)
        known[want] = today
    }

    /// Has every food looked for again when the person's own aren't what they were: which foods, in what order, at what usual portion
    /// (iOS's `AppModel.fixInput`).
    mutating func follow(_ personal: [PersonalFood]) {
        let now = personal.map { "\($0.food.id)|\($0.lastUnitID ?? "")|\($0.lastCount ?? 0)|\($0.lastAmount ?? 0)" }
        guard now != foods else { return }
        foods = now
        known = [:]
    }

    /// Has every food looked for again, as when the foods to find one in are others. The one found before is shown meanwhile.
    mutating func lookAgain() { known = [:] }

    /// Lets go of every food found and offered, when the numbers it says may not be the ones it has now, or it's of records that are gone. The
    /// row waits for the next one: the food found before isn't shown meanwhile, as it is in `follow`.
    mutating func forget() {
        found = [:]
        known = [:]
        offers.forget()
    }

    /// Offers `fix`, and gives the id that a tap on it sends back. It says which food and what portion, and isn't a number: one from before
    /// the app was closed for room is either this food at this portion or none, and never another.
    mutating func offer(_ fix: Fix) -> String { offers.offer(fix, as: "\(fix.food.id)|\(fix.unit.id)|\(fix.count)") }

    /// Nil for one that was never offered here, or too long ago to know.
    func offered(_ id: String) -> Fix? { offers[id] }
}
