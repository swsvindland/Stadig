import Foundation
import Testing

/// What the apps say is written with `Locale.current`, which is the person's on an iPhone. Swift on Android doesn't read the phone's yet, so
/// their numbers are written as in English there.
@Suite("The phone's locale")
struct PhoneLocaleTests {
    static var isKnownToSwift: Bool {
        #if canImport(Darwin)
        true
        #else
        false
        #endif
    }

    /// Fails with the first Swift that does read it. Then the bridge's locale is due another look, and `aStoredLabelHasAPointWhateverTheLocale`
    /// in the bridge's `MacroAmountTests` can run off Apple's platforms too.
    @Test(.enabled(if: !PhoneLocaleTests.isKnownToSwift, "Locale.current is the person's here"))
    func offApplesPlatformsItsNobodysOwn() {
        #expect(Locale.current.identifier == "en_001")
    }
}
