import ExerciseLibrary
import Foundation
import SystemCore

extension ProgramLayout {
    /// One slot in one week of the block, as the program desk shows it: what was done that week, what
    /// the next session asks for, or what the block still has in store.
    public struct LedgerCell: Hashable, Sendable {
        public enum State: Hashable, Sendable {
            /// Done: the session's working sets, as logged.
            case done
            /// The next session's targets, as it's planned now.
            case next
            /// Still to come: the block's sets and rep range. The load is worked out on the day, from
            /// how the sets before it went, so there's none to show yet.
            case planned
            /// The week has gone and the day wasn't done, or the session left this slot out.
            case missed
        }

        public var week: BlockWeek
        public var state: State
        /// Working sets done, or planned, a rest-pause or drop set counted as two. A day done twice in the column has both sessions' here,
        /// and in everything said of them below.
        public var sets: Int
        /// The heaviest working set's reps when done ("7"), the next session's target ("6"), or the
        /// block's range ("5–8").
        public var reps: String
        /// The heaviest working set's load, or the next session's first work set's. Nil when the
        /// load is picked on the day (a finding-weight set) or still to be worked out.
        public var loadKg: Double?
        /// Timed work: the heaviest set's seconds, the longest of those.
        public var seconds: Int?
        /// How each working set felt, in order: done cells only.
        public var ratings: [SetRating]
        /// The load against the latest earlier week that has one.
        public var changeKg: Double?
        /// Rest-pause or a drop set: done with its parts, in the next session, or planned by the rule.
        public var style: SetStyle?
    }

    /// How a cell's load moved from the week before.
    public enum LedgerChange: Hashable, Sendable {
        case same
        /// In the gym's unit, less than nothing for a lighter one.
        case by(Double)
    }

    /// A day of the block in one week: done on a day, the next session, or to come.
    public struct LedgerDayWeek: Hashable, Sendable {
        public var week: BlockWeek
        /// When it was done that week, the last time.
        public var done: Day?
        /// With `done` too when the column has the day coming once more.
        public var isNext: Bool
        /// Gone without being done: never in a week outside the block, which asked nothing.
        public var missed: Bool
    }

    /// The block's weeks, as columns: `TrainingBlock.weeks`, as Plan's bars have them, so a loading week it never gets to, its deload
    /// having come early, has none. Nothing that was done is left out: a trip put in later can start a block after its first sessions,
    /// or end it before its last, and each week trained outside it has a column of its own, `before` or `after`, with the days trained.
    public static func weeks(of mesocycle: Mesocycle, records: [SessionRecord]) -> [TrainingBlock.Week] {
        let block = mesocycle.block
        let planned = Set(mesocycle.days.map(\.id))
        // By how many weeks from the block's start, or its end, they are.
        var (before, after): ([Int: DayRange], [Int: DayRange]) = ([:], [:])
        for record in records where record.mesocycleID == mesocycle.id && record.dayID.map(planned.contains) == true {
            let day = record.day
            func widened(_ range: DayRange?) -> DayRange { DayRange(min(range?.start ?? day, day), max(range?.end ?? day, day)) }
            if day < block.start {
                let index = (day.days(until: block.start) - 1) / 7
                before[index] = widened(before[index])
            } else if day > block.end {
                let index = (block.end.days(until: day) - 1) / 7
                after[index] = widened(after[index])
            }
        }
        return before.sorted { $0.key > $1.key }.map { TrainingBlock.Week(week: .before, range: $0.value) } + block.weeks
            + after.sorted { $0.key < $1.key }.map { TrainingBlock.Week(week: .after, range: $0.value) }
    }

    /// Each of the block's weeks' working sets across its lifts, against the heaviest week's: how hard each
    /// week is, 0 to 1, for the rulers over the columns.
    public static func weekLoads(_ mesocycle: Mesocycle) -> [Double] {
        let slots = mesocycle.days.flatMap(\.strengthSlots).map { setsByWeek($0, block: mesocycle.block) }
        let totals = mesocycle.block.weeks.map { week in
            Double(slots.map { sets in sets.first { $0.week == week.week }?.sets ?? 0 }.reduce(0, +))
        }
        let peak = totals.max() ?? 0
        return totals.map { peak > 0 ? $0 / peak : 0 }
    }

