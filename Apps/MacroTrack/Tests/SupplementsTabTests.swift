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

    /// A paused supplement is still in the stack: someone pausing the last one is taking a break,
    /// not stopping, and their tab stays with the stack in it.
    @Test func pausingTheLastOneKeepsTheirTab() throws {
        let model = model()
        model.store.save(supplement())
        model.reload()
        let only = try #require(model.supplements.first)
        #expect(model.settings.tracksSupplements == nil)
        model.tab = .supplements
        model.setPaused(true, supplement: only)
        #expect(model.tracksSupplements)
        #expect(model.tab == .supplements)
        #expect(model.settings.tracksSupplements == nil, "a pause isn't a choice")
    }

    /// The stack is what's kept, paused or not: Settings and the Plan card say how many there are, and
    /// when every one is paused, say so rather than "None" or an offer to add the first.
    @Test func theStackIsDescribedPausedOrNot() throws {
        let model = model()
        #expect(model.stackCount == "None")
        #expect(model.stackSummary == nil)
        model.store.save(supplement("Fish oil"))
        model.store.save(supplement("Vitamin D"))
        model.reload()
        #expect(model.stackCount == "2")
        #expect(model.stackSummary == "2 in your stack")
        model.setPaused(true, supplement: try #require(model.supplements.first))
        #expect(model.stackCount == "2", "one paused is still two in the stack")
        #expect(model.stackSummary == "2 in your stack, 1 paused", "the card lists only the one being taken")
        for supplement in model.supplements where !supplement.paused { model.setPaused(true, supplement: supplement) }
        #expect(model.activeSupplements.isEmpty)
        #expect(model.stackCount == "2, all paused")
        #expect(model.stackSummary == "2 in your stack, all paused")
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

    /// The hero's words beside the number, and its rulers read out, as the day's doses are marked.
    @Test func theHeroSaysWhatsLeft() throws {
        let model = model()
        model.save(supplement: supplement("Fish oil", doses: [Dose(time: .morning, count: 1)]))
        model.save(supplement: supplement("Magnesium", doses: [Dose(time: .morning, count: 1), Dose(time: .bedtime, count: 1)]))
        let today = model.today
        #expect(SupplementPlan.summary(model.doses(on: today)).progressLabel == "0 of 3 taken")

        let fishOil = try #require(model.doses(on: today).first { $0.supplement.name == "Fish oil" })
        model.take([fishOil], on: today)
        var summary = SupplementPlan.summary(model.doses(on: today))
        #expect(summary.heroCount == 2 && summary.heroUnit == "to take")
        #expect(summary.progressLabel == "1 of 3 taken")
        #expect(summary.timesLabel == "Morning 1 of 2 done, Bedtime to take")

        // All marked, one skipped: the number is what was taken, and beside it what was skipped.
        // Not "0 to take", and not Today's folded "2 taken, 1 skipped" said twice.
        let bedtime = try #require(model.doses(on: today).first { $0.dose.time == .bedtime })
        model.skip(bedtime, on: today)
        model.take(model.doses(on: today).filter(\.open), on: today)
        summary = SupplementPlan.summary(model.doses(on: today))
        #expect(summary.open == 0)
        #expect(summary.heroCount == 2 && summary.heroUnit == "taken")
        #expect(summary.progressLabel == "1 skipped")
        #expect(summary.markedLabel == "2 taken, 1 skipped")
        #expect(summary.timesLabel == "Morning done, Bedtime done")

        // The skip taken after all: all done.
        let skipped = try #require(model.doses(on: today).first { $0.skipped })
        model.take([skipped], on: today)
        summary = SupplementPlan.summary(model.doses(on: today))
        #expect(summary.heroCount == 3 && summary.heroUnit == "taken")
        #expect(summary.progressLabel == "All done")
        #expect(summary.markedLabel == "All 3 taken")

        // Nothing due: none to take, and no rulers.
        let none = SupplementPlan.summary([])
        #expect(none.heroCount == 0 && none.heroUnit == "to take")
        #expect(none.progressLabel == "None due")
        #expect(none.times.isEmpty)
    }

    private func editor(_ lines: [(String, Double?, String)]) -> SupplementEditor {
        let facts = SupplementFacts(
            id: "custom:1", name: "Night mix", servingCount: 1, unit: "softgel",
            ingredients: lines.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: $0.2) }, source: .custom)
        return SupplementEditor(supplement: Supplement(facts: facts), isNew: true)
    }

    @Test func theEditorsFooter() {
        #expect(
            editor([("Calories", 10, "kcal"), ("Vitamin D3", 1_000, "IU"), ("Ashwagandha", 600, "mg")]).countedSummary
                == "Each serving counts as 10 kcal, 25 µg vitamin D.")
        #expect(editor([("Calories", 10, "kcal")]).countedSummary == "Each serving counts as 10 kcal.")
        #expect(editor([("Zinc", 11, "mg"), ("Calories", 0.5, "kcal")]).countedSummary == "Each serving counts as 11 mg zinc.")
        #expect(
            editor([("Ashwagandha", 600, "mg")]).countedSummary
                == "Nothing on this label is a nutrient Stadig Macro tracks, so doses are ticked off but add no numbers.")
    }

    @Test func theRemindersRowSaysWhen() {
        let model = model()
        model.save(supplement: supplement(doses: [Dose(time: .morning, count: 1), Dose(time: .evening, count: 1), Dose(time: .bedtime, count: 1)]))
        #expect(model.doseTimesInUse == [.morning, .evening, .bedtime])
        #expect(model.remindersLabel == "Off")

        model.updateSettings {
            $0.supplementReminders = true
            $0.doseTimes = [.morning: 7 * 60 + 30, .evening: 18 * 60 + 30, .bedtime: 22 * 60]
        }
        let times = [7 * 60 + 30, 18 * 60 + 30, 22 * 60].map { Format.time(model.today.at(minutes: $0)) }
        #expect(model.remindersLabel == "\(times[0]), \(times[1]) and \(times[2])")
    }

    @Test func theTabIsForPhonesToo() {
        #expect(!AppTab.supplements.isSidebarOnly)
        #expect(AppTab.supplements.compactFallback == .supplements)
    }
}
