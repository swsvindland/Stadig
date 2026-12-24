import Foundation
import Testing

@testable import NutritionEngine

/// The targets sheet's numbers as they're typed and stepped.
@Suite("The targets sheet's draft")
struct TargetsDraftTests {
    /// 2,098 kcal: 180 g protein, 205 carbs, 62 fat.
    let plan = MacroTargets(kcal: 2_098, protein: 180, carbs: 205, fat: 62)

    /// The app's reader as far as these need it: a number with a point or a comma for its decimals.
    func read(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: ".")) }

    /// The draft after each text in turn, as a field has it while it's typed over.
    func typed(_ texts: [String], in field: TargetsDraft.Field, over draft: TargetsDraft? = nil) -> TargetsDraft {
        var draft = draft ?? TargetsDraft(plan)
        for text in texts { draft.type(text, in: field, read: read) }
        return draft
    }

    @Test func typingCaloriesMovesCarbsAndFatFromWhereTheyWere() {
        let slowly = typed(["2", "24", "240", "2400"], in: .kcal)
        #expect(slowly == typed(["2400"], in: .kcal))
        #expect(slowly.numbers == plan.calories(2_400) && slowly.base == plan)
        #expect(slowly.numbers.protein == 180 && slowly.numbers.carbs > 205 && slowly.numbers.fat > 62)
        // On the way there's no room for carbs or fat, which don't stay at nothing.
        #expect(typed(["2"], in: .kcal).numbers == MacroTargets(kcal: 2, protein: 180, carbs: 0, fat: 0))
    }

    @Test func aGroupedNumberReadsAsOne() {
        let plain = typed(["2100"], in: .kcal)
        for text in ["2,100", "2.100", "2 100", "2'100", "2\u{00A0}100", "2\u{202F}100"] {
            #expect(typed([text], in: .kcal) == plain, "\(text)")
        }
        // As it's typed, and as a grouped number is taken back a digit at a time.
        #expect(typed(["2,", "2,1", "2,10"], in: .kcal).numbers.kcal == 210)
    }

    @Test func gramsKeepTheirDecimals() {
        #expect(typed(["62,5"], in: .fat).numbers == MacroTargets.grams(protein: 180, carbs: 205, fat: 62.5))
        #expect(typed(["180.5"], in: .protein).numbers.protein == 180.5)
        #expect(typed(["1.205"], in: .carbs).numbers.carbs == 1.205, "a point is a point, where in the calories it's a mark")
    }

    @Test func anEmptiedFieldKeepsTheNumber() {
        for field in TargetsDraft.Field.allCases {
            #expect(typed([""], in: field) == TargetsDraft(plan), "\(field)")
            #expect(typed(["x"], in: field) == TargetsDraft(plan), "\(field)")
        }
        #expect(typed(["2400", ""], in: .kcal) == typed(["2400"], in: .kcal))
        #expect(typed(["."], in: .kcal) == TargetsDraft(plan), "a mark alone is nothing typed")
    }

    @Test func aStepLandsOnRoundNumbers() {
        func stepped(_ field: TargetsDraft.Field, _ direction: Double) -> Double {
            var draft = TargetsDraft(MacroTargets(kcal: 2_098, protein: 181, carbs: 205, fat: 2))
            draft.nudge(field, by: direction)
            return draft.value(field)
        }
        #expect(stepped(.kcal, 1) == 2_100 && stepped(.kcal, -1) == 2_050)
        #expect(stepped(.protein, 1) == 185 && stepped(.protein, -1) == 180)
        #expect(stepped(.carbs, 1) == 210 && stepped(.carbs, -1) == 200)
        #expect(stepped(.fat, -1) == 0)
    }

    @Test func stepsOfCaloriesWorkFromTheSameStart() {
        var draft = TargetsDraft(plan)
        for _ in 0..<30 { draft.nudge(.kcal, by: -1) }
        #expect(draft.numbers.kcal == 600 && draft.numbers.carbs + draft.numbers.fat == 0 && draft.base == plan)
        for _ in 0..<30 { draft.nudge(.kcal, by: 1) }
        #expect(draft.numbers == plan.calories(2_100), "carbs and fat come back as they were split")
        // Typed after a step, it's still from there.
        #expect(typed(["2400"], in: .kcal, over: draft).numbers == plan.calories(2_400))
    }

    @Test func changingGramsForgetsTheStart() {
        let calories = typed(["2400"], in: .kcal)
        let grams = typed(["100"], in: .carbs, over: calories)
        #expect(grams.base == nil && grams.numbers == .grams(protein: 180, carbs: 100, fat: calories.numbers.fat))
        #expect(grams.numbers.kcal == grams.numbers.gramsKcal)
        var stepped = calories
        stepped.nudge(.fat, by: 1)
        #expect(stepped.base == nil && stepped.numbers.kcal == stepped.numbers.gramsKcal)
        // The next change of calories is from these.
        #expect(typed(["1800"], in: .kcal, over: grams).base == grams.numbers)
    }

    @Test func startingAgainForgetsItToo() {
        let reference = MacroTargets(kcal: 2_300, protein: 170, carbs: 250, fat: 69)
        var draft = typed(["1500"], in: .kcal)
        draft.start(from: reference)
        #expect(draft == TargetsDraft(reference))
    }

    @Test func aCalorieUnderIsUnder() {
        func gap(_ kcal: Double) -> Double {
            TargetsDraft(MacroTargets(kcal: kcal, protein: 180, carbs: 205, fat: 62)).gap(from: plan)
        }
        #expect(gap(2_097) == -1 && gap(2_099) == 1 && gap(1_948) == -150)
        #expect(gap(2_098) == 0 && gap(2_098.4) == 0 && gap(2_097.6) == 0)
    }

    @Test func whatCantBeSavedSaysWhy() {
        #expect(TargetsDraft(plan).problem == nil)
        #expect(typed(["2"], in: .kcal).problem == OwnTargets.problem(MacroTargets(kcal: 2, protein: 180, carbs: 0, fat: 0)))
        #expect(typed(["2"], in: .kcal).problem != nil)
    }
}