    /// A day across the block's weeks: when it was done in each, and which week has it next. `nextOn` is the date the next session falls
    /// on, for a column that has the day done already and has it coming once more.
    public static func ledger(
        day: PlannedDay, of mesocycle: Mesocycle, records: [SessionRecord], next: SessionPlan?, nextOn: Day? = nil, today: Day
    ) -> [LedgerDayWeek] {
        let block = mesocycle.block
        let current = block.week(of: today)
        let weeks = weeks(of: mesocycle, records: records)
        let done = sessions(of: day, in: mesocycle, weeks: weeks, records: records)
        let nextWeek =
            nextWeek(of: day, in: mesocycle, weeks: weeks, next: next, done: done)
            ?? weekAgain(of: day, in: mesocycle, weeks: weeks, next: next, on: nextOn, done: done)
        return weeks.enumerated().map { index, week in
            LedgerDayWeek(
                week: week.week, done: done[index]?.last?.day, isNext: index == nextWeek,
                missed: done[index] == nil && index != nextWeek && !week.week.isOutside && isBefore(week.week, current))
        }
    }

    /// A slot across the block's weeks: what was done in each week gone, the next session's targets,
    /// and the sets and reps still to come. With another exercise in its place the next session asks
    /// nothing of it, so that week is one to come. `styles` are the slot's from `SetStyles.byWeek`, for the
    /// weeks to come.
    public static func ledger(
        slot: SlotPlan, day: PlannedDay, of mesocycle: Mesocycle, records: [SessionRecord], next: SessionPlan?, today: Day,
        styles: [Int: SetStyle] = [:]
    ) -> [LedgerCell] {
        let block = mesocycle.block
        let current = block.week(of: today)
        let weeks = weeks(of: mesocycle, records: records)
        let done = sessions(of: day, in: mesocycle, weeks: weeks, records: records)
        let nextWeek = nextWeek(of: day, in: mesocycle, weeks: weeks, next: next, done: done)
        let planned = setsByWeek(slot, block: block, styles: styles)
        var cells: [LedgerCell] = []
        for (index, week) in weeks.map(\.week).enumerated() {
            let plannedWeek = planned.first { $0.week == week }
            var cell: LedgerCell
            if let records = done[index] {
                cell = doneCell(slot, records: records, week: week)
            } else if index == nextWeek, let next, let item = next.item(for: slot) {
                let work = item.workSets
                cell = LedgerCell(
                    week: week, state: .next, sets: work.map(\.volumeSets).reduce(0, +),
                    reps: work.first.map { "\($0.targetReps)" } ?? slot.repRange.label, loadKg: work.first?.loadKg,
                    seconds: work.first?.seconds, ratings: [], changeKg: nil, style: work.compactMap(\.style).first)
            } else {
                let missed = week.isOutside || isBefore(week, current)
                cell = LedgerCell(
                    week: week, state: missed ? .missed : .planned, sets: plannedWeek?.sets ?? 0, reps: slot.repRange.label, loadKg: nil,
                    seconds: slot.seconds, ratings: [], changeKg: nil, style: missed ? nil : plannedWeek?.style)
            }
            if cell.state == .done || cell.state == .next, let load = cell.loadKg,
                let earlier = cells.last(where: { $0.loadKg != nil && ($0.state == .done || $0.state == .next) })?.loadKg
            {
                cell.changeKg = load - earlier
            }
            cells.append(cell)
        }
        return cells
    }

