import SystemCore
import Testing

@testable import LiftEngine

@Suite("How a load reads")
struct LoadReadingTests {
    @Test("A load reads by how the exercise is loaded")
    func readsByBasis() {
        #expect(LoadReading(kg: 82.5, unit: .kg) == .external(82.5))
        #expect(LoadReading(kg: nil, unit: .kg) == .pickWeight)
        #expect(LoadReading(kg: nil, unit: .kg, basis: .none) == .pickWeight)
        #expect(LoadReading(kg: 0, unit: .kg, basis: .bodyweightPlus) == .bodyweight)
        #expect(LoadReading(kg: 10, unit: .kg, basis: .bodyweightPlus) == .added(10))
        #expect(LoadReading(kg: 20, unit: .kg, basis: .assisted) == .assisted(20))
        #expect(LoadReading(kg: 0, unit: .kg, basis: .assisted) == .bodyweight)
        #expect(LoadReading(kg: -5, unit: .kg, basis: .assisted) == .bodyweight)
        #expect(LoadReading(kg: 12, unit: .kg, basis: .perHand) == .perHand(12))
        // No words for it, but the Watch's big number still shows what was set.
        #expect(LoadReading(kg: 40, unit: .kg, basis: .none) == .unloaded(40))
    }

    @Test("The amount is in the gym's unit")
    func amountIsInTheUnit() {
        #expect(abs((LoadReading(kg: 100, unit: .lb).amount ?? 0) - 220.46226) < 0.0001)
        #expect(LoadReading(kg: 40, unit: .kg, basis: .none).amount == 40)
    }

    @Test("Words alone have no amount")
    func wordsHaveNoAmount() {
        #expect(LoadReading.pickWeight.amount == nil)
        #expect(LoadReading.bodyweight.amount == nil)
    }

    /// Whatever weight its set carries, or none: the basis comes before the weight, where `LoadReading` reads a missing weight first.
    @Test func aSetOfAnUnloadedExerciseShowsNoLoad() {
        #expect(!LoadBasis.none.showsLoad)
        for basis in [LoadBasis.external, .perHand, .bodyweightPlus, .assisted] { #expect(basis.showsLoad, "\(basis)") }
        #expect(LoadReading.shown(kg: 40, unit: .kg, basis: .none) == nil)
        #expect(LoadReading.shown(kg: nil, unit: .kg, basis: .none) == nil)
        #expect(LoadReading.shown(kg: nil, unit: .kg, basis: .external) == .pickWeight)
        #expect(LoadReading.shown(kg: 0, unit: .kg, basis: .bodyweightPlus) == .bodyweight)
        #expect(LoadReading.shown(kg: 12, unit: .kg, basis: .perHand) == .perHand(12))
        #expect(LoadReading.shown(kg: 20, unit: .lb, basis: .external) == LoadReading(kg: 20, unit: .lb, basis: .external))
    }
}
