import Testing

@testable import SystemCore

#if canImport(os)
import os
#endif

@Suite("StadigLogger")
struct StadigLoggerTests {
    // The #if is inside the body, never around the test: Android compares its test count with the host's.
    @Test func privacyFollowsOS() {
        #if canImport(os)
        let logger = StadigLogger(subsystem: "test", category: "test")
        logger.info("built \(1, privacy: .public)")
        #else
        let message: StadigLogMessage = "\(42) \("secret") \("shown", privacy: .public)"
        #expect(message.text == "42 <private> shown")
        #endif
    }
}
