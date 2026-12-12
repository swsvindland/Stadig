import Foundation
import LiftCore
import Testing

/// Every suite in this target nests under this one. `.serialized` orders tests only within the suite (and the
/// suites inside it), and SystemZoneTests and LiftStoreTests change the process's TZ while they run, which races
/// another suite's getenv on glibc: one parent keeps them all out of each other's way.
@Suite("LiftCore", .serialized)
struct LiftCoreSuites {}

extension LiftCoreSuites {
    /// Runs `body` with TZ restored afterwards (unset if it was unset), and Foundation told, so no test leaves a zone
    /// behind.
    static func preservingTZ<Result>(_ body: () throws -> Result) rethrows -> Result {
        let saved = getenv("TZ").map { String(cString: $0) }
        defer {
            if let saved { setenv("TZ", saved, 1) } else { unsetenv("TZ") }
            _ = systemZoneChanged()
        }
        return try body()
    }
}
