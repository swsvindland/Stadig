import BridgeSupport
import Testing

extension LiftCoreSuites {
    /// What a person typed as a number (`TypedNumber`), where a mark can be a decimal's or keep the thousands apart.
    @Suite("Typed numbers") struct TypedNumberTests {
        /// A phone's keypad has a comma, and the app itself writes 5400 as "5,400", or as "5.400" where that's the custom.
        @Test(arguments: ["5,400", "5.400", "٥٫٤٠٠", "5400", "5400,0"]) func aMarkBeforeThreeDigitsKeepsTheThousandsApart(_ text: String) {
            #expect(TypedNumber.thousands(text) == 5400)
        }

        @Test func theThousandsAreOneToThreeDigits() {
            #expect(TypedNumber.thousands("12,500") == 12_500 && TypedNumber.thousands("120.000") == 120_000)
            #expect(TypedNumber.thousands("1234,567") == 1234.567)
        }

        /// With any other number of digits after it the mark is a decimal's, and so is one with nothing before it.
        @Test func everyOtherNumberReadsAsADecimal() {
            for text in ["5400.125", "5400,5", "82,5", "5,40", "5,4000", ",400", "80,", ".5", "80", "0"] {
                #expect(TypedNumber.thousands(text) != nil && TypedNumber.thousands(text) == TypedNumber.decimal(text), "\(text)")
            }
            #expect(TypedNumber.thousands("5400.125") == 5400.125 && TypedNumber.thousands("82,5") == 82.5)
        }

        @Test func whatIsntANumberIsRefused() {
            for text in ["1,250,000", "5,400.5", "5 400", "5,40x", "x,400", "-5,400", "5,400 m", ",", ""] {
                #expect(TypedNumber.thousands(text) == nil, "\(text)")
            }
        }

        /// A weight can be to the gram: only who knows it's reading thousands asks for them.
        @Test func aDecimalKeepsItsThreeDigits() {
            #expect(TypedNumber.decimal("1.250") == 1.25 && TypedNumber.decimal("5,400") == 5.4)
        }
    }
}
