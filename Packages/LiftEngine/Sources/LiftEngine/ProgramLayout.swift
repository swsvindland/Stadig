import ExerciseLibrary
import Foundation
import SystemCore

/// A block laid out for planning: each slot's sets week by week, and the block's days on a
/// calendar. What the Program screen shows on the iPad and the Mac.
public enum ProgramLayout {
    /// One week's working sets for a slot.
    public struct WeekSets: Hashable, Sendable {
        public var week: BlockWeek
        /// As planned, a rest-pause or drop set counted as the two sets it replaces.
        public var sets: Int
        /// The style the week's last two sets become, if any.
        public var style: SetStyle?

        public var isDeload: Bool { week.isDeload }
    }

    /// A slot's working sets in each week of the block (`TrainingBlock.weeks`): the loading weeks it
    /// gets to as planned, then the deload's. Empty for work that isn't counted in sets (drills,
    /// conditioning, the sauna).
    /// `styles` are the slot's from `SetStyles.byWeek`, by loading week; a deload is never styled.
    public static func setsByWeek(_ slot: SlotPlan, block: TrainingBlock, styles: [Int: SetStyle] = [:]) -> [WeekSets] {
        guard slot.role == .main || slot.role == .accessory else { return [] }
        return block.weeks.map { week in
            guard case .loading(let index) = week.week else {
                return WeekSets(week: week.week, sets: deloadSets(lastLoadingWeek: slot.sets(week: block.loadingWeeks - 1)))
            }
            return WeekSets(week: week.week, sets: slot.sets(week: index), style: styles[index])
        }
    }

    /// The deload's working sets: half the last loading week's, rounded up, at least one, as
    /// `Progression.prescribe` gives a deload.
    public static func deloadSets(lastLoadingWeek sets: Int) -> Int { max(1, Int((Double(sets) / 2).rounded(.up))) }

    /// "3·3·4·4 · 2": the loading weeks, then the deload after a wider gap.
    public static func summary(_ weeks: [WeekSets]) -> String {
        let loading = weeks.filter { !$0.isDeload }.map { String($0.sets) }.joined(separator: "·")
        guard let deload = weeks.first(where: \.isDeload) else { return loading }
        return "\(loading) · \(deload.sets)"
    }

    /// "Weeks 3–4: 2 × 12, then a drop set": the weeks a slot is styled, each run of weeks in a row
    /// with the same sets and style said once. Nil when no week is.
    public static func styleLine(_ weeks: [WeekSets], reps: String) -> String? {
        var runs: [(first: Int, last: Int, sets: Int, style: SetStyle)] = []
        for week in weeks {
            guard case .loading(let index) = week.week, let style = week.style else { continue }
            if let run = runs.last, run.last == index - 1, run.sets == week.sets, run.style == style {
                runs[runs.count - 1].last = index
            } else {
                runs.append((index, index, week.sets, style))
            }
        }
        guard !runs.isEmpty else { return nil }
        return runs.map { run in
            let weeks = run.first == run.last ? "Week \(run.first + 1)" : "Weeks \(run.first + 1)–\(run.last + 1)"
            return "\(weeks): \(SetStyles.summary(sets: run.sets, reps: reps, style: run.style))"
        }.joined(separator: "; ")
    }

    // MARK: Calendar

    /// One day of the block on the calendar.
    public struct CalendarDay: Hashable, Sendable, Identifiable {
        public var day: Day
        public var week: BlockWeek
        /// One of the person's training days, inside the block.
        public var training: Bool
        /// A Stadig Lift session was done that day.
        public var trained: Bool
        public var vacation: Bool
        /// The deload's check-in: tests and rep-outs land then.
        public var checkIn: Bool
        public var isToday: Bool

        public var id: Day { day }
        public var inBlock: Bool { week != .before && week != .after }
    }

    /// A row of the calendar: seven days, counted from the block's first.
    public struct CalendarWeek: Hashable, Sendable, Identifiable {
        public var start: Day
        /// The week the row is named for: the first of its days' weeks that no row above is named for, so
        /// no name is there twice. Nil when they all are: a last loading week or a deload over seven days
        /// runs on into the next row.
        public var week: BlockWeek?
        public var days: [CalendarDay]

        public var id: Day { start }
    }

    /// The block's days, seven to a row from the block's start weekday: which are training days,
    /// which were trained, the vacations, the deload, the check-in and today. A block a vacation cut
    /// short ends early: the last row's days past the end are outside the block. One that runs on for more
    /// than ten years, which only a far-off trip or a damaged date makes, has the first ten.
    public static func calendar(
        block: TrainingBlock, trainingDays: Set<Weekday>, trained: Set<Day>, vacations: [DayRange], today: Day
    ) -> [CalendarWeek] {
        let checkIn = block.checkInDay
        // By sevens, unlike the block's own weeks (`TrainingBlock.weeks`): a row is dates.
        let rows = max(1, TrainingBlock.counted((block.start.days(until: block.end) + 7) / 7))
        var named: Set<BlockWeek> = []
        return (0..<rows).map { index in
            let start = block.start.adding(weeks: index)
            let days = (0..<7).map { offset -> CalendarDay in
                let day = start.adding(days: offset)
                let week = block.week(of: day)
                let inBlock = week != .before && week != .after
                let away = vacations.contains { $0.contains(day) }
                return CalendarDay(
                    day: day, week: week, training: inBlock && !away && trainingDays.contains(day.weekday), trained: trained.contains(day),
                    vacation: away, checkIn: day == checkIn, isToday: day == today)
            }
            let week = days.first { $0.inBlock && !named.contains($0.week) }?.week
            if let week { named.insert(week) }
            return CalendarWeek(start: start, week: week, days: days)
        }
    }
}
