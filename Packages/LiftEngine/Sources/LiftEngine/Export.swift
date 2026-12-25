import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords

/// A table for CSV export: your data, portable.
public struct ExportTable: Sendable {
    public var name: String
    public var header: [String]
    public var rows: [[String]]
}

/// One of the export's files, ready to be written.
public struct ExportFile: Sendable {
    /// "sets.csv".
    public var name: String
    public var data: Data
}

public enum Export {
    /// What a backup made on a day is called. People keep these files, so the name is the same whichever phone wrote it.
    public static func backupName(on day: Day) -> String { "Stadig Lift \(day.iso).liftbackup" }

    /// The folder a day's CSV files go in.
    public static func folderName(on day: Day) -> String { "Stadig Lift Export \(day.iso)" }

    /// A CSV file for each table, in the tables' order.
    public static func files(_ state: LiftState) -> [ExportFile] {
        tables(state).map { table in
            var csv = CSVTable(header: table.header)
            for row in table.rows { csv.append(row) }
            return ExportFile(name: "\(table.name).csv", data: csv.data)
        }
    }

    static func number(_ value: Double?) -> String {
        value.map { PlainNumber.text($0) } ?? ""
    }

    static func date(_ date: Date) -> String { date.ISO8601Format() }

    /// A styled set's bursts as their reps ("4+4+3"), its drops as load and reps ("35x8;25x7"), in kg
    /// like `load_kg`. Empty for a straight set, and for a styled one logged without its parts.
    static func parts(of set: LoggedSet) -> String {
        guard let style = set.style, let parts = set.parts else { return "" }
        switch style {
        case .restPause: return parts.map { String($0.reps) }.joined(separator: "+")
        case .dropSet: return parts.map { "\(number($0.loadKg))x\($0.reps)" }.joined(separator: ";")
        }
    }

    /// A cardio measure's unit as its numbers are stored, whatever the person sees them in.
    static func unit(of measure: CardioMeasure) -> String {
        switch measure.unit {
        case .level: "level"
        case .speed: "km/h"
        case .splitPace: "s/500m"
        case .pace: "s/km"
        case .skips: "skips/min"
        case .floors: "floors"
        case .metres, .distance: "m"
        case .rounds: "rounds"
        }
    }

    /// One row for every piece, with numbers or only its minutes. The units are there for what was asked, too.
    private static func cardio(_ log: ConditioningLog, in session: SessionRecord, catalog: ExerciseCatalog) -> [String] {
        let exercise = catalog.resolve(log.exerciseID)
        let spec = exercise.conditioning?.progression
        let units = log.numbers == nil && log.asked == nil ? nil : spec
        return [
            session.id.uuidString, date(session.start), log.exerciseID, exercise.name, String(log.minutes), number(log.numbers?.intensity),
            units.map { unit(of: $0.intensity) } ?? "", number(log.numbers?.amount), units.map { unit(of: $0.amount) } ?? "",
            spec?.setting == .incline ? number(log.setting) : "", spec?.setting == .easyInterval ? number(log.setting) : "",
            log.rating.map(CardioText.rating) ?? "", number(log.asked?.intensity), number(log.asked?.amount),
            log.numbers == nil ? "" : log.counts == false ? "no" : "yes", number(log.averageHeartRate),
        ]
    }

    /// One row for every set. The session's own columns are written out once for all of them.
    private static func sets(of session: SessionRecord, catalog: ExerciseCatalog) -> [[String]] {
        let id = session.id.uuidString
        let start = date(session.start)
        return session.exercises.flatMap { log in
            log.sets.enumerated().map { index, set in
                // The set's own exercise: a log saved before mid-exercise swaps were split holds two.
                [
                    id, start, session.title, set.exerciseID, catalog.resolve(set.exerciseID).name,
                    String(index + 1), set.kind.rawValue, number(set.loadKg), String(set.reps), set.targetReps.map(String.init) ?? "",
                    set.rating?.label ?? "", number(set.bodyweightKg), set.restBeforeSeconds.map(String.init) ?? "",
                    number(set.heartRatePeak), number(set.heartRateDrop60), set.seconds.map(String.init) ?? "",
                    set.style?.rawValue ?? "", parts(of: set),
                ]
            }
        }
    }

