import Foundation
import NutritionEngine
import SystemCore

/// The foods picked out on the Log tab, and what an hour's button or a target does with them. It
/// survives a change of day, which is how a food is taken to another one.
struct LogSelection: Equatable {
    typealias Intent = FoodMove.Intent

    var ids: Set<UUID> = []
    var intent: Intent = .move
    /// The food picked out last, which ⇧-click extends from.
    var anchor: UUID?

    var isEmpty: Bool { ids.isEmpty }
}

extension AppModel {
    /// The foods selected, earliest first.
    var selectedEntries: [FoodEntry] { selection.isEmpty ? [] : foodLog.all.filter { selection.ids.contains($0.id) } }

    func toggleSelection(_ entry: FoodEntry) {
        if selection.ids.remove(entry.id) == nil {
            selection.ids.insert(entry.id)
            selection.anchor = entry.id
        }
    }

    /// An hour's foods: a tap starts or extends the selection, so a partly selected hour selects
    /// the rest, and a whole one lets go.
    func toggleSelection(_ group: HourGroup) {
        let ids = Set(group.entries.map(\.id))
        if ids.isSubset(of: selection.ids) { selection.ids.subtract(ids) } else { selection.ids.formUnion(ids) }
    }

    /// A meal's foods, the same way.
    func toggleSelection(_ meal: Moment) {
        let ids = Set(meal.entries.map(\.id))
        if ids.isSubset(of: selection.ids) { selection.ids.subtract(ids) } else { selection.ids.formUnion(ids) }
    }

    /// From the food picked out last to this one, through what's between them on screen: ⇧-click.
    /// With that one no longer picked out or not on this day, from the nearest that is.
    func extendSelection(to entry: FoodEntry, in order: DayOrder = .time) {
        let all = allEntries(on: entry.day)
        let rows = order.listed(all) ?? all
        guard let target = rows.firstIndex(where: { $0.id == entry.id }) else { return toggleSelection(entry) }
        let last = selection.anchor.flatMap { id in selection.ids.contains(id) ? rows.firstIndex { $0.id == id } : nil }
        let selected = rows.indices.filter { selection.ids.contains(rows[$0].id) }
        guard let anchor = last ?? selected.min(by: { abs($0 - target) < abs($1 - target) }) else { return toggleSelection(entry) }
        selection.ids.formUnion(rows[min(anchor, target)...max(anchor, target)].map(\.id))
    }

    func clearSelection() { selection = LogSelection() }

    /// One food picked out to take elsewhere, from its amount.
    func select(_ entry: FoodEntry, intent: LogSelection.Intent) { selection = LogSelection(ids: [entry.id], intent: intent, anchor: entry.id) }

    /// Takes the selection to a place by its intent: a move ends the selection, and a copy keeps it,
    /// so the same foods can go to another day next.
    func placeSelection(_ placement: Placement, named name: String) {
        let chosen = selectedEntries
        guard !chosen.isEmpty else { return }
        place(FoodMove(chosen, selection.intent, to: placement, calendar: .current), count: chosen.count, named: name)
    }

    /// Takes the selection to chosen days, each food at its own time of day. A move goes to the
    /// first of them and leaves copies on the rest.
    func placeSelection(on days: [Day]) {
        let chosen = selectedEntries
        guard !chosen.isEmpty, let first = days.first else { return }
        let name = days.count == 1 ? dayName(first) : "\(days.count) days"
        place(FoodMove(chosen, selection.intent, on: days, calendar: .current), count: chosen.count, named: name)
    }

    private func place(_ placed: FoodMove, count: Int, named name: String) {
        switch selection.intent {
        case .move:
            move(placed, message: "Moved \(foods(count)) to \(name)")
            clearSelection()
        case .copy:
            log(placed.copies, message: "Copied \(foods(count)) to \(name)")
        }
    }

    func deleteSelection() {
        delete(entries: selectedEntries.map(\.id))
        clearSelection()
    }

    /// "today", "tomorrow", "Mon, Nov 2": how a toast names a day.
    func dayName(_ day: Day) -> String {
        switch PlacedDay(day, today: today) {
        case .tomorrow: "tomorrow"
        case .today, .yesterday, .date: Format.relative(day, today: today)
        }
    }

    private func foods(_ count: Int) -> String { count == 1 ? "1 food" : "\(count) foods" }

    /// Moves foods, leaving copies on other days, with one toast for it all: its Undo puts the
    /// foods back and takes the copies away. If the copies can't be saved, nothing moves.
    private func move(_ placed: FoodMove, message: String) {
        let fast = fasts.last
        let before = fast.flatMap(fastRun)
        guard placed.copies.isEmpty || log(placed.copies) else { return }
        update(placed.moved, message: message)
        toast?.undo = placed.copies.map(\.id)
        noteFastChange(fast, from: before)
    }

    /// Says so in the toast when moving food ended a fast, or set one running again.
    private func noteFastChange(_ fast: Fast?, from before: FastRun?) {
        guard let fast, let before, let after = fastRun(fast), before.isRunning != after.isRunning else { return }
        if after.isRunning {
            toast?.message += " · your fast is running again"
        } else if let end = after.end {
            toast?.message += " · ended your \(Format.duration(after.duration(at: end))) fast"
        }
    }
}
