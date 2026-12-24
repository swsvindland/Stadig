import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroTrack

/// What's typed on the amount panel goes with a food taken elsewhere. The panel's numbers are
/// FoodLogging's, and so are their tests.
@MainActor
struct AmountDraftTests {
    /// A food logged long enough ago that nothing about today can touch it.
    let eaten = Date(timeIntervalSince1970: 1_790_000_000)

    func model() -> AppModel {
        let model = TestEnvironment().model()
        model.onboard()
        return model
    }

    /// A logged food at a count of a unit.
    func logged(_ model: AppModel, count: Double, unitID: String) throws -> FoodEntry {
        let banana = try model.requireFood(Foods.bananaID)
        let unit = try model.requireUnit(banana, unitID)
        let entry = model.entry(for: banana, count: count, unit: unit, source: .search, date: eaten)
        model.log([entry])
        model.toast = nil
        return entry
    }

    /// Tap a food at 100 g, type 200, Move, To Tomorrow: it goes at 200 g.
    @Test func moveTakesAnAmountTypedFirst() throws {
        let model = model()
        let entry = try logged(model, count: 100, unitID: "g")
        var draft = model.draft(for: .edit(entry))
        draft.amount.choose(200)

        model.take(draft, at: entry.date, intent: .move)
        model.placeSelection(on: [entry.day.adding(days: 1)])

        let moved = try #require(model.allEntries(on: entry.day.adding(days: 1)).first)
        #expect(moved.id == entry.id)
        #expect(moved.grams == 200)
        #expect(model.allEntries(on: entry.day).isEmpty)
    }

    /// A copy starts from the food as it stands on the panel, so the one it came from says the same.
    @Test func copyTakesAnAmountTypedFirst() throws {
        let model = model()
        let entry = try logged(model, count: 100, unitID: "g")
        var draft = model.draft(for: .edit(entry))
        draft.amount.choose(200)

        model.take(draft, at: entry.date, intent: .copy)
        model.placeSelection(on: [entry.day.adding(days: 1)])

        #expect(model.allEntries(on: entry.day).first?.grams == 200)
        #expect(model.allEntries(on: entry.day.adding(days: 1)).first?.grams == 200)
    }

    @Test func aMoveTakesATimeChangedFirst() throws {
        let model = model()
        let entry = try logged(model, count: 100, unitID: "g")
        let later = eaten.addingTimeInterval(600)

        model.take(model.draft(for: .edit(entry)), at: later, intent: .move)

        #expect(model.allEntries(on: entry.day).first?.date == later)
        #expect(model.selection.ids == [entry.id])
    }

    /// Nothing changed, nothing's written: an entry doesn't read as edited for being picked out.
    @Test func takingAFoodLeftAsItIsSavesNothing() throws {
        let model = model()
        let entry = try logged(model, count: 100, unitID: "g")
        let stored = try #require(model.allEntries(on: entry.day).first)

        model.take(model.draft(for: .edit(stored)), at: stored.date, intent: .move)

        #expect(model.allEntries(on: entry.day).first == stored)
        #expect(model.selection.ids == [entry.id])
    }
}
