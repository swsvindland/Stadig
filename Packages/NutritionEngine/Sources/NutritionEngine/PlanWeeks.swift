import Foundation
import SystemCore

extension PlannedPhase {
    /// A phase from `start` for about `weeks` weeks that ends on a Sunday, so the next one starts on a
    /// Monday: its end is the nearest Sunday to the day the weeks run out. From a Monday that's
    /// exactly `weeks` weeks; from midweek it's a few days over or under, rounded up to whole weeks
    /// and ended early on the Sunday when they aren't whole.
    public static func snapped(_ kind: PhaseKind, ratePerWeek: Double? = nil, weeks: Int, start: Day, id: UUID = UUID()) -> PlannedPhase {
        let end = start.adding(weeks: max(1, weeks)).adding(days: -1).nearestSunday
        var phase = ManagedPlan.phase(kind, rate: ratePerWeek ?? kind.typicalRate, from: start, through: end)
        phase.id = id
        return phase
    }

    /// Why a phase from midweek has the length it has, for the plan's reasons; nil when it starts on
    /// a Monday or comes out in whole weeks.
    public var weeksNote: String? {
        guard start.weekday != .monday, end.weekday == .sunday, endedEarly != nil else { return nil }
        return
            "This \(kind.label.lowercased()) runs to Sunday, \(Self.months[end.month - 1]) \(end.dayOfMonth), so the next phase starts on a Monday."
    }

    /// Fixed English names: a plan's reasons are English text, and a formatter would follow the locale.
    private static let months = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December",
    ]

    /// This phase over `start` through `end` (keeping its id, kind and rate), weeks rounded up and
    /// ended early when they aren't whole.
    fileprivate func ending(on end: Day) -> PlannedPhase {
        var phase = ManagedPlan.phase(kind, rate: ratePerWeek, from: start, through: end)
        phase.id = id
        return phase
    }
}

extension ManagedPlan {
    /// The Monday a managed decision for `week` lands on: the Monday after the Sunday nearest the
    /// week's end. Stadig Lift's deload on the weeks ends on a Sunday and lands the day after, as
    /// before; one that isn't (already under way when Stadig Lift's blocks moved onto the weeks, or in
    /// a block with dates of its own) lands on the nearest week's edge rather than the day after it,
    /// so a phase never starts midweek.
    static func landing(after week: DayRange) -> Day { week.end.nearestSunday.adding(days: 1) }
}

extension PhasePlan {
    /// The one-off move of a plan saved before phases ended on Sundays onto the weeks: the phase in
    /// force ends on its nearest Sunday (the Sunday of this week when that's already behind us), and
    /// each later one starts the day after the one before, with its length in days and its end
    /// snapped the same way. A mini-cut in force until a trip in `lifeModes` (`MiniCuts.trip`) keeps
    /// its end, the day before the trip, as it was made; the phases after it still move, the first
    /// from the trip's first day to a Sunday, as one made after it now is. Nil when no phase runs
    /// today, or when every phase from today's on that should end on a Sunday already does.
    public func onWeeks(today: Day, lifeModes: [LifeModePeriod] = []) -> PhasePlan? {
        guard let index = phases.firstIndex(where: { $0.range.contains(today) }) else { return nil }
        let current = phases[index]
        let untilTrip = MiniCuts.endsBeforeTrip(current, lifeModes)
        guard phases[(untilTrip ? index + 1 : index)...].contains(where: { $0.end.weekday != .sunday }) else { return nil }

        var moved = self
        if !untilTrip {
            let nearest = current.end.nearestSunday
            moved.phases[index] = current.ending(on: nearest < today ? today.endOfWeek : nearest)
        }
        for later in phases.indices.dropFirst(index + 1) {
            let old = phases[later]
            let start = moved.phases[later - 1].end.adding(days: 1)
            var end = start.adding(days: old.start.days(until: old.end)).nearestSunday
            // A phase of a few days from a Monday is nearest the Sunday before it: it runs to the one after.
            if end < start { end = start.endOfWeek }
            var phase = PlannedPhase(id: old.id, kind: old.kind, ratePerWeek: old.ratePerWeek, weeks: 1, start: start).ending(on: end)
            if isManaged, start != old.start { phase.id = PlannedPhase.stableID(start: start) }
            moved.phases[later] = phase
        }
        moved.updatedAt = updatedAt.addingTimeInterval(0.001)
        return moved
    }
}
