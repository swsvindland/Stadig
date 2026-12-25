import Foundation
import OSLog
import SystemCore
import SystemRecords
import Testing

@testable import HealthBridge

@Suite struct HealthChoiceTests {
    @Test func theSyncedSwitchStandsUntilThisDeviceHasItsOwn() {
        var choice = HealthChoice()
        #expect(choice.savesNow(synced: true) && !choice.savesNow(synced: false))
        choice.setSaves(false)
        #expect(!choice.savesNow(synced: true))
        choice.setSaves(true)
        #expect(choice.savesNow(synced: false), "another device's switch no longer counts here")
    }

    @Test func disconnectingStopsSavingAndConnectingTurnsItOn() {
        var choice = HealthChoice(saves: false)
        choice.disconnect()
        #expect(choice.isDisconnected && !choice.savesNow(synced: true))
        choice.connect()
        #expect(!choice.isDisconnected && choice.savesNow(synced: false))
    }

    @Test func eachAppKeepsItsOwn() throws {
        let names = ["HealthChoiceTests-lift-\(UUID().uuidString)", "HealthChoiceTests-macro-\(UUID().uuidString)"]
        let lift = try #require(UserDefaults(suiteName: names[0]))
        let macro = try #require(UserDefaults(suiteName: names[1]))
        defer { for (defaults, name) in zip([lift, macro], names) { defaults.removePersistentDomain(forName: name) } }
        var choice = HealthChoice(lift)
        #expect(choice == HealthChoice())
        choice.setSaves(false)
        choice.disconnect()
        choice.keep(in: lift)
        #expect(HealthChoice(lift) == HealthChoice(isDisconnected: true, saves: false), "kept between launches")
        #expect(HealthChoice(macro) == HealthChoice())
    }
}

#if canImport(HealthKit)
@Suite struct IncompleteFoodTests {
    @Test func aFoodSavedWithoutProteinIsIncompleteOnceProteinIsAllowed() {
        func food(protein: Double) -> HealthFood {
            HealthFood(id: UUID(), date: .now, name: "Oats", nutrients: Nutrients(kcal: 150, protein: protein, carbs: 27, fat: 3), version: 1)
        }
        func samples(_ food: HealthFood, _ keys: [String]) -> Set<String> { Set(keys.map { HealthTypes.syncIdentifier(food.id, key: $0) }) }
        let without = food(protein: 5)
        let whole = food(protein: 5)
        let none = food(protein: 0)
        let absent = food(protein: 5)
        let held = [
            without.id: samples(without, ["kcal", "carbs", "fat"]), whole.id: samples(whole, ["kcal", "protein", "carbs", "fat"]),
            none.id: samples(none, ["kcal", "carbs", "fat"]),
        ]
        let foods = [without, whole, none, absent]
        #expect(HealthBridge.incomplete(foods, held: held, allowed: ["kcal", "protein", "carbs", "fat"]) == [without.id])
        #expect(HealthBridge.incomplete(foods, held: held, allowed: ["kcal", "carbs", "fat"]).isEmpty, "nothing to add while it's still off")
    }

    @Test func eachMacroHasItsSwitch() {
        #expect(HealthMacro.allCases.allSatisfy { macro in HealthTypes.dietary.contains { $0.key == macro.rawValue } })
    }
}
#endif

@Suite struct SavingWhatItCanTests {
    struct Refused: Error {}
    struct Locked: Error {}

    @Test func oneRefusalKeepsOnlyItselfOut() async {
        let saved = await savingWhatItCan(
            Array(1...40), stops: { $0 is Locked },
            save: { batch in
                if batch.contains(7) || batch.contains(33) { throw Refused() }
            })
        #expect(saved.sorted() == (1...40).filter { $0 != 7 && $0 != 33 })
    }

    /// Health's own errors can say what they were given: the log has their kind.
    @Test func aRefusalIsLoggedByItsKind() async throws {
        struct Quoting: Error, CustomStringConvertible { var description: String { "won't take Porridge, 412 kcal" } }
        let start = Date()
        _ = await savingWhatItCan([1], stops: { _ in false }, save: { _ in throw Quoting() })
        var lines: [String] = []
        for _ in 0..<20 where !lines.contains(where: { $0.hasPrefix("Couldn't save 1 to Health") }) {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            lines = try store.getEntries(
                at: store.position(date: start), matching: NSPredicate(format: "subsystem == %@", "dev.svindland.stadig")
            ).map(\.composedMessage)
        }
        #expect(lines.contains("Couldn't save 1 to Health: \(LogWords.of(Quoting()))"))
        #expect(!lines.contains { $0.contains("Porridge") })
    }

    @Test func aGoodBatchIsOneWrite() async {
        var writes = 0
        let saved = await savingWhatItCan(Array(1...40), stops: { $0 is Locked }, save: { _ in writes += 1 })
        #expect(saved.count == 40 && writes == 1)
        #expect(await savingWhatItCan([Int](), stops: { _ in false }, save: { _ in writes += 1 }).isEmpty && writes == 1)
    }

    @Test func aLockedDeviceIsNotAskedAgain() async {
        var writes = 0
        let saved = await savingWhatItCan(
            Array(1...40), stops: { $0 is Locked },
            save: { _ in
                writes += 1
                throw Locked()
            })
        #expect(saved.isEmpty && writes == 1)
    }
}
