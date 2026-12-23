import Foundation
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    @Suite("System zone")
    struct MacroSystemZoneTests {
        @Test("A new TZ reaches Foundation after systemZoneChanged, and the suite's own zone comes back")
        func systemZoneChangedRereadsTZ() {
            #expect(TimeZone.current.identifier == "America/New_York")
            MacroCoreSuites.preservingTZ {
                setenv("TZ", "Asia/Tokyo", 1)
                #expect(systemZoneChanged() == "Asia/Tokyo")
                #expect(TimeZone.current.identifier == "Asia/Tokyo")
            }
            #expect(TimeZone.current.identifier == "America/New_York")
        }
    }
}
