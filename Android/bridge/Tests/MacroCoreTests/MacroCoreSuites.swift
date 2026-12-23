import Foundation
import MacroCore
import Testing

/// Every suite in this target nests under this one, which runs them one at a time in New York's zone. A few of the
/// engine's properties read the process's zone (`WeighIn.day`, the day a plan was made), so a test that wants another
/// sets it inside `preservingTZ`. `.serialized` orders tests only within the suite and the suites inside it, so
/// LiftCore's tests, which change TZ too, run in a process of their own (`Scripts/build.sh android-bridge-test`).
@Suite("MacroCore", .serialized, .inNewYork)
struct MacroCoreSuites {}

extension MacroCoreSuites {
    /// Runs `body` with TZ restored afterwards (unset if it was unset), and Foundation told, so no test leaves a zone
    /// behind.
    static func preservingTZ<Result>(_ body: () throws -> Result) rethrows -> Result {
        let saved = getenv("TZ").map { String(cString: $0) }
        defer { set(saved) }
        return try body()
    }

    /// Sets TZ (or unsets it) and tells Foundation, as Kotlin does on a phone.
    static func set(_ zone: String?) {
        if let zone { setenv("TZ", zone, 1) } else { unsetenv("TZ") }
        _ = systemZoneChanged()
    }
}

/// Sets the zone before the suite's first test, and puts back the one the process had after its last.
struct NewYorkZone: SuiteTrait, TestScoping {
    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        let saved = getenv("TZ").map { String(cString: $0) }
        MacroCoreSuites.set("America/New_York")
        defer { MacroCoreSuites.set(saved) }
        try await function()
    }
}

extension Trait where Self == NewYorkZone {
    static var inNewYork: Self { NewYorkZone() }
}
