import SystemCore
import Testing

@Suite("Whole numbers")
struct WholeNumberTests {
    @Test func theyreRoundedAsAPersonReadsThem() {
        #expect([164.5, 164.4, -0.4, -2.5, 0].map { Int(whole: $0) } == [165, 164, 0, -3, 0])
    }

    /// A phone's `Int` can be 32 bits wide, and a conversion past it ends the app.
    @Test func whatNoPhoneHoldsIsTheMostOneDoes() {
        #expect(Int(whole: 3e9) == 2_147_483_647 && Int(whole: -3e9) == -2_147_483_648)
        #expect(Int(whole: .infinity) == 2_147_483_647 && Int(whole: -.greatestFiniteMagnitude) == -2_147_483_648)
        #expect(Int(whole: 2_147_483_646.6) == 2_147_483_647 && Int(whole: 2_147_483_647.4) == 2_147_483_647)
        #expect(Int(whole: .nan) == 0)
    }
}
