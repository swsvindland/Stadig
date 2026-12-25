import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Supplement reminders: a time of day with doses still open, from now on, for three days.
@MainActor
struct SupplementReminderTests {
    func modelWithAStack() -> (AppModel, Supplement) {
        let model = TestEnvironment().model()
        model.onboard()
        let facts = SupplementFacts(
            id: "custom:fish-oil", name: "Fish oil", servingCount: 1, unit: "softgel",
            ingredients: [SupplementIngredient(name: "EPA", amount: 216, unit: "mg")], source: .custom)
        let fish = Supplement(facts: facts, doses: [Dose(time: .morning, count: 2), Dose(time: .evening, count: 1)])
        model.save(supplement: fish)
        model.updateSettings {
            $0.supplementReminders = true
            $0.doseTimes = [.morning: 8 * 60, .evening: 20 * 60]
        }
        return (model, fish)
    }

    @Test func eachOpenTimeForThreeDaysGetsOne() throws {
        let (model, _) = modelWithAStack()
        let wanted = SupplementReminders.wanted(model, now: model.today.date())
        #expect(wanted.count == 6)
        let morning = try #require(wanted["dose-\(model.today.iso)-morning"])
        #expect(morning.date == model.today.at(minutes: 8 * 60))
        #expect(morning.body.contains("Fish oil"))
        #expect(wanted["dose-\(model.today.adding(days: 2).iso)-evening"] != nil)
    }

    @Test func aTakenDoseAndAPastTimeLoseTheirs() {
        let (model, _) = modelWithAStack()
        _ = model.takeAll(at: .morning, on: model.today)
        let wanted = SupplementReminders.wanted(model, now: model.today.date())
        #expect(wanted["dose-\(model.today.iso)-morning"] == nil)
        #expect(wanted.count == 5)

        // Late in the evening, today's are behind.
        let late = SupplementReminders.wanted(model, now: model.today.at(hour: 21, minute: 0))
        #expect(late.keys.allSatisfy { !$0.contains(model.today.iso) })
        #expect(late.count == 4)
    }

    @Test func remindersOffWantsNone() {
        let (model, _) = modelWithAStack()
        model.updateSettings { $0.supplementReminders = false }
        #expect(SupplementReminders.wanted(model, now: model.today.date()).isEmpty)
    }

    @Test func aSupplementInTheStackIsFoundByItsBarcodeAndTakenWithUndo() throws {
        let model = TestEnvironment().model()
        model.onboard()
        var facts = SupplementFacts(
            id: "custom:Multi", name: "Multi", unit: "tablet", ingredients: [SupplementIngredient(name: "Zinc", amount: 11, unit: "mg")],
            source: .custom)
        facts.barcode = "00031604010539"
        model.store.save(Supplement(facts: facts))
        model.reload()
        #expect(model.ownSupplement(barcode: "036000291452") == nil)
        let found = try #require(model.ownSupplement(barcode: "031604010539"))

        model.takeExtra(found)

        #expect(model.supplementLogs.count == 1)
        let toast = try #require(model.toast)
        #expect(toast.undoDoses == model.supplementLogs.map(\.id))
        model.undo(toast)
        #expect(model.supplementLogs.isEmpty)
    }

    @Test func takingAllATimesDosesShowsUndo() throws {
        let (model, _) = modelWithAStack()
        #expect(model.takeAll(at: .morning, on: model.today) == 1)
        #expect(model.doses(on: model.today).filter { $0.dose.time == .morning }.allSatisfy { $0.taken })
        // Nothing left to take there.
        #expect(model.takeAll(at: .morning, on: model.today) == 0)
        let evening = try #require(model.doses(on: model.today).first { $0.dose.time == .evening })
        model.skip(evening, on: model.today)
        #expect(model.doses(on: model.today).first { $0.dose.time == .evening }?.skipped == true)
        // Taking a skipped dose replaces the skip.
        model.take(model.doses(on: model.today).filter { $0.dose.time == .evening }, on: model.today, message: "Took it")
        #expect(model.doses(on: model.today).allSatisfy { $0.taken })
        let toast = try #require(model.toast)
        model.undo(toast)
        #expect(model.doses(on: model.today).first { $0.dose.time == .evening }?.open == true)
    }
}

/// What Siri and Shortcuts say and log, with the model in whatever state the app left it.
@MainActor
struct IntentTests {
    @Test func theRemainingSentenceSaysWhatsLeft() throws {
        let model = TestEnvironment().model()
        #expect(model.remainingSentence == "", "nothing before setup")
        SampleData.seedIfEmpty(model)
        model.start(try #require(model.recommendation))
        let sentence = model.remainingSentence
        #expect(sentence.hasSuffix(" today."))
        #expect(sentence.first?.isUppercase == true || sentence.first?.isNumber == true)

        model.quickAdd(name: "Feast", nutrients: Nutrients(kcal: 9000, protein: 400, carbs: 0, fat: 0))
        #expect(model.remainingSentence.contains("kcal over"))
        #expect(!model.remainingSentence.contains("protein to go"))
    }

    @Test func aDescriptionWithoutTheModelLogsTheBestMatch() async throws {
        let model = TestEnvironment().model()
        model.onboard()
        #expect(!model.ai.canDescribe, "tests never configure Apple's model")
        let asked = Date()
        let reply = await model.logDescribed("banana")
        let answered = Date()
        #expect(reply.hasPrefix("Logged "))
        let entry = try #require(model.entries.last)
        #expect(entry.source == .shortcut)
        // Eaten when asked, however long the search took: a busy machine can make that seconds. (A
        // second either side for the store's millisecond dates.)
        #expect(entry.date > asked.addingTimeInterval(-1) && entry.date < answered.addingTimeInterval(1))
        #expect(entry.nutrients.kcal > 0)
    }

    @Test func aStaleDayIsCaughtUpBeforeAnIntentRuns() {
        let model = TestEnvironment().model()
        model.onboard()
        // As if the app was last active yesterday and Siri woke it after midnight.
        model.today = model.today.adding(days: -1)
        model.selectedDay = model.today
        model.refreshDay()
        #expect(model.today == .today)
        #expect(model.selectedDay == .today)
    }
}
