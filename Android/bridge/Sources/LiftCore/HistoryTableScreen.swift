import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// History as a wide window has it, a table that sorts by any column with what's picked beside it, and several records deleted at once, as
// Kotlin receives and sends them: `BridgeJSON` of these values, mirrored field for field by `:lift:shared`'s `HistoryTableContract.kt`.
// Internal, so jextract makes no Java for them; `history-table.json` and the rest in `Android/bridge/Contract` hold the two sides to one
// shape (ContractTests says how to change it).
//
// The rows, their order and what a search finds are LiftEngine's (`HistoryRow`), as iOS's table has them.

/// What the table is asked for.
struct HistoryTableRequest: Codable, Equatable {
    /// What's typed in the search field, as it's typed.
    var query: String
    /// A `HistoryRow.Column` raw value: "date", "name", "minutes", "sets", "top" or "source".
    var column: String
    var descending: Bool
    /// How many rows to send, 1 to 5000: a table that grows asks for the whole of it each time, as `historyJSON` says.
    var limit: Int
}

/// The table's rows, found and sorted over the whole history: the first of them in any order are the right ones.
struct HistoryTableScreen: Codable, Equatable {
    /// How many there are, found or not.
    var sessions: Int
    var activities: Int
    var rows: [HistoryTableRowView]
    /// How many the search found, sent or not.
    var matches: Int
    /// Whether there are more of them than those sent.
    var more: Bool
}

struct HistoryTableRowView: Codable, Equatable {
    var row: HistoryRowView
    /// A session's heaviest work, by estimated one-rep max. Nil for one without any, and for an activity, which has its effort.
    var top: TopSetView?
    /// "iPhone", "Health · Trail Log", "Logged by hand" or "Declared".
    var recordedOn: String
}

struct TopSetView: Codable, Equatable {
    /// The exercise's name.
    var exercise: String
    var line: SetLineView
}

/// An outside activity in full.
struct ActivityDetailScreen: Codable, Equatable {
    /// False when there's no such activity any more. The rest then says nothing: no words, noughts and nothing by hand.
    var found: Bool
    var id: String
    /// What it's called, "Climbing".
    var label: String
    /// `ActivityType`'s raw value, for its mark.
    var mark: String
    /// As a history row's.
    var startMillis: Int64
    var minutes: Int
    /// 1 to 10.
    var effort: Int
    /// Whole beats a minute, when something measured them.
    var averageBpm: Int?
    var distance: DistanceView?
    /// "health", from the app `sourceName` by way of a health store; "manual", logged by hand; or "declared", one of the person's regular ones.
    var source: String
    var sourceName: String?
    var note: String
    var martial: MartialView?
}

/// How far, as it's shown.
struct DistanceView: Codable, Equatable {
    /// To two decimals.
    var amount: Double
    /// "km", which iOS says to everyone here.
    var unit: String
}

/// A martial arts class.
struct MartialView: Codable, Equatable {
    /// What the class is called, "Open mat".
    var classType: String
    var rounds: Int
    /// The rounds before feeling gassed. Nil when they never did.
    var gassedAfter: Int?
}

/// Deletes several records at once, or puts them back.
struct RecordBatchRequest: Codable, Equatable {
    /// "delete" or "undo".
    var action: String
    /// 1 to 5000 sessions and activities: the same ones when it's asked again, and for the Undo.
    var items: [RecordItem]
    /// Made for the delete, a UUID. Its Undo names it.
    var batchID: String
}

struct RecordItem: Codable, Equatable {
    /// "session" or "activity".
    var kind: String
    var id: String
}

// MARK: - From the records

extension HistoryTableRowView {
    /// `entry` is the record `row` is of.
    init(
        _ row: HistoryRow, _ entry: HistoryFacts.Entry, unit: WeightUnit, catalog: ExerciseCatalog, zone: TimeZone
    ) throws(LiftCoreError) {
        var top: TopSetView?
        if let set = row.topSet?.set {
            let exercise = catalog.resolve(set.exerciseID)
            let line = try SetLineView(SetLineFacts.logged(set, exercise: exercise, unit: unit), plus: false, unit: unit)
            top = TopSetView(exercise: exercise.name, line: line)
        }
        self.init(row: HistoryRowView(entry, zone: zone), top: top, recordedOn: row.source)
    }
}

extension ActivityDetailScreen {
    /// The answer for an activity that isn't there.
    static func gone(_ id: UUID) -> ActivityDetailScreen {
        ActivityDetailScreen(
            found: false, id: id.uuidString, label: "", mark: "", startMillis: 0, minutes: 0, effort: 0, averageBpm: nil, distance: nil,
            source: "manual", sourceName: nil, note: "", martial: nil)
    }

    init(_ log: ActivityLog) {
        let (source, name): (String, String?) =
            switch log.source {
            case .health(_, let name): ("health", name)
            case .manual: ("manual", nil)
            case .declared: ("declared", nil)
            }
        self.init(
            found: true, id: log.id.uuidString, label: log.type.label, mark: log.type.rawValue, startMillis: log.start.wholeMilliseconds,
            minutes: log.minutes, effort: log.intensity, averageBpm: log.averageHeartRate.map { Int(whole: $0.rounded(.towardZero)) },
            distance: log.distanceMeters.flatMap(DistanceView.init), source: source, sourceName: name, note: log.note,
            martial: log.martialArts.map(MartialView.init))
    }
}

extension DistanceView {
    /// A half goes to the even one, as iOS's `Format.number` writes it. Nil for a distance nobody has gone, which only a damaged record has.
    init?(metres: Double) {
        guard (0...1_000_000_000).contains(metres) else { return nil }
        self.init(amount: (metres / 10).rounded(.toNearestOrEven) / 100, unit: "km")
    }
}

extension MartialView {
    /// Rounds nobody has fought, from a damaged record, are held to what Kotlin's `Int` takes.
    init(_ details: MartialArtsDetails) {
        self.init(
            classType: details.classType.label, rounds: clamp(details.sparringRounds, 0, 1000),
            gassedAfter: details.roundsBeforeGassed.map { clamp($0, 0, 1000) })
    }
}
