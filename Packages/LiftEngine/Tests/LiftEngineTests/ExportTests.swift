import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("Exporting cardio")
struct ExportTests {
    func cardio(_ logs: [ConditioningLog]) throws -> (table: ExportTable, session: SessionRecord) {
        let session = SessionRecord(start: DockSupport.start, end: DockSupport.at(3600), title: "Upper A", conditioning: logs)
        let state = LiftState(
            profile: Fixture.profile(), settings: LiftSettings(), gym: DockSupport.gym, catalog: Fixture.catalog, sessions: [session])
        let tables = Export.tables(state)
        #expect(tables.map(\.name) == ["sessions", "sets", "cardio", "outside-activities", "measurements", "tests"])
        return (try #require(tables.first { $0.name == "cardio" }), session)
    }

    @Test func theExportHasTheNumbers() throws {
        let climb = ConditioningLog(
            exerciseID: "stairmaster-zone-2", minutes: 15, averageHeartRate: 131.4, zone: 2, numbers: CardioNumbers(intensity: 8, amount: 110),
            rating: .red, seconds: 871, asked: CardioNumbers(intensity: 8, amount: 120), counts: true)
        let before = ConditioningLog(exerciseID: "bike-zone-2", minutes: 20, zone: 2)
        let (table, session) = try cardio([climb, before])
        #expect(
            table.header == [
                "session_id", "session_start", "exercise_id", "exercise", "minutes", "intensity", "intensity_unit", "amount", "amount_unit",
                "incline_pct", "easy_interval", "rating", "target_intensity", "target_amount", "counted", "avg_hr",
            ])
        let start = Export.date(session.start)
        #expect(
            table.rows == [
                [
                    session.id.uuidString, start, "stairmaster-zone-2", "StairMaster", "15", "8", "level", "110", "floors", "", "", "Didn't finish",
                    "8", "120", "yes", "131.4",
                ],
                [session.id.uuidString, start, "bike-zone-2", "Bike", "20", "", "", "", "", "", "", "", "", "", "", ""],
            ])
    }

    @Test func eachUnitIsTheOneStored() throws {
        func log(_ id: String, _ intensity: Double, _ amount: Double, setting: Double? = nil, counts: Bool? = true) -> ConditioningLog {
            ConditioningLog(
                exerciseID: id, minutes: 15, zone: 2, numbers: CardioNumbers(intensity: intensity, amount: amount), setting: setting,
                counts: counts)
        }
        let (table, _) = try cardio([
            log("treadmill-incline-walk", 5.5, 1200, setting: 7.5, counts: false), log("rower-zone-2", 150, 2500),
            log("outdoor-run", 350, 3000, counts: nil), log("jump-rope-intervals", 120, 8), log("stairmaster-intervals", 11, 5, setting: 4),
        ])
        func column(_ name: String) throws -> [String] {
            let index = try #require(table.header.firstIndex(of: name))
            return table.rows.map { $0[index] }
        }
        #expect(try column("intensity") == ["5.5", "150", "350", "120", "11"])
        #expect(try column("intensity_unit") == ["km/h", "s/500m", "s/km", "skips/min", "level"])
        #expect(try column("amount_unit") == ["m", "m", "m", "rounds", "rounds"])
        #expect(try column("incline_pct") == ["7.5", "", "", "", ""] && column("easy_interval") == ["", "", "", "", "4"])
        #expect(try column("counted") == ["no", "yes", "yes", "yes", "yes"])
    }
}
