import Foundation
import LiftEngine
import Testing

/// The words of LiftEngine's types, in blocks, sessions, photos and answers, as the apps have stored them so far. A record with a word an app doesn't
/// know isn't read at all, so a case renamed while tidying up would take away everything stored with it. A renamed case keeps its old word:
/// `case new = "old"`.
@Suite("Stored words")
struct StoredWordsTests {
    @Test func everyWordStoredIsStillRead() {
        let changes: [[String]] = [
            changed(BlockFocus.self, "strength hypertrophy mixed"),
            changed(CardioTarget.Kind.self, "baseline progress held easy"),
            changed(DayFocus.self, "full upper lower push pull legs"),
            changed(ProgressPhoto.Pose.self, "front side back"),
            changed(Recovered.self, "yes mostly notReally"),
            changed(SessionBlockKind.self, "warmup limiter main accessory conditioning cooldown recovery"),
            changed(SessionEffort.self, "easy aboutRight hard tooMuch"),
            changed(SlotRole.self, "main accessory mobility warmup conditioning stretch recovery"),
            changed(SplitKind.self, "fullBody upperLower upperLowerPushPullLegs pushPullLegs"),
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
