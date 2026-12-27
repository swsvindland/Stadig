import FoodDatabase
import Foundation
import Testing

/// The words of FoodDatabase's types, in a person's own foods, as the apps have stored them so far. A record with a word an app doesn't know isn't
/// read at all, so a case renamed while tidying up would take away everything stored with it. A renamed case keeps its old word: `case new = "old"`.
@Suite("Stored words")
struct StoredWordsTests {
    @Test func everyWordStoredIsStillRead() {
        let changes: [[String]] = [
            lost(FoodBasis.self, "g ml serving"),
            lost(FoodSource.self, "usda off custom recipe label"),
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
}
