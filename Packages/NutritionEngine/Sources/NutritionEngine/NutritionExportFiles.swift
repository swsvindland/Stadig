import Foundation
import SystemCore
import SystemRecords

/// One of the export's files, ready to be written.
public struct NutritionExportFile: Sendable {
    /// "diary.csv".
    public var name: String
    public var data: Data
}

extension NutritionExport {
    /// What a backup made on a day is called. People keep these files, so the name is the same whichever phone wrote it.
    public static func backupName(on day: Day) -> String { "Stadig Macro \(day.iso).macrobackup" }

    /// The folder a day's CSV files go in.
    public static func folderName(on day: Day) -> String { "Stadig Macro Export \(day.iso)" }

    /// A CSV file for each table, in the tables' order.
    public static func files(_ tables: [NutritionExportTable]) -> [NutritionExportFile] {
        tables.map { table in
            var csv = CSVTable(header: table.header)
            for row in table.rows { csv.append(row) }
            return NutritionExportFile(name: "\(table.name).csv", data: csv.data)
        }
    }
}
