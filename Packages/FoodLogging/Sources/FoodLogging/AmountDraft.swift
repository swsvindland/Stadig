import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// What the amount panel holds while it's open: the amount, the food it's of and the units it can
/// be counted in. It's apart from the view so what the panel says and what it saves can't drift.
public struct AmountDraft: Sendable {
    public var amount = AmountEntry(count: 1, unit: nil)
    public private(set) var entry: FoodEntry?
    public private(set) var food: Food?
    public private(set) var units: [PortionUnit] = []
    /// The amount as it reopened, so a change of time alone saves the entry's own numbers. A screen
    /// that's put away keeps it beside `amount`, to come back as it stood.
    public private(set) var original: (unitID: String?, count: Double)?
    /// Choosing an amount for a row that already has one, which stays beside its count.
    private var picking = false

    public init() {}

    public init(entry: FoodEntry?, food: Food?, amount: AmountEntry, picking: Bool = false) {
        self.init(entry: entry, food: food, amount: amount, original: (amount.unit?.id, amount.count ?? 1))
        self.picking = picking
    }

    /// An entry in the unit it was logged in while that still holds the amount logged, else the
    /// food's basis counting that amount: a catalog update can reorder or reword portions. A food
    /// that's gone is a multiple of what was logged.
    public init(editing entry: FoodEntry, food: Food?) {
        guard let food else {
            self.init(entry: entry, food: nil, amount: AmountEntry(count: 1, unit: nil))
            return
        }
        let reopened = FoodUnits.logged(for: food, unitID: entry.unitID, count: entry.count, amount: entry.grams)
        self.init(entry: entry, food: food, amount: AmountEntry(count: reopened.count, unit: reopened.unit))
    }

    /// A food to log at the portion the person last had, else at its own.
    public init(adding food: Food, last: PersonalFood?) {
        let usual = PersonalFoods.portion(of: food, last: last)
        self.init(entry: nil, food: food, amount: AmountEntry(count: usual.count, unit: usual.unit))
    }

    /// One put away part-way through, as it stood: `original` is what it opened at, whose unit is still
    /// offered first. Two things don't come back. It's never one picking an amount for a row (`picking`),
    /// so a corrected food converts its count as it would a new amount's. And a unit the food doesn't
    /// list comes back only if it's still the one chosen: put away after another was, its chip is gone.
    public init(entry: FoodEntry?, food: Food?, amount: AmountEntry, original: (unitID: String?, count: Double)) {
        self.entry = entry
        self.food = food
        self.amount = amount
        self.original = original
        if let food {
            let all = FoodUnits.units(for: food)
            let opened = amount.unit?.id == original.unitID ? amount.unit : all.first { $0.id == original.unitID }
            units = Self.offered(all, first: opened)
        }
    }

    /// Filled in from a request, which happens once: reading it again would lose what's typed.
    public var isOpen: Bool { original != nil }

    /// Whether the amount was changed, rather than only the time.
    public var amountChanged: Bool {
        guard let original else { return true }
        return amount.unit?.id != original.unitID || abs((amount.count ?? 0) - original.count) > 1e-9
    }

    /// What saving would store. An entry keeps its numbers until its amount changes, even when its
    /// food reads differently now, because Save does.
    public var nutrients: Nutrients {
        if let entry, !amountChanged { return entry.nutrients }
        let count = amount.count ?? 0
        if let food, let unit = amount.unit { return FoodUnits.nutrients(food, count: count, unit: unit) }
        return entry?.nutrients.scaled(count) ?? .zero
    }

    /// The amount the fold of vitamins and minerals is for. While an entry keeps its numbers that's
    /// what it was logged at: a food corrected since holds a different amount in its count of
    /// calories, and the fold would say something other than what Save keeps.
    public var foldAmount: (count: Double, unit: PortionUnit)? {
        guard let unit = amount.unit else { return nil }
        if let grams = entry?.grams, !amountChanged, let basis = units.first(where: { $0.id == food?.basis.rawValue }) { return (grams, basis) }
        return (amount.count ?? 0, unit)
    }

    /// The ruler under the amount: up to two and a half times the usual amount, and ten steps at least.
    /// A multiple of what was logged has none.
    public var ruler: (most: Double, step: Double)? {
        guard let unit = amount.unit else { return nil }
        return (max(amount.base * 2.5, FoodUnits.step(for: unit) * 10), FoodUnits.step(for: unit))
    }

    /// The food as corrected (or the catalog's again). Its units are the same ones, but calories
    /// hold a different amount now, and a food corrected to no calories can't be counted in them.
    public mutating func use(_ corrected: Food) {
        let kept = picking || (entry != nil && !amountChanged)
        let all = FoodUnits.units(for: corrected)
        func current(_ unit: PortionUnit?) -> PortionUnit? { all.first { $0.id == unit?.id } }
        food = corrected
        units = Self.offered(all, first: current(units.first))
        if let unit = current(amount.unit) ?? all.first(where: { $0.id == corrected.basis.rawValue }) {
            // An entry staying as logged stays beside the number it was logged at, or the panel
            // would read 150 kcal over a Save of 120. A review's row keeps its count the same way
            // (`MealReview.Item.correct`), so closing the panel and tapping Use agree.
            if kept, unit.id == amount.unit?.id, let count = amount.count {
                amount = AmountEntry(count: count, unit: unit)
            } else {
                amount.change(to: unit)
            }
        }
        if kept { original = (amount.unit?.id, amount.count ?? 1) }
    }

    /// The entry as the panel has it. A change of time alone keeps the entry's own numbers. An
    /// estimate saved here is confirmed, as Looks right confirms one on the Mac's menu bar: its amount
    /// saved is the person saying what it was, and a phone has no Looks right now Today isn't the
    /// thread. The entry's `day` is left as it was, whatever `date` is: `EntryEdits.edited`, which
    /// every edit is saved through, moves it. `locale` is for the label of a multiple of what was logged.
    /// Nil while there's no amount, or no entry.
    public func edited(at date: Date, now: Date, locale: Locale = .current) -> FoodEntry? {
        guard var entry, let count = amount.count else { return nil }
        // Before the rescale, so the new amount's label has no ≈.
        if entry.isEstimate { entry = entry.confirmed(at: now) }
        if amountChanged { entry = FoodEntries.rescaled(entry, food: food, unit: amount.unit, count: count, locale: locale) }
        entry.date = date
        return entry
    }

    /// The one it opened in, then the food's own order, which starts with its natural portions.
    private static func offered(_ all: [PortionUnit], first: PortionUnit?) -> [PortionUnit] {
        guard let first else { return all }
        return [first] + all.filter { $0.id != first.id }
    }
}