    /// The working sets a column's sessions logged for a slot, the oldest session's first: by the slot when the log carries it, else the
    /// slot's exercise (a session saved before logs kept their slot). A slot the session swapped keeps the sets done in its place, but
    /// two exercises' sets aren't one list: with the slot's own done in another of the sessions it's those alone, else the last one's.
    private static func doneCell(_ slot: SlotPlan, records: [SessionRecord], week: BlockWeek) -> LedgerCell {
        let logs = records.compactMap { record -> (exerciseID: String, work: [LoggedSet])? in
            let log =
                record.exercises.first { $0.slotID == slot.id }
                ?? record.exercises.first { $0.slotID == nil && $0.exerciseID == slot.exerciseID }
            guard let log else { return nil }
            let work = log.sets.filter(\.kind.countsAsWork)
            return work.isEmpty ? nil : (log.exerciseID, work)
        }
        let exerciseID = logs.contains { $0.exerciseID == slot.exerciseID } ? slot.exerciseID : logs.last?.exerciseID
        let work = logs.filter { $0.exerciseID == exerciseID }.flatMap(\.work)
        guard let top = work.max(by: { ($0.loadKg, $0.reps, $0.seconds ?? 0) < ($1.loadKg, $1.reps, $1.seconds ?? 0) }) else {
            return LedgerCell(
                week: week, state: .missed, sets: 0, reps: slot.repRange.label, loadKg: nil, seconds: nil, ratings: [], changeKg: nil)
        }
        // A styled set logged without its parts (by a Watch a version behind) was its first set alone.
        return LedgerCell(
            week: week, state: .done, sets: work.map(\.volumeSets).reduce(0, +), reps: "\(top.reps)", loadKg: top.loadKg,
            seconds: top.seconds, ratings: work.compactMap(\.rating), changeKg: nil,
            style: work.first { !($0.parts ?? []).isEmpty }?.style)
    }

    /// A day's sessions in each of the columns, by its place, the oldest first. There can be two in one: a block's last loading week has the
    /// days the block gained, a deload those of a trip, and any week begun on another day than Monday has two of the calendar's in it.
    private static func sessions(of day: PlannedDay, in mesocycle: Mesocycle, weeks: [TrainingBlock.Week], records: [SessionRecord])
        -> [Int: [SessionRecord]]
    {
        var byWeek: [Int: [SessionRecord]] = [:]
        for record in records where record.mesocycleID == mesocycle.id && record.dayID == day.id {
            guard let week = weeks.firstIndex(where: { $0.range.contains(record.day) }) else { continue }
            byWeek[week, default: []].append(record)
        }
        return byWeek.mapValues { $0.sorted { $0.start < $1.start } }
    }

    /// The week of the block the next session falls in, when it's this day and the day isn't done that week yet.
    private static func nextWeek(
        of day: PlannedDay, in mesocycle: Mesocycle, weeks: [TrainingBlock.Week], next: SessionPlan?, done: [Int: [SessionRecord]]
    ) -> Int? {
        guard let next, next.mesocycleID == mesocycle.id, next.dayID == day.id,
            let week = weeks.firstIndex(where: { !$0.week.isOutside && $0.range.contains(next.day) })
        else { return nil }
        return done[week] == nil ? week : nil
    }

    /// The column that has this day done, and has it coming once more: `date`, the next session's, is in it, and in a later
    /// Monday-to-Sunday week than the last time.
    private static func weekAgain(
        of day: PlannedDay, in mesocycle: Mesocycle, weeks: [TrainingBlock.Week], next: SessionPlan?, on date: Day?,
        done: [Int: [SessionRecord]]
    ) -> Int? {
        guard let next, let date, next.mesocycleID == mesocycle.id, next.dayID == day.id,
            let index = weeks.firstIndex(where: { !$0.week.isOutside && $0.range.contains(date) }),
            let last = done[index]?.last, last.day.startOfWeek < date.startOfWeek
        else { return nil }
        return index
    }

    private static func isBefore(_ week: BlockWeek, _ current: BlockWeek) -> Bool { order(week) < order(current) }

    private static func order(_ week: BlockWeek) -> Int {
        switch week {
        case .before: -1
        case .loading(let index): index
        case .deload: 1_000
        case .after: 2_000
        }
    }
}

extension ProgramLayout.LedgerCell {
    /// How the load moved: under a hundredth of a kilogram either way is the same load. Nil with nothing to compare it with.
    public func change(unit: WeightUnit) -> ProgramLayout.LedgerChange? {
        guard let changeKg else { return nil }
        return abs(changeKg) < 0.01 ? .same : .by(unit.fromKilograms(changeKg))
    }

    /// The load as a share of the estimated one-rep max, for a lift loaded as the estimate is.
    public func share(ofEstimateKg estimateKg: Double?, basis: LoadBasis) -> Double? {
        guard let loadKg, let estimateKg, estimateKg > 0, basis == .external else { return nil }
        return loadKg / estimateKg
    }
}
