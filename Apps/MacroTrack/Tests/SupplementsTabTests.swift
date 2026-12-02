import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Supplements are on by choice, or until chosen by whether there's a stack, and the tab and
/// reminders follow.
@MainActor
struct SupplementsTabTests {
    func supplement(_ name: String = "Fish oil", doses: [Dose] = []) -> Supplement {
        let facts = SupplementFacts(
            id: "custom:\(name)", name: name, servingCount: 1, unit: "softgel",
            ingredients: [SupplementIngredient(name: "EPA", amount: 216, unit: "mg")], source: .custom)
        return Supplement(facts: facts, doses: doses)
    }

    func model() -> AppModel {
        let model = TestEnvironment().model()
        model.onboard()
        return model
    }

    @Test func supplementsFollowTheStackUntilSet() {
        let model = model()
        #expect(!model.tracksSupplements)
        #expect(model.settings.tracksSupplements == nil)

        model.save(supplement: supplement())
        #expect(model.tracksSupplements)
        #expect(model.settings.tracksSupplements == true)
    }

    @Test func addingOneTurnsThemBackOn() throws {
        let model = model()
        model.setTracksSupplements(false)
        #expect(!model.tracksSupplements)

        model.save(supplement: supplement())
        #expect(model.tracksSupplements)

        model.setTracksSupplements(false)
        var edited = try #require(model.supplements.first)
        edited.doses = [Dose(time: .evening, count: 1)]
        model.save(supplement: edited)
        #expect(!model.tracksSupplements)
        #expect(model.settings.tracksSupplements == false)
    }

    /// A supplement that syncs in from another device doesn't write the setting: this device may be
    /// waiting on the same record for its settings, and a write now would outrank theirs.
    @Test func aNewDeviceWaitsForTheStack() {
        let model = model()
        #expect(!model.tracksSupplements)
        #expect(model.settings.tracksSupplements == nil)

        model.store.save(supplement())
        model.reload()
        #expect(model.tracksSupplements)
        #expect(model.settings.tracksSupplements == nil)
    }

    @Test func remindersWaitWhileSupplementsAreOff() {
        let model = model()
        model.save(supplement: supplement(doses: [Dose(time: .evening, count: 1)]))
        model.updateSettings {
            $0.supplementReminders = true
            $0.doseTimes = [.evening: 20 * 60]
        }
        let now = model.today.date()
        #expect(!SupplementReminders.wanted(model, now: now).isEmpty)

        model.setTracksSupplements(false)
        #expect(SupplementReminders.wanted(model, now: now).isEmpty)
    }

    @Test func turningThemOffLeavesTheirTab() throws {
        let model = model()
        model.save(supplement: supplement())
        model.tab = .supplements
        model.setTracksSupplements(false)
        #expect(model.tab == .today)

        // Never set: the stack is what keeps them on, so emptying it lands on Today.
        let other = self.model()
        other.store.save(supplement())
        other.reload()
        let only = try #require(other.supplements.first)
        #expect(other.settings.tracksSupplements == nil)
        other.tab = .supplements
        other.delete(supplement: only.id)
        #expect(other.tab == .today)
    }

    @Test func pausingTheLastOneLeavesTheirTab() throws {
        let model = model()
        model.store.save(supplement())
        model.reload()
        let only = try #require(model.supplements.first)
        #expect(model.settings.tracksSupplements == nil)
        model.tab = .supplements
        model.setPaused(true, supplement: only)
        #expect(model.tab == .today)
    }

    @Test func aRemindersTapOpensTheSupplementsTab() {
        let model = model()
        model.save(supplement: supplement())
        model.tab = .log
        model.showDoses()
        #expect(model.tab == .supplements)

        model.setTracksSupplements(false)
        model.tab = .log
        model.showDoses()
        #expect(model.tab == .today)
    }

    @Test func theSupplementsLinkOpensTheTabOrTheStack() throws {
        let url = try #require(URL(string: "macrotrack://supplements"))
        let model = model()
        model.save(supplement: supplement())
        DeepLink.open(url, model: model)
        #expect(model.tab == .supplements)
        #expect(!model.showSupplements)

        model.setTracksSupplements(false)
        DeepLink.open(url, model: model)
        #expect(model.showSupplements)
        #expect(model.tab != .supplements)
    }

    @Test func theTabIsForPhonesToo() {
        #expect(!AppTab.supplements.isSidebarOnly)
        #expect(AppTab.supplements.compactFallback == .supplements)
    }
}
