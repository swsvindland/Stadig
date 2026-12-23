import Foundation
import SystemCore
import Testing

@testable import SystemStore

/// Stadig Lift's summary carries mobility results, and a copy of either app from before the tests
/// with no tape measure can't read the new ones: the file is at schema 2 from then on.
@Suite("Shared mobility results")
struct MobilitySharingTests {
    let day = Day(year: 2026, month: 12, day: 1)

    func container() -> SharedContainer {
        let directory = FileManager.default.temporaryDirectory.appending(path: "mobility-\(UUID().uuidString)", directoryHint: .isDirectory)
        return SharedContainer(directory: directory)
    }

    /// The key as a copy from before has it.
    func before(_ app: AppID) -> SharedKey<AppSummary> {
        SharedKey(path: SharedKey<AppSummary>.summary(app).path, schemaVersion: 1)
    }

    @Test("a summary from before the new tests still reads, its centimetre results with it")
    func aVersionOneSummaryStillReads() throws {
        let shared = container()
        let old = AppSummary(
            app: .liftTrack, updated: day.date(timeZone: .gmt),
            stats: [StatReading(stat: .agility, score: 61, label: "Limiter: Ankles", trend: .onPace, updated: day.date(timeZone: .gmt))],
            mobility: [MobilityResult(test: .kneeToWall, day: day, value: 9), MobilityResult(test: .sitAndReach, day: day, value: -4)])
        try shared.write(old, to: before(.liftTrack), by: .liftTrack)
        #expect(shared.read(.summary(.liftTrack)) == old)
        #expect(shared.envelope(.summary(.liftTrack))?.schemaVersion == 2)
        // The same summary again: the file is at the old version, so it's rewritten at the new one.
        #expect(try shared.writeIfChanged(old, to: .summary(.liftTrack), by: .liftTrack, stamp: \.updated))
        #expect(shared.read(before(.liftTrack)) == nil)
    }

    @Test("a copy from before leaves a summary with new results alone")
    func anOlderCopyNeitherReadsNorOverwritesIt() throws {
        let shared = container()
        let new = AppSummary(
            app: .liftTrack, updated: day.date(timeZone: .gmt), mobility: MobilityTest.current.map { MobilityResult(test: $0, day: day, value: 2) })
        try shared.write(new, to: .summary(.liftTrack), by: .liftTrack)
        #expect(shared.read(.summary(.liftTrack)) == new)
        #expect(shared.read(before(.liftTrack)) == nil)
        #expect(throws: SystemStoreError.self) { try shared.write(AppSummary(app: .liftTrack), to: before(.liftTrack), by: .liftTrack) }
    }

    @Test("Stadig Macro's summary has no mobility, so a Stadig Lift from before still reads it")
    func macrosSummaryStaysReadable() throws {
        let shared = container()
        let summary = AppSummary(
            app: .macroTrack, updated: day.date(timeZone: .gmt),
            stats: [StatReading(stat: .vitality, score: 70, label: "Steady", trend: .onPace, updated: day.date(timeZone: .gmt))])
        try shared.write(summary, to: .summary(.macroTrack), by: .macroTrack)
        #expect(shared.read(before(.macroTrack)) == summary)
    }
}
