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
        #expect(AmountChoices.multipliers.map { AmountChoices.label(multiplier: $0) } == ["0.5×", "1×", "1.5×", "2×"])
    }

    /// iOS writes them in the phone's locale. A caller whose screens do that themselves asks for a point, and for the unit apart.
    @Test func theyreWrittenInTheLocaleAsked() throws {
        let norwegian = Locale(identifier: "nb_NO")
        let plain = Locale(identifier: "en_US_POSIX")
        let medium = try Foods.unit("portion:0", of: Foods.banana)
        #expect(AmountChoices.label(1.5, unit: medium, locale: norwegian) == "1,5")
        #expect(AmountChoices.label(multiplier: 0.5, locale: norwegian) == "0,5×")
        #expect(AmountChoices.label(multiplier: 0.5, locale: plain) == "0.5×")

        let kcal = try Foods.unit("kcal", of: Foods.banana)
        #expect(AmountChoices.label(1_200, unit: kcal, locale: Locale(identifier: "en_US")) == "1,200")
        let words = [
            AmountChoices.words(1_200, unit: kcal, locale: plain), AmountChoices.words(1.5, unit: medium, locale: plain),
            AmountChoices.words(0.5, unit: try Foods.unit("lb", of: Foods.banana), locale: plain),
        ]
        #expect(words.map(\.number) == ["1200", "1.5", "0.5"])
        #expect(words.map(\.unit) == [nil, nil, "lb"])
        let cup = PortionUnit(id: "cup", label: "cup", kind: .volume, amount: 240)
        let cups = AmountChoices.words(1.5, unit: cup, locale: plain)
        #expect(cups.number == "1½" && cups.unit == "cups" && AmountChoices.label(1.5, unit: cup) == "1½ cups")
    }
}
