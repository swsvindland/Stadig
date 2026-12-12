import SystemCore
import Testing

@testable import SystemRecords

/// Both apps store these two, and a change to either strands rows already written.
@Suite("Profile records")
struct ProfileRecordsTests {
    @Test func kindsAndVersionsNeverChange() {
        #expect(LifeModeRecord.kind == "life-mode" && LifeModeRecord.schemaVersion == 2)
        #expect(ProfileRecord.kind == "profile" && ProfileRecord.schemaVersion == 1)
    }
}
