import Foundation
import SystemCore

/// Which rows Today shows under the session, and which of them it acts on itself. Each platform words and draws them.
public enum TodayRows {
    /// The stats Today's card shows, in order; the rest are on Progress.
    public static let scores: [StatKind] = [.strength, .endurance, .agility, .discipline]

    /// The next steps Today shows: the first three.
    public static func actions(_ actions: [NextAction]) -> [NextAction] { Array(actions.prefix(3)) }

    /// Whether Today does a next step itself when it's tapped: deload now, the check-in, measuring.
    public static func actionable(_ kind: NextAction.Kind) -> Bool { [.deloadEarly, .checkIn, .measure].contains(kind) }

    /// Quests the plan moved out of today's session, when they aren't the day's own already.
    public static func moved(plan: SessionPlan?, dayQuests: [Quest]) -> [Quest] {
        plan?.quests.filter { quest in !dayQuests.contains { $0.id == quest.id } } ?? []
    }

    /// What this week of the assessment is for: the planner puts the assessment's own note first, and it goes on
    /// the assessment's page, so the note under the hero (`DayNote`) leaves it out.
    public static func assessmentNote(plan: SessionPlan?) -> String? { plan?.assessment == true ? plan?.notes.first : nil }

    /// What's outside the gym today: the classes declared for it, each with whether one of its kind is logged,
    /// then what else is logged. A log's day is the one in `timeZone`, which is `ActivityLog.day` in the device's own.
    public static func outside(profile: SharedProfile?, activities: [ActivityLog], today: Day, timeZone: TimeZone) -> OutsideToday {
        let declared = profile?.declared(on: today) ?? []
        let todays = activities.filter { Day($0.start, timeZone: timeZone) == today }
        return OutsideToday(
            declared: declared.map { item in .init(activity: item, logged: todays.contains { $0.type == item.activity }) },
            others: todays.filter { log in !declared.contains { $0.activity == log.type } })
    }
}

/// Today's classes and activities outside the gym (`TodayRows.outside`).
public struct OutsideToday: Hashable, Sendable {
    /// A regular class declared for today.
    public struct Declared: Hashable, Sendable {
        public var activity: RecurringActivity
        /// Whether one of its kind is logged today.
        public var logged: Bool

        public init(activity: RecurringActivity, logged: Bool) {
            self.activity = activity
            self.logged = logged
        }
    }

    public var declared: [Declared]
    /// Today's logs of any other kind.
    public var others: [ActivityLog]

    public init(declared: [Declared], others: [ActivityLog]) {
        self.declared = declared
        self.others = others
    }
}

extension Mesocycle {
    /// Deload now: this block, as stored, with the early deload's dates the Fatigue Budget offers (`suggested`,
    /// `LiftAnalysis.suggestedDeload`) and why, so this week becomes the deload. The dates are worked out in the
    /// stored block's own (a vacation may have pushed the block back). Nil when none is offered.
    public func deloadingNow(suggested: TrainingBlock?, reason: String) -> Mesocycle? {
        guard let suggested else { return nil }
        var m = self
        m.block.deloadStart = suggested.deloadStart
        m.block.endOverride = suggested.endOverride
        m.block.deloadReason = reason
        return m
    }
}
