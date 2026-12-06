import Foundation
import SystemCore

/// How hard a session felt, looking back on the week.
public enum SessionEffort: String, Codable, Sendable, CaseIterable {
    case easy, aboutRight, hard, tooMuch

    public var label: String {
        switch self {
        case .easy: "Easy"
        case .aboutRight: "About right"
        case .hard: "Hard"
        case .tooMuch: "Too much"
        }
    }
}

/// Whether the person recovered between the week's sessions.
public enum Recovered: String, Codable, Sendable, CaseIterable {
    case yes, mostly, notReally

    public var label: String {
        switch self {
        case .yes: "Yes"
        case .mostly: "Mostly"
        case .notReally: "Not really"
        }
    }
}

/// A regular class on one day: "Tuesday's BJJ".
public struct ClassDay: Hashable, Codable, Sendable {
    /// The `RecurringActivity` it was declared as.
    public var recurringID: UUID
    public var day: Day

    public init(recurringID: UUID, day: Day) {
        self.recurringID = recurringID
        self.day = day
    }
}

/// One session's answer.
public struct SessionAnswer: Hashable, Codable, Sendable {
    public var sessionID: UUID
    public var effort: SessionEffort

    public init(sessionID: UUID, effort: SessionEffort) {
        self.sessionID = sessionID
        self.effort = effort
    }
}

/// The week's questions and the answers to them, for one Monday-to-Sunday week. Every answer is
/// optional, so a half-answered week is kept as it is; nothing unanswered counts against anything.
public struct WeekAnswers: Hashable, Codable, Sendable, Identifiable {
    public static let effortQuestion = "How hard was it?"
    public static let recoveredQuestion = "Did you recover between sessions?"

    /// The Monday the week starts on.
    public var week: Day
    public var efforts: [SessionAnswer]
    public var recovered: Recovered?
    /// Regular classes the person said they didn't go to, so they aren't asked about again. A class
    /// they went to is logged as an activity instead.
    public var skipped: [ClassDay]
    /// Done: the week isn't asked about any more, answered or not.
    public var putAway: Bool
    public var updatedAt: Date

    public init(
        week: Day, efforts: [SessionAnswer] = [], recovered: Recovered? = nil, skipped: [ClassDay] = [], putAway: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.week = week.startOfWeek
        self.efforts = efforts
        self.recovered = recovered
        self.skipped = skipped
        self.putAway = putAway
        self.updatedAt = updatedAt
    }

    /// One id per week, the same on every device, so two devices answering the same week write one
    /// record and the newest write wins.
    public var id: UUID { UUID(Self.namespace, salt: week.ordinal) }
    private static let namespace = UUID(uuidString: "5E1F0C3A-7B2D-4E61-9A8C-2D4F6B8E0A13")!

    public func effort(for session: UUID) -> SessionEffort? { efforts.first { $0.sessionID == session }?.effort }

    /// The answers with one session's effort set, or taken back with nil.
    public func setting(_ effort: SessionEffort?, for session: UUID) -> WeekAnswers {
        var copy = self
        copy.efforts.removeAll { $0.sessionID == session }
        if let effort { copy.efforts.append(SessionAnswer(sessionID: session, effort: effort)) }
        return copy
    }
}
