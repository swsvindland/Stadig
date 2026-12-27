import Foundation
import NutritionEngine
import Testing

/// The words of NutritionEngine's types, in entries, days, plans and check-ins, as the apps have stored them so far. A record with a word an app
/// doesn't know isn't read at all, so a case renamed while tidying up would take away everything stored with it. A renamed case keeps its old word:
/// `case new = "old"`.
@Suite("Stored words")
struct StoredWordsTests {
    @Test func everyWordStoredIsStillRead() {
        let changes: [[String]] = [
            lost(CheckIn.Status.self, "updated learning holding manual steps"),
            changed(DayState.self, "inProgress complete partial fasting"),
            changed(DietHistory.self, "none recentCut longCut bulking"),
            changed(DoseTime.self, "morning midday afternoon evening bedtime"),
            lost(EntrySource.self, "search barcode recent favorite copied quickAdd photo description label shortcut recipe plan drink"),
            changed(Hunger.self, "notReally some aLot allTheTime"),
            changed(KeepGoing.self, "yes notSure no"),
            lost(PlanDecision.Outcome.self, "carryOn slowGain cutAgain finish"),
            lost(PlanDecision.Cause.self, "none keepGoing hunger tiredness strength calories logging length finishLine"),
            changed(Tiredness.self, "fresh fine tired wipedOut"),
        ]
        #expect(changes.flatMap(\.self) == [])
    }

    /// An entry's vitamins and a label's lines are stored under these.
    @Test func everyNutrientKeepsItsKey() {
        let stored =
            "fiber potassium magnesium calcium iron vitaminC folate vitaminB12 sodium saturatedFat vitaminD omega3 zinc vitaminA vitaminK "
            + "vitaminE vitaminB6 thiamin riboflavin niacin pantothenicAcid choline phosphorus selenium copper manganese caffeine"
        #expect(Set(Micronutrients.all.map(\.key)) == Set(stored.split(separator: " ").map(String.init)))
    }

    @Test(arguments: [
        #"{"everyDay":{}}"#, #"{"weekdays":{"_0":[1,4]}}"#, #"{"everyOtherDay":{"from":"2026-10-19"}}"#, #"{"trainingDays":{}}"#,
        #"{"restDays":{}}"#,
    ])
    func theDaysOfADoseAreStoredAsTheyWere(json: String) {
        #expect(same(DoseDays.self, json))
    }

    @Test(arguments: [#"{"health":{"_0":"00000000-0000-0000-0000-000000000001"}}"#, #"{"manual":{}}"#])
    func whereAWeighInCameFromIsStoredAsItWas(json: String) {
        #expect(same(WeighIn.Source.self, json))
    }

    /// What's wrong with `words`, each as an app has stored it: one that isn't read any more, or is written differently.
    private func lost<T: Codable>(_ type: T.Type, _ words: String) -> [String] {
        words.split(separator: " ").filter { word in
            let json = "[\(Int(word) == nil ? "\"\(word)\"" : String(word))]"
            let read = try? JSONDecoder().decode([T].self, from: Data(json.utf8))
            return read.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } != json
        }.map { "\(type) \($0)" }
    }

    /// And one that's new, so that it's listed here before anything is stored with it.
    private func changed<T: Codable & CaseIterable & RawRepresentable>(_ type: T.Type, _ words: String) -> [String] {
        let listed = Set(words.split(separator: " ").map(String.init))
        return lost(type, words) + T.allCases.map { "\($0.rawValue)" }.filter { !listed.contains($0) }.map { "\(type) \($0) isn't listed" }
    }

    /// Whether JSON with something inside its word is still read and written as it is.
    private func same<T: Codable>(_ type: T.Type, _ json: String) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let read = try? JSONDecoder().decode([T].self, from: Data("[\(json)]".utf8))
        return read.flatMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) } == "[\(json)]"
    }
}
