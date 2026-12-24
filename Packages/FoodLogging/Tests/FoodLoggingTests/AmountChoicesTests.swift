import FoodDatabase
import FoodLogging
import Foundation
import Testing

/// Half to twice the usual amount, as the unit is measured.
@Suite("Amount choices")
struct AmountChoicesTests {
    @Test func eachIsRoundedForItsUnit() throws {
        let grams = try Foods.unit("g", of: Foods.banana)
        #expect(AmountChoices.quick(base: 118, unit: grams) == [59, 118, 177, 236])
        #expect(AmountChoices.label(59, unit: grams) == "59 g")
        let pounds = try Foods.unit("lb", of: Foods.banana)
        #expect(
            AmountChoices.quick(base: 0.4, unit: pounds).map { AmountChoices.label($0, unit: pounds) } == ["0.2 lb", "0.4 lb", "0.6 lb", "0.8 lb"])
        let medium = try Foods.unit("portion:0", of: Foods.banana)
        #expect(AmountChoices.quick(base: 1, unit: medium).map { AmountChoices.label($0, unit: medium) } == ["0.5", "1", "1.5", "2"])
    }

    @Test func noChoiceComesTwice() throws {
        let grams = try Foods.unit("g", of: Foods.banana)
        #expect(AmountChoices.quick(base: 1, unit: grams) == [1, 2])
        #expect(AmountChoices.quick(base: 0, unit: grams).isEmpty)
    }

    @Test func withoutAUnitTheyreMultiples() {
        #expect(AmountChoices.multipliers.map(AmountChoices.label(multiplier:)) == ["0.5×", "1×", "1.5×", "2×"])
    }
}
