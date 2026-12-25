import BridgeSupport
import Testing

extension MacroCoreSuites {
    /// A number typed in a field of its own, read by the phone's marks.
    @Suite("Typed numbers")
    struct TypedNumberTests {
        private func read(_ text: String, _ mark: Character = ".") -> Double? { TypedNumber.amount(text, decimalMark: mark) }

        @Test func thePhonesOwnMarkIsTheDecimalMark() {
            #expect(read("1.5") == 1.5 && read("0.125") == 0.125 && read("1.000") == 1)
            #expect(read("1,5", ",") == 1.5 && read("0,125", ",") == 0.125 && read("1,000", ",") == 1)
            #expect(read("1٫5", "٫") == 1.5)
        }

        /// A phone's number keyboard often has only the one its language doesn't use.
        @Test func theOtherMarkGroupsThousandsOrIsTheDecimalMark() {
            #expect(read("1,000") == 1_000 && read("12,345") == 12_345 && read("1,234,567") == 1_234_567)
            #expect(read("1.000", ",") == 1_000 && read("1.234.567", ",") == 1_234_567)
            #expect(read("1,5") == 1.5 && read("1,50") == 1.5 && read("1,0000") == 1)
            #expect(read("1.5", ",") == 1.5 && read("0.125", ",") == 0.125 && read("0,125") == 0.125)
            #expect(read("1234,567") == 1_234.567 && read(",125") == 0.125, "not how thousands are written")
            #expect(read("1,000", "٫") == 1_000 && read("1.000", "٫") == 1_000)
        }

        /// Nobody groups thousands by it, whichever mark the phone has: an Arabic phone set to these digits has a point for its own.
        @Test func theArabicDecimalMarkIsOneOnEveryPhone() {
            #expect(read("1٫000") == 1 && read("2٫125") == 2.125 && read("٢٫١٢٥", ",") == 2.125)
            #expect(read("1,000٫5") == 1_000.5 && read("1.000٫5", ",") == 1_000.5 && read("1,000٫500", "٫") == 1_000.5)
            #expect(read("1٫000,5") == nil && read("1٫000٫000") == nil && read("1,5٫5") == nil)
        }

        /// As a Japanese keyboard writes them, beside its digits.
        @Test func fullWidthMarksAreTheMarksTheyLookLike() {
            #expect(read("１，０００") == 1_000 && read("１．０００") == 1 && read("１，２３４．５") == 1_234.5)
            #expect(read("１．０００", ",") == 1_000 && read("１，０００", ",") == 1 && read("１，５") == 1.5)
        }

        @Test func bothTogether() {
            #expect(read("1,234.5") == 1_234.5 && read("1.234,5", ",") == 1_234.5 && read("1,000.") == 1_000)
            #expect(read("1.234,5") == nil && read("1,234,5") == nil && read("12,34,567") == nil && read("1.234.5") == nil)
        }

        @Test func spacesBetweenGroupsGo() {
            #expect(read("1 000", ",") == 1_000 && read("1\u{A0}234\u{202F}567,5", ",") == 1_234_567.5 && read(" 80 ") == 80)
            #expect(read("1 000.5", ",") == 1_000.5)
            #expect(read("1 5") == nil && read("1  000") == nil && read("0 500") == nil && read("1000 000") == nil && read("1. 5") == nil)
        }

        /// It's never a decimal mark, so what isn't thousands is no number.
        @Test func theArabicThousandsMarkGoesAsASpaceDoes() {
            #expect(read("1٬000") == 1_000 && read("١٬٠٠٠") == 1_000 && read("١٬٢٣٤٬٥٦٧٫٥") == 1_234_567.5 && read("1٬000.5") == 1_000.5)
            #expect(read("1٬5") == nil && read("0٬500") == nil && read("1٬00") == nil && read("٬5") == nil && read("5٬") == nil)
        }

        @Test func anythingElseIsNoNumber() {
            for text in ["", " ", ".", ",", "-5", "1e2", "80kg", "1½", "1 1/2", "lots", "1.2.3", "1'000"] { #expect(read(text) == nil, "\(text)") }
            #expect(read("١٫٥") == 1.5 && read("１２") == 12)
        }
    }
}
