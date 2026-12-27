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
            changed(CardioSpec.Setting.self, "incline easyInterval"),
            changed(ConditioningSpec.Style.self, "steady intervals"),
        ]
        #expect(changes.flatMap(\.self) == [])
    }

    /// What's wrong with `words`, each as an app has stored it: one that isn't read any more, or is written differently, and a case that isn't
    /// among them, so that it's listed here before anything is stored with it.
    private func changed<T: Codable & CaseIterable & RawRepresentable>(_ type: T.Type, _ words: String) -> [String] {
        let listed = words.split(separator: " ").map(String.init)
        let name = String(reflecting: type)
        let lost = listed.map { Int($0) == nil ? "\"\($0)\"" : $0 }.filter { word in
            let read = try? JSONDecoder().decode([T].self, from: Data("[\(word)]".utf8))
            return read.flatMap { try? JSONEncoder().encode($0) }.map { String(decoding: $0, as: UTF8.self) } != "[\(word)]"
        }
        let new = T.allCases.map { "\($0.rawValue)" }.filter { !listed.contains($0) }
        return lost.map { "\(name) \($0) isn't read any more: keep the old word, `case new = \($0)`" }
            + new.map { "\(name) \($0) is new: list it here" }
    }
}
