import SystemCore

/// Stadig Lift's deload week, running now or the next on its calendar, and what it does to the
/// targets here. Plan shows it coming, so it's plain that the two apps' deloads are the same week.
public struct DeloadWeek: Hashable, Sendable {
    public var days: DayRange
    /// The targets of its first day still to come: today's while it runs.
    public var targets: DailyTargets

    public init(days: DayRange, targets: DailyTargets) {
        self.days = days
        self.targets = targets
    }

    /// Whether the week moves the calories: up to maintenance in a cut, just under it in a lean bulk.
    public var changesCalories: Bool { targets.mode == .dietBreak || targets.mode == .bulkDeload }

    /// What the week does here, in a line. Nil when a life mode has the day, which says so itself.
    public var line: String? {
        switch targets.mode {
        case .dietBreak: "Calories up to maintenance for the week"
        case .bulkDeload: "Calories just under maintenance for the week"
        case .own: "Your own targets hold through it"
        case .phase: "Already about maintenance, so targets hold"
        case .assessment, .crunch, .illness, .vacation: nil
        }
    }

    /// The deload running on `today`, or else the next to start.
    public static func days(in calendar: SystemCalendar?, today: Day) -> DayRange? {
        calendar?.deloads.filter { $0.end >= today }.min { $0.start < $1.start }
    }
}
