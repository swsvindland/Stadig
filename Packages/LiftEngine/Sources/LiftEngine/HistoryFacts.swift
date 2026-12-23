import Foundation
import SystemCore

/// History as a phone lists it: every session and outside activity, newest first, month by month.
/// (`HistoryRow` is the wide table's.)
public enum HistoryFacts {
    public enum Entry: Hashable, Sendable, Identifiable {
        case session(SessionRecord)
        case activity(ActivityLog)

        public var id: UUID {
            switch self {
            case .session(let s): s.id
            case .activity(let a): a.id
            }
        }

        public var date: Date {
            switch self {
            case .session(let s): s.start
            case .activity(let a): a.start
            }
        }
    }

    public struct Month: Hashable, Sendable {
        /// The month's first moment, by the calendar asked.
        public var start: Date
        /// Newest first.
        public var entries: [Entry]
    }

    /// Newest first. The months are `calendar`'s: the phone's own, wherever a session was done.
    public static func months(sessions: [SessionRecord], activities: [ActivityLog], calendar: Calendar) -> [Month] {
        let entries = (sessions.map(Entry.session) + activities.map(Entry.activity)).sorted { $0.date > $1.date }
        return Dictionary(grouping: entries) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .sorted { $0.key > $1.key }
            .map { Month(start: $0.key, entries: $0.value) }
    }
}
