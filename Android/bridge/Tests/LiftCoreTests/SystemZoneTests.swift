import Foundation
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// These change the process's TZ, so they run one at a time and put it back.
    @Suite("System zone")
    struct SystemZoneTests {
        /// Runs `body` with TZ restored afterwards (unset if it was unset), and Foundation told, so no test leaves a zone behind.
        private func preservingTZ(_ body: () -> Void) {
            let saved = getenv("TZ").map { String(cString: $0) }
            defer {
                if let saved { setenv("TZ", saved, 1) } else { unsetenv("TZ") }
                _ = systemZoneChanged()
            }
            body()
        }

        /// 2026-06-09 20:00 UTC: already the 10th in Tokyo, still the 9th in Los Angeles.
        private let instant = Date(timeIntervalSince1970: 1_781_035_200)

        @Test("A new TZ reaches Foundation's zone and calendar after systemZoneChanged")
        func systemZoneChangedRereadsTZ() {
            preservingTZ {
                setenv("TZ", "Asia/Tokyo", 1)
                #expect(systemZoneChanged() == "Asia/Tokyo")
                #expect(TimeZone.current.identifier == "Asia/Tokyo")
                #expect(Day(instant) == Day(year: 2026, month: 6, day: 10))
                #expect(Day(instant, dayStartsAt: 0) == Day(year: 2026, month: 6, day: 10))

                setenv("TZ", "America/Los_Angeles", 1)
                #expect(systemZoneChanged() == "America/Los_Angeles")
                #expect(TimeZone.current.identifier == "America/Los_Angeles")
                #expect(Day(instant) == Day(year: 2026, month: 6, day: 9))
                #expect(Day(instant, dayStartsAt: 0) == Day(year: 2026, month: 6, day: 9))
            }
        }

        @Test("A zone Foundation doesn't know doesn't crash it")
        func anUnknownZoneDoesNotCrash() {
            preservingTZ {
                setenv("TZ", "Not/AZone", 1)
                // Foundation falls back, differently on each platform, so no particular value is asserted.
                #expect(systemZoneChanged() != "Not/AZone")
            }
        }
    }
}
