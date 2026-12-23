import Foundation
import SystemCore

/// How hard an activity was, in a word beside its number out of ten.
public enum ActivityEffort: String, Sendable {
    /// 1 to 3, 4 to 6, 7 and 8, 9 and 10.
    case easy, moderate, hard, allOut

    public init(intensity: Int) {
        self =
            switch intensity {
            case ...3: .easy
            case 4...6: .moderate
            case 7...8: .hard
            default: .allOut
            }
    }
}

extension ActivityType {
    /// The stats an hour of it counts toward, by name. Agility is never one: it comes from the mobility tests
    /// alone, so a yoga class shows there when they improve.
    public var creditedStats: [StatKind] { statCredit.keys.filter { $0 != .agility }.sorted { $0.label < $1.label } }
}

/// A class or activity while it's being logged by hand: a class, a spin session, hot yoga. Martial arts add the
/// class type, sparring rounds and the rounds before gassed.
public struct ActivityDraft: Hashable, Sendable {
    /// The log's id, made when the sheet opens, so saving twice writes one row.
    public var id: UUID
    public var type: ActivityType
    public var start: Date
    public var minutes: Int
    /// 1 to 10. Changing the activity keeps it.
    public var intensity: Int
    public var classType: MartialArtsClass
    public var rounds: Int
    /// The round it happened in; nil for never.
    public var gassed: Int?
    public var note: String
    /// The regular class it's logged for.
    public var declared: RecurringActivity?

    public static let minutesRange = 5...300
    public static let minutesStep = 5
    public static let intensityRange = 1...10
    public static let roundsRange = 0...30

    /// As the sheet opens: a declared class as it was declared, otherwise `type` at its usual effort for an hour.
    /// `start` is when it happened.
    public init(id: UUID = UUID(), type: ActivityType = .bjj, declared: RecurringActivity? = nil, start: Date) {
        self.id = id
        self.type = declared?.activity ?? type
        self.start = start
        minutes = declared?.minutes ?? 60
        intensity = declared?.intensity ?? type.typicalIntensity
        classType = .technique
        rounds = 0
        gassed = nil
        note = ""
        self.declared = declared
    }

    /// The draft in range: the minutes and rounds clamped, not snapped to a step (a class declared at 47 minutes
    /// stays 47), nothing that hasn't happened yet, and "gassed after" only a round there was.
    public func normalized(now: Date) -> ActivityDraft {
        var draft = self
        draft.start = min(start, now)
        draft.minutes = clamp(minutes, Self.minutesRange.lowerBound, Self.minutesRange.upperBound)
        draft.intensity = clamp(intensity, Self.intensityRange.lowerBound, Self.intensityRange.upperBound)
        draft.rounds = clamp(rounds, Self.roundsRange.lowerBound, Self.roundsRange.upperBound)
        draft.gassed = gassed.flatMap { $0 >= 1 && $0 <= draft.rounds ? $0 : nil }
        return draft
    }

    public var effort: ActivityEffort { ActivityEffort(intensity: intensity) }

    /// The stats it counts toward, for "toward Endurance and Strength".
    public var credits: [StatKind] { type.creditedStats }

    /// What Save keeps, in range: a martial art's details only for one, and the regular class it was declared as.
    public func log(now: Date) -> ActivityLog {
        let draft = normalized(now: now)
        let martial =
            draft.type.isMartialArt
            ? MartialArtsDetails(classType: draft.classType, sparringRounds: draft.rounds, roundsBeforeGassed: draft.gassed) : nil
        let source: ActivitySource = draft.declared.map { .declared($0.id) } ?? .manual
        return ActivityLog(
            id: draft.id, type: draft.type, start: draft.start, minutes: draft.minutes, intensity: draft.intensity, source: source,
            martialArts: martial, note: draft.note)
    }
}