    public static func tables(_ state: LiftState) -> [ExportTable] {
        let catalog = state.catalog
        let sets = ExportTable(
            name: "sets",
            header: [
                "session_id", "session_start", "session", "exercise_id", "exercise", "set", "kind", "load_kg", "reps", "target_reps",
                "rating", "bodyweight_kg", "rest_before_s", "hr_peak", "hr_drop_60s", "seconds", "style", "parts",
            ],
            rows: state.sessions.sorted { $0.start < $1.start }.flatMap { Self.sets(of: $0, catalog: catalog) })
        let cardio = ExportTable(
            name: "cardio",
            header: [
                "session_id", "session_start", "exercise_id", "exercise", "minutes", "intensity", "intensity_unit", "amount", "amount_unit",
                "incline_pct", "easy_interval", "rating", "target_intensity", "target_amount", "counted", "avg_hr",
            ],
            rows: state.sessions.sorted { $0.start < $1.start }.flatMap { session in
                session.conditioning.map { Self.cardio($0, in: session, catalog: catalog) }
            })
        let sessions = ExportTable(
            name: "sessions",
            header: [
                "session_id", "start", "end", "title", "planned", "deload", "work_sets", "conditioning_min", "soreness", "joint_pain",
                "energy", "device", "avg_hr",
            ],
            rows: state.sessions.sorted { $0.start < $1.start }.map { s in
                [
                    s.id.uuidString, date(s.start), date(s.end), s.title, s.planned ? "yes" : "no", s.deload ? "yes" : "no",
                    String(s.workSetCount), String(s.conditioning.map(\.minutes).reduce(0, +)), s.feedback.map { String($0.soreness) } ?? "",
                    s.feedback?.jointPain.map(\.rawValue).joined(separator: ";") ?? "", s.feedback.map { String($0.energy) } ?? "", s.device,
                    number(s.averageHeartRate),
                ]
            })
        let activities = ExportTable(
            name: "outside-activities",
            header: [
                "id", "start", "type", "minutes", "intensity", "source", "avg_hr", "distance_m", "class", "sparring_rounds",
                "rounds_before_gassed", "note",
            ],
            rows: state.activities.sorted { $0.start < $1.start }.map { a in
                let source =
                    switch a.source {
                    case .health(_, let name): "Health (\(name))"
                    case .manual: "Manual"
                    case .declared: "Declared"
                    }
                return [
                    a.id.uuidString, date(a.start), a.type.label, String(a.minutes), String(a.intensity), source, number(a.averageHeartRate),
                    number(a.distanceMeters), a.martialArts?.classType.label ?? "", a.martialArts.map { String($0.sparringRounds) } ?? "",
                    a.martialArts?.roundsBeforeGassed.map(String.init) ?? "", a.note,
                ]
            })
        let measurements = ExportTable(
            name: "measurements",
            // arm_cm, thigh_cm and calf_cm are readings from before both sides were measured.
            header: [
                "day", "weight_kg", "body_fat_pct", "neck_cm", "shoulders_cm", "chest_cm", "waist_navel_cm", "waist_narrowest_cm",
                "hips_cm", "glutes_cm", "arm_left_cm", "arm_right_cm", "thigh_left_cm", "thigh_right_cm", "calf_left_cm", "calf_right_cm",
                "arm_cm", "thigh_cm", "calf_cm", "note",
            ],
            rows: state.measurements.sorted { $0.day < $1.day }.map { m in
                [
                    m.day.iso, number(m.weightKg), number(m.bodyFatPercent), number(m.neckCm), number(m.shouldersCm), number(m.chestCm),
                    number(m.waistCm), number(m.naturalWaistCm), number(m.hipsCm), number(m.glutesCm), number(m.armLeftCm), number(m.armRightCm),
                    number(m.thighLeftCm), number(m.thighRightCm), number(m.calfLeftCm), number(m.calfRightCm), number(m.armCm),
                    number(m.thighCm), number(m.calfCm), m.note,
                ]
            })
        let tests = ExportTable(
            name: "tests",
            header: ["day", "test", "value", "unit", "painful"],
            rows: state.mobilityResults.map {
                [$0.day.iso, $0.test.label, number($0.value), $0.test.unit, $0.painful ? "yes" : "no"]
            }
                + state.benchmarks.sorted { $0.day < $1.day }.map { b in
                    let unit =
                        switch b.benchmark.measure {
                        case .timeSeconds: "s"
                        case .distanceMeters: "m"
                        case .floors: "floors"
                        }
                    return [b.day.iso, b.benchmark.label, number(b.value), unit, ""]
                })
        return [sessions, sets, cardio, activities, measurements, tests]
    }
}
