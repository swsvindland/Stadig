import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore

/// What the amount panel is doing: adding a food, or changing an entry already logged. The panel
/// holds no navigation of its own, so a sheet, an inspector or a pane can each show it.
struct AmountRequest: Identifiable, Hashable {
    enum Purpose: Hashable {
        case add(EntrySource)
        case edit(FoodEntry)
        /// An amount chosen for something else, handed back: a food of the AI's review, by its id.
        case pick(item: UUID, count: Double, unit: PortionUnit)
    }

    var purpose: Purpose
    var food: Food?

    var id: String {
        switch purpose {
        case .add: "add-\(food?.id ?? "")"
        case .edit(let entry): "edit-\(entry.id)"
        case .pick(let item, _, _): "pick-\(item)"
        }
    }

    static func add(_ food: Food, source: EntrySource) -> AmountRequest { AmountRequest(purpose: .add(source), food: food) }

    static func edit(_ entry: FoodEntry) -> AmountRequest { AmountRequest(purpose: .edit(entry)) }

    var entry: FoodEntry? {
        if case .edit(let entry) = purpose { return entry }
        return nil
    }
}

extension AppModel {
    /// A request as the panel opens it: an entry in the unit it was logged in, a food at its usual
    /// amount, and an amount being picked as it stands.
    func draft(for request: AmountRequest) -> AmountDraft {
        if let entry = request.entry { return AmountDraft(editing: entry, food: entry.foodID.flatMap { food(id: $0) }) }
        if case .pick(_, let count, let unit) = request.purpose {
            return AmountDraft(entry: nil, food: request.food, amount: AmountEntry(count: count, unit: unit), picking: true)
        }
        guard let food = request.food else { return AmountDraft(entry: nil, food: nil, amount: AmountEntry(count: 1, unit: nil)) }
        return AmountDraft(adding: food, last: personalFood(food.id))
    }

    /// The entry as the panel has it, an estimate confirmed (`AmountDraft.edited`).
    func edited(_ draft: AmountDraft, at date: Date) -> FoodEntry? { draft.edited(at: date, now: Date()) }

    /// Picks the entry out to take elsewhere, with whatever the panel changed saved first: a food
    /// goes as it stands there, and the panel closing shouldn't lose what's typed.
    func take(_ draft: AmountDraft, at date: Date, intent: LogSelection.Intent) {
        guard let entry = draft.entry else { return }
        if draft.amountChanged || date != entry.date, let edited = edited(draft, at: date) { update(edited) }
        select(entry, intent: intent)
    }

    /// An entry at a new amount, or `count` times what it was for a food that's gone.
    func rescaled(_ entry: FoodEntry, food: Food?, unit: PortionUnit?, count: Double) -> FoodEntry {
        FoodEntries.rescaled(entry, food: food, unit: unit, count: count)
    }
}
