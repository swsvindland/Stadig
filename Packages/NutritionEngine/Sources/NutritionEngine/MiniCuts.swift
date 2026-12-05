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

    /// Weeks to lose `toLoseKg` at `ratePerWeek` (a fraction of body weight, negative for loss),
    /// rounded up and kept to two through six.
    public static func weeks(toLoseKg: Double, ratePerWeek: Double, weightKg: Double) -> Int {
        let perWeek = abs(ratePerWeek) * weightKg
        guard perWeek > 0 else { return weeks.upperBound }
        let needed = (max(0, toLoseKg) / perWeek).rounded(.up)
        return min(weeks.upperBound, max(weeks.lowerBound, Int(min(needed, 100))))
    }
}
