import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Stadig Lift's records through the bridge: a finished session saved in a SQLite file and read back as the
    /// history screen, on the day it was done wherever the phone is now, and the two ways opening the file fails, as
    /// Kotlin receives them. LiftStoreDeviceTest does the same on Android, in the app's own process.
    @Suite("Lift store")
    struct LiftStoreTests {
        /// 2026-06-09 20:00 UTC: already the 10th in Tokyo, still the 9th in Los Angeles.
        static let tokyoStart: Int64 = 1_781_035_200_000

        /// `body` with a file path in a folder of its own, removed afterwards with whatever SQLite left beside it.
        private func withDatabase<Result>(_ body: (String) throws -> Result) throws -> Result {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("LiftStoreTests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            return try body(folder.appendingPathComponent("lift.sqlite").path)
        }

        /// The JSON the bridge hands Kotlin, read back as Kotlin reads it.
        private func decode(_ json: String) throws -> HistoryScreen {
            try JSONDecoder().decode(HistoryScreen.self, from: Data(json.utf8))
        }

        @Test func aFinishedSessionIsKept() throws {
            try withDatabase { path in
                let store = try LiftStore(path: path)
                #expect(try decode(store.historyJSON()) == HistoryScreen(sessions: []))

                let session = try SampleSession(startMillis: SampleSessionTests.start, timeZoneID: SampleSessionTests.zone)
                let last = try #require(try SampleSessionTests.run(session, rating: "green").last)
                #expect(last.isComplete)
                let finished = try session.finish(into: store, nowMillis: SampleSessionTests.start + 3_600_000)
                let history = try decode(finished)
                #expect(history.sessions.count == 1)
                let row = try #require(history.sessions.first)
                #expect(row.title == last.title)
                #expect(UUID(uuidString: row.id) != nil)
                // 21:53 in Oslo.
                #expect(row.day == "2025-12-10")
                // The sets LiftEngine keeps in the record: the three lifts' two warm-ups and three work sets each. The
                // twelve cardio and mobility sets the screen also walks through (its total of 27) are kept as
                // conditioning and mobility, not as sets.
                #expect(row.sets == 15)
                #expect(row.sets < last.total)

                // A store opened afresh on the same file reads it back byte for byte.
                #expect(try LiftStore(path: path).historyJSON() == finished)
                // Finishing again saves over the same record: one session, not two.
                #expect(try decode(session.finish(into: store, nowMillis: SampleSessionTests.start + 3_700_000)).sessions.count == 1)
            }
        }

        @Test func aSessionKeepsTheDayItWasDoneOn() throws {
            try LiftCoreSuites.preservingTZ {
                // The phone is in Los Angeles throughout, where the session's start is still the 9th.
                setenv("TZ", "America/Los_Angeles", 1)
                #expect(systemZoneChanged() == "America/Los_Angeles")
                #expect(Day(Date(timeIntervalSince1970: TimeInterval(Self.tokyoStart / 1000))) == Day(year: 2026, month: 6, day: 9))

                try withDatabase { path in
                    let session = try SampleSession(startMillis: Self.tokyoStart, timeZoneID: "Asia/Tokyo")
                    _ = try SampleSessionTests.run(session, rating: "green", start: Self.tokyoStart)
                    let finished = try decode(session.finish(into: LiftStore(path: path), nowMillis: Self.tokyoStart + 3_600_000))
                    #expect(finished.sessions.map(\.day) == ["2026-06-10"])
                    #expect(try decode(LiftStore(path: path).historyJSON()).sessions.map(\.day) == ["2026-06-10"])
                }
            }
        }

        @Test func aNewerFileIsNewerData() throws {
            try withDatabase { path in
                // What a newer Stadig Lift would leave: a file at a version this one doesn't know.
                let newer = try SQLiteConnection(path: path)
                try newer.exec("PRAGMA user_version = 2")
                newer.close()
                #expect(throws: LiftCoreError.newerData) { try LiftStore(path: path) }
            }
        }

        @Test func anUnopenablePathIsStorage() {
            let error = #expect(throws: LiftCoreError.self) { try LiftStore(path: "/nonexistent/dir/lift.sqlite") }
            guard case .storage(let message) = error else {
                Issue.record("Expected .storage, got \(String(describing: error))")
                return
            }
            #expect(!message.isEmpty)
        }

        @Test func theNewestSessionComesFirst() {
            // Monday 8 and Wednesday 10 December 2025, at 09:00 in Oslo, each an hour long.
            func session(_ start: TimeInterval, _ title: String) -> SessionRecord {
                let start = Date(timeIntervalSince1970: start)
                let end = start.addingTimeInterval(3600)
                return SessionRecord(start: start, end: end, title: title, timeZoneID: "Europe/Oslo", updatedAt: end)
            }
            let monday = session(1_765_180_800, "Lower A")
            let wednesday = session(1_765_353_600, "Upper A")
            #expect(HistoryScreen([monday, wednesday]).sessions.map(\.title) == ["Upper A", "Lower A"])
            #expect(HistoryScreen([wednesday, monday]).sessions.map(\.title) == ["Upper A", "Lower A"])
        }
    }
}
