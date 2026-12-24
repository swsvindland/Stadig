import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The line over the keyboard while food is typed: what's left of the day now, and after what's typed.
@Suite("What typing leaves of the day")
struct TypingSummaryTests {
    func targets(kcal: Double? = 2_200, protein: Double? = 180, carbs: Double? = 220, fat: Double? = 60) -> DailyTargets {
        DailyTargets(mode: .phase, kcal: kcal, protein: protein, carbs: carbs, fat: fat, note: "")
    }

    let counted = Nutrients(kcal: 599, protein: 78, carbs: 40, fat: 6)
    let toast = Nutrients(kcal: 90, protein: 20, carbs: 12, fat: 0.4)

    @Test func whatsLeftNowAndAfterIt() throws {
        let idle = TypingSummary(targets: targets(), counted: counted, adding: nil)
        #expect(idle.reading == .left && idle.now == 1_601 && idle.after == nil)
        #expect(idle.protein == 102 && idle.carbs == 180 && idle.fat == 54)
        #expect(abs(try #require(idle.fraction) - 599.0 / 2_200) < 1e-12)

        let typing = TypingSummary(targets: targets(), counted: counted, adding: toast)
        #expect(typing.reading == .left && typing.now == 1_601 && typing.after == 1_511)
        #expect(typing.protein == 82 && typing.carbs == 168 && typing.fat == 54, "each rounded once it's all added up")
        #expect(abs(try #require(typing.fraction) - 689.0 / 2_200) < 1e-12, "the ruler has what's typed on it")
    }

    /// Food with no calories is still food typed: the arrow is there, to the same number.
    @Test func addingNothingIsntAddingNoFood() {
        #expect(TypingSummary(targets: targets(), counted: counted, adding: .zero).after == 1_601)
    }

    @Test func caloriesGoBelowNothingAndMacrosDont() {
        let over = TypingSummary(targets: targets(), counted: counted, adding: Nutrients(kcal: 5_000, protein: 300, carbs: 500, fat: 200))
        #expect(over.now == 1_601 && over.after == -3_399 && over.fraction == 1)
        #expect(over.protein == 0 && over.carbs == 0 && over.fat == 0)
        let already = TypingSummary(targets: targets(), counted: Nutrients(kcal: 2_250, protein: 200, carbs: 0, fat: 0), adding: nil)
        #expect(already.now == -50 && already.protein == 0 && already.fraction == 1)
    }

    @Test func withNoCalorieTargetItsWhatsLogged() {
        for targets in [nil, targets(kcal: nil, carbs: nil, fat: nil)] {
            let line = TypingSummary(targets: targets, counted: counted, adding: toast)
            #expect(line.reading == .logged && line.now == 599 && line.after == 689 && line.fraction == nil)
            #expect(line.protein == (targets == nil ? nil : 82) && line.carbs == nil && line.fat == nil)
        }
    }

    @Test func aTargetOfNothingHasNoRuler() {
        let none = TypingSummary(targets: targets(kcal: 0), counted: counted, adding: toast)
        #expect(none.reading == .left && none.now == -599 && none.after == -689 && none.fraction == nil)
    }
}
