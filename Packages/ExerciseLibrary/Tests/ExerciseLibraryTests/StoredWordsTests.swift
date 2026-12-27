import ExerciseLibrary
import Foundation
import Testing

/// The words of ExerciseLibrary's types, in gyms, blocks and sessions, as the apps have stored them so far. A record with a word an app doesn't know
/// isn't read at all, so a case renamed while tidying up would take away everything stored with it. A renamed case keeps its old word:
/// `case new = "old"`.
@Suite("Stored words")
struct StoredWordsTests {
    @Test func everyWordStoredIsStillRead() {
        let changes: [[String]] = [
            changed(Apparatus.self, "bench rack pullUpBar dipStation box landmine gluteHamBench backExtensionBench sauna steamRoom"),
            changed(CardioMeasure.Unit.self, "level speed splitPace pace skips floors metres distance rounds"),
            lost(CardioSpec.Setting.self, "incline easyInterval"),
            lost(ConditioningSpec.Style.self, "steady intervals"),
        ]
        #expect(changes.flatMap(\.self) == [])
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
}
