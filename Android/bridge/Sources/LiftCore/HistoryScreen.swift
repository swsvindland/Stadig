import Foundation
import LiftEngine
import SystemCore

// Stadig Lift's history as Kotlin receives it: `BridgeJSON` of these values, decoded into `HistoryScreen.kt`'s mirror
// of them. Internal, so jextract makes no Java for them; `history-screen.json` in `Android/bridge/Contract` holds the
// two sides to one shape (ContractTests says how to change it). The day and the count are worked out here: Kotlin
// never decodes a record's payload, and only prints these.

/// Every finished session on this device, newest first.
struct HistoryScreen: Codable, Equatable {
    var sessions: [HistoryRow]
}

/// One finished session as the history lists it.
struct HistoryRow: Codable, Equatable {
    /// The record's id, as `UUID.uuidString` writes it.
    var id: String
    var title: String
    /// The day it was done, in the zone it was done in (`SessionRecord.day`), as "2026-06-10".
    var day: String
    /// The sets LiftEngine keeps in the record (`SessionRecord.sets`): warm-ups and work sets of the lifts.
    /// Conditioning and mobility are kept apart from sets, so a session's screen can walk through more.
    var sets: Int
}

extension HistoryScreen {
    /// `records` newest first, by when each was started, as iOS's history lists them; the id breaks a tie, so the same
    /// records always give the same screen.
    init(_ records: [SessionRecord]) {
        let newestFirst = records.sorted { a, b in
            a.start != b.start ? a.start > b.start : a.id.uuidString > b.id.uuidString
        }
        self.init(sessions: newestFirst.map(HistoryRow.init))
    }
}

extension HistoryRow {
    init(_ record: SessionRecord) {
        self.init(id: record.id.uuidString, title: record.title, day: record.day.iso, sets: record.sets.count)
    }
}
