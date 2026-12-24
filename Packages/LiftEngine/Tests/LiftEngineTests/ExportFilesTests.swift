import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What an export's files are called and what's in them, the same on every phone. The app's own tests hold every table's bytes
/// (`csvFilesKeepTheirBytes`).
@Suite("Export files")
struct ExportFilesTests {
    private let day = Day(year: 2026, month: 12, day: 16)

    private func state(sessions: [SessionRecord] = [], benchmarks: [BenchmarkResult] = []) -> LiftState {
        LiftState(
            profile: Fixture.profile(), settings: LiftSettings(), gym: DockSupport.gym, catalog: Fixture.catalog, sessions: sessions,
            benchmarks: benchmarks)
    }

    @Test func theNamesAreTheDays() {
        #expect(Export.backupName(on: day) == "Stadig Lift 2026-12-16.liftbackup")
        #expect(Export.folderName(on: day) == "Stadig Lift Export 2026-12-16")
        #expect(Export.backupName(on: Day(year: 2027, month: 1, day: 2)) == "Stadig Lift 2027-01-02.liftbackup")
    }

    @Test func everyTableIsAFile() {
        let session = SessionRecord(start: DockSupport.start, end: DockSupport.at(3600), title: "Upper A")
        let state = state(sessions: [session, session])
        let files = Export.files(state)
        #expect(files.map(\.name) == ["sessions.csv", "sets.csv", "cardio.csv", "outside-activities.csv", "measurements.csv", "tests.csv"])
        for (file, table) in zip(files, Export.tables(state)) {
            #expect(file.name == "\(table.name).csv")
            // A line for each row under the header, each ended.
            #expect(file.data.count { $0 == UInt8(ascii: "\n") } == table.rows.count + 1, "\(file.name)")
        }
        #expect(Export.tables(state).map(\.rows.count) == [2, 0, 0, 0, 0, 0])
    }

    @Test func aFileStartsWithTheMarkAndHasTheHeader() throws {
        for file in Export.files(state()) {
            #expect(file.data.prefix(3) == Data([0xEF, 0xBB, 0xBF]), "\(file.name)")
        }
        let row = BenchmarkResult(benchmark: .row2k, day: day, value: 462.5)
        let tests = try #require(Export.files(state(benchmarks: [row])).last)
        #expect(
            String(decoding: tests.data.dropFirst(3), as: UTF8.self) == "day,test,value,unit,painful\r\n2026-12-16,2 km row,462.5,s,\r\n")
    }
}
