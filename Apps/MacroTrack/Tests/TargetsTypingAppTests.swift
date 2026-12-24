import Foundation
import NutritionEngine
import Testing

@testable import MacroTrack

/// The targets sheet's numbers as the iPhone reads them while someone types: `TargetsDraft` with the
/// app's own number reader (`Format.parse`).
@MainActor
struct TargetsTypingAppTests {
    let plan = MacroTargets(kcal: 2_098, protein: 180, carbs: 205, fat: 62)

    /// The draft's calories after each key of `text`, and after each is taken back.
    func typed(_ text: String, in field: TargetsDraft.Field = .kcal) -> (forward: [Double], back: [Double], draft: TargetsDraft) {
        var draft = TargetsDraft(plan)
        func value(_ length: Int) -> Double {
            draft.type(String(text.prefix(length)), in: field, read: Format.parse)
            return draft.value(field)
        }
        let forward = (1...text.count).map(value)
        let typed = draft
        return (forward, (1..<text.count).reversed().map(value), typed)
    }

    @Test("2,100, 2.100 and 2 100 are typed as the same calories, whichever way the language groups them")
    func aGroupedNumber() {
        for (locale, grouped) in [("en_US", "2,100"), ("de_DE", "2.100"), ("fr_FR", "2\u{202F}100")] {
            #expect(2_100.formatted(.number.locale(Locale(identifier: locale))) == grouped)
            let keys = typed(grouped)
            #expect(keys.forward == [2, 2, 21, 210, 2_100], "\(locale)")
            #expect(keys.back == [210, 21, 2, 2], "\(locale)")
            #expect(keys.draft == typed("2100").draft && keys.draft.numbers == plan.calories(2_100), "\(locale)")
        }
    }

    @Test("In a macro's grams a point or a comma is for decimals")
    func decimals() {
        for text in ["62.5", "62,5"] {
            #expect(typed(text, in: .fat).forward == [6, 62, 62, 62.5], "\(text)")
        }
    }

    @Test("What isn't a number changes nothing")
    func notANumber() {
        for text in ["", "abc", "1/0"] {
            var draft = TargetsDraft(plan)
            draft.type(text, in: .protein, read: Format.parse)
            #expect(draft == TargetsDraft(plan), "\(text)")
        }
    }
}
