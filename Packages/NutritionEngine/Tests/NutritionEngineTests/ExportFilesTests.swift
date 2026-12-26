import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The files Settings makes, named and written the same on both platforms.
@Suite("Export files")
struct ExportFilesTests {
    private let day = Day(year: 2026, month: 12, day: 25)
    private let noon = Date(timeIntervalSince1970: 1_798_200_000)

    @Test func theNamesAreTheDays() {
        #expect(NutritionExport.backupName(on: day) == "Stadig Macro 2026-12-25.macrobackup")
        #expect(NutritionExport.folderName(on: day) == "Stadig Macro Export 2026-12-25")
        #expect(NutritionExport.backupName(on: Day(year: 2027, month: 1, day: 2)) == "Stadig Macro 2027-01-02.macrobackup")
    }

    @Test func everyTableIsAFile() {
        let pill = Supplement(
            facts: SupplementFacts(
                id: "custom:1", name: "Vitamin D3", unit: "tablet", ingredients: [SupplementIngredient(name: "Vitamin D3", amount: 20, unit: "mcg")],
                source: .custom), updatedAt: noon)
        let dose = SupplementLog(supplement: pill, doseID: nil, date: noon, day: day, count: 1, updatedAt: noon)
        let glasses = [WaterLog(date: noon, day: day, ml: 350, updatedAt: noon), WaterLog(date: noon, day: day, ml: 500, updatedAt: noon)]
        let fast = FastRun(fast: Fast(start: noon, goalHours: 16, updatedAt: noon), end: nil)
        // The last three only when there's something in them.
        let few = NutritionExport.tables(entries: [], weighIns: [], checkIns: [], days: [], now: noon)
        #expect(NutritionExport.files(few).map(\.name) == ["diary.csv", "weight.csv", "targets.csv", "days.csv"])
        let tables = NutritionExport.tables(
            entries: [], weighIns: [WeighIn(date: noon, kg: 82.4, updatedAt: noon)], checkIns: [], days: [], supplements: [dose], water: glasses,
            fasts: [fast], now: noon)
        let files = NutritionExport.files(tables)
        #expect(files.map(\.name) == few.map { "\($0.name).csv" } + ["supplements.csv", "water.csv", "fasts.csv"])
        #expect(tables.map(\.rows.count) == [0, 1, 0, 0, 1, 2, 1])
        for (file, table) in zip(files, tables) {
            #expect(file.name == "\(table.name).csv")
            // A line for each row under the header, each ended.
            #expect(file.data.count { $0 == UInt8(ascii: "\n") } == table.rows.count + 1, "\(file.name)")
        }
    }

    @Test func aFileStartsWithTheMarkAndHasTheHeader() throws {
        let marks = [DayStatus(day: day, state: .complete, updatedAt: noon), DayStatus(day: day.adding(days: -1), state: .fasting, updatedAt: noon)]
        let files = NutritionExport.files(NutritionExport.tables(entries: [], weighIns: [], checkIns: [], days: marks, now: noon))
        for file in files { #expect(file.data.prefix(3) == Data([0xEF, 0xBB, 0xBF]), "\(file.name)") }
        let days = try #require(files.last)
        #expect(String(decoding: days.data.dropFirst(3), as: UTF8.self) == "day,status\r\n2026-12-24,fasting\r\n2026-12-25,complete\r\n")
    }
}
