import Foundation
import SystemCore

/// Mini-cuts: a short, hard cut at the typical 1.5% a week, two to six weeks long, or run until
/// a trip, then maintenance or a slow gain.
public enum MiniCuts {
    public static let weeks = 2...6

    /// The days a trip-driven mini-cut would cover: today through the day before the first
    /// undeleted vacation that starts two to six weeks out. Nil when none does.
    public static func trip(_ periods: [LifeModePeriod], today: Day) -> DayRange? {
        let reach = (weeks.lowerBound * 7)...(weeks.upperBound * 7)
        let next =
            periods
            .filter { $0.kind == .vacation && $0.deletedAt == nil && reach.contains(today.days(until: $0.start)) }
            .min { $0.start < $1.start }
        return next.map { DayRange(today, $0.start.adding(days: -1)) }
    }

    /// A mini-cut over exactly `range`: whole weeks rounded up, ended early on the range's last
    /// day when it isn't a whole number of them.
    public static func phase(_ range: DayRange) -> PlannedPhase {
        let wholeWeeks = max(1, (range.count + 6) / 7)
        return PlannedPhase(
            kind: .miniCut, weeks: wholeWeeks, start: range.start, endedEarly: range.count % 7 == 0 ? nil : range.end)
    }

    /// The fewest weeks, two through six, whose losing weeks (`losingWeeks`) lose `toLoseKg` at
    /// `ratePerWeek` (a fraction of body weight, negative for loss); six when none do.
    public static func weeks(toLoseKg: Double, ratePerWeek: Double, weightKg: Double, withLift: Bool = false) -> Int {
        let perWeek = abs(ratePerWeek) * weightKg
        guard perWeek > 0 else { return weeks.upperBound }
        let needed = (max(0, toLoseKg) / perWeek).rounded(.up)
        return weeks.first { Double(losingWeeks($0, withLift: withLift)) >= needed } ?? weeks.upperBound
    }

    /// The weeks of a mini-cut `weeks` long that lose weight. With Stadig Lift, one long enough to
    /// shape a training block of its own (4 weeks or more) ends in that block's deload, which is
    /// eaten at maintenance.
    public static func losingWeeks(_ weeks: Int, withLift: Bool) -> Int {
        withLift && weeks * 7 >= BlockScheduler.shortestPhase ? weeks - 1 : weeks
    }
}
