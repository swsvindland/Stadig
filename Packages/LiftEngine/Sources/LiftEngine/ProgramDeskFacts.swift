import ExerciseLibrary
import Foundation
import SystemCore

/// Everything the program desk shows of a block on a wide window: its weeks, and each day with its lifts across them. Which week is
/// which, what each day holds and where each lift stands, before any words.
public struct ProgramDeskFacts: Sendable {
    public struct Week: Hashable, Sendable, Identifiable {
        /// What's said of a week: the first of these that's so.
        public enum State: Hashable, Sendable { case now, done, deload, heaviest }

        /// Its place, from 0.
        public var id: Int
        /// `before` or `after` for one trained outside the block's dates.
        public var week: BlockWeek
        public var range: DayRange
        public var state: State?
        /// How hard it is against the heaviest, 0 to 1. The block asks nothing of a week outside it.
        public var load: Double
        public var isNow: Bool
        public var isDone: Bool

        public var isDeload: Bool { week.isDeload }
        /// A loading week's, from 1.
        public var number: Int? { if case .loading(let index) = week { index + 1 } else { nil } }
    }

    public struct Lift: Sendable, Identifiable {
        public var row: ProgramRow
        public var exercise: Exercise
        public var cells: [ProgramLayout.LedgerCell]
        /// Each week's working sets against the slot's most: the small bars by the name.
        public var volume: [Double]
        public var score: Double?
        public var estimateKg: Double?

        public var id: UUID { row.id }
    }

    /// Warm-ups, drills and stretches, by their block: a quiet line each (the sauna has its own).
    public struct Extra: Sendable, Identifiable {
        public var kind: SessionBlockKind
        public var rows: [ProgramRow]

        public var id: SessionBlockKind { kind }
    }

    public struct DeskDay: Sendable, Identifiable {
        public var id: UUID
        public var name: String
        /// The first week's.
        public var workSets: Int
        public var minutes: Int
        /// After the session's minutes; 0 while the day offers no mobility.
        public var mobilityMinutes: Int
        public var weeks: [ProgramLayout.LedgerDayWeek]
        /// The next session's, when it's this day's.
        public var nextMinutes: Int?
        /// Whether the column marked next says Today. A day done there already says it on the day it comes again, not on one that's away.
        public var nextIsToday: Bool
        public var lifts: [Lift]
        /// Conditioning, its minutes the same every week.
        public var conditioning: [ProgramRow]
        public var extras: [Extra]
    }

    public var weeks: [Week]
    public var days: [DeskDay]
    /// The lit column: the week running now, in the block running now. None before it starts or once it's over.
    public var nowIndex: Int?
    /// Every row in order, for ↑ and ↓. A line of extras is one stop, at its first.
    public var order: [UUID]

    /// `current` is the block running now: its weeks gone are done, and the next session's column is lit. A next block has none of
    /// that yet. `sessions` are all there are, as the snapshot's analysis read them.
    public init(
        _ mesocycle: Mesocycle, current: Bool, in snapshot: LiftSnapshot, sessions: [SessionRecord], timeZone: TimeZone = .current
    ) {
        let block = mesocycle.block
        let today = snapshot.today
        let next = current ? snapshot.plan() : nil
        let nextOn = snapshot.nextSessionOn
        let scheduledToday = snapshot.analysis?.next?.scheduledToday == true
        let records = current ? sessions : []
        let weeks = ProgramLayout.weeks(of: mesocycle, records: records)
        // The block's weeks among the columns. One outside it is there because it was trained in.
        let inBlock = weeks.indices.filter { !weeks[$0].week.isOutside }
        let loads = Dictionary(zip(inBlock, ProgramLayout.weekLoads(mesocycle)), uniquingKeysWith: { first, _ in first })
        let heaviest = inBlock.filter { !weeks[$0].week.isDeload }.max { loads[$0, default: 0] < loads[$1, default: 0] }
        let nowIndex = current ? inBlock.first { weeks[$0].range.contains(today) } : nil
        self.nowIndex = nowIndex
        self.weeks = weeks.enumerated().map { index, column in
            let (week, range) = (column.week, column.range)
            let isNow = index == nowIndex
            let isDone = week.isOutside || current && range.end < today
            let state: Week.State? = isNow ? .now : isDone ? .done : week.isDeload ? .deload : index == heaviest ? .heaviest : nil
            return Week(id: index, week: week, range: range, state: state, load: loads[index, default: 0], isNow: isNow, isDone: isDone)
        }

        let strength = snapshot.analysis?.strength
        // Each day as its session will run, as Plan shows it. The ids are kept, so the ledgers below
        // still find each day's sessions and each slot's sets.
        let ordered = mesocycle.days.map { snapshot.shown($0, minutes: mesocycle.minutesPerSession) }
        let rows = ProgramRows.days(
            ordered, of: mesocycle, nextDayID: current ? snapshot.analysis?.next?.day.id : nil, catalog: snapshot.catalog,
            avoid: snapshot.settings.avoid)
        var numbers: [String: (score: Double?, estimate: Double?)] = [:]
        var order: [UUID] = []
        days = zip(ordered, rows).map { day, laidOut in
            // A damaged backup can hold one twice.
            let slots = Dictionary(day.slots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            // The weeks each lift ends in a rest-pause or drop set, once for the day.
            let styles = snapshot.slotStyles(for: day, of: mesocycle)
            let lifts: [Lift] = laidOut.rows.filter(\.isStrength).compactMap { row in
                guard let slot = slots[row.id] else { return nil }
                let exercise = snapshot.catalog.resolve(slot.exerciseID)
                if numbers[exercise.id] == nil {
                    let record = snapshot.record(for: exercise, timeZone: timeZone)
                    numbers[exercise.id] = (
                        strength.flatMap { record.score(for: exercise, bodyweightKg: $0.bodyweightKg, sex: $0.sex) }, record.current
                    )
                }
                let sets = Dictionary(
                    zip(inBlock, ProgramLayout.setsByWeek(slot, block: block).map(\.sets)), uniquingKeysWith: { first, _ in first })
                let most = Double(max(1, sets.values.max() ?? 1))
                return Lift(
                    row: row, exercise: exercise,
                    cells: ProgramLayout.ledger(
                        slot: slot, day: day, of: mesocycle, records: records, next: next, today: today, styles: styles[slot.id] ?? [:]),
                    volume: weeks.indices.map { Double(sets[$0, default: 0]) / most },
                    score: numbers[exercise.id]?.score, estimateKg: numbers[exercise.id]?.estimate)
            }
            let conditioning = laidOut.rows.filter { $0.blockKind == .conditioning }
            let others = laidOut.rows.filter { !$0.isStrength && $0.blockKind != .conditioning }
            var extras: [Extra] = []
            for row in others {
                if let index = extras.firstIndex(where: { $0.kind == row.blockKind }) {
                    extras[index].rows.append(row)
                } else {
                    extras.append(Extra(kind: row.blockKind, rows: [row]))
                }
            }
            order += lifts.map(\.id) + conditioning.map(\.id) + extras.compactMap(\.rows.first?.id)
            let across = ProgramLayout.ledger(day: day, of: mesocycle, records: records, next: next, nextOn: nextOn, today: today)
            return DeskDay(
                id: day.id, name: day.name, workSets: day.strengthSlots.map { $0.sets(week: 0) }.reduce(0, +), minutes: day.minutes,
                mobilityMinutes: day.mobilityMinutes,
                weeks: across,
                nextMinutes: next?.dayID == day.id ? next?.estimatedMinutes : nil,
                nextIsToday: across.contains { $0.isNext && ($0.done == nil ? scheduledToday : nextOn == today) }, lifts: lifts,
                conditioning: conditioning, extras: extras)
        }
        self.order = order
    }
}

extension LiftSnapshot {
    /// The day the next session falls on: today when it's today's, else the first training day to come, and past any trip, which has none.
    public var nextSessionOn: Day? {
        guard let analysis, let next = analysis.next else { return nil }
        let training = profile.schedule.trainingDays
        guard !training.isEmpty else { return nil }
        var day = next.scheduledToday ? today : today.adding(days: 1)
        while true {
            if let trip = analysis.vacations.first(where: { $0.contains(day) }) {
                day = trip.end.adding(days: 1)
            } else if training.contains(day.weekday) {
                return day
            } else {
                day = day.adding(days: 1)
            }
        }
    }
}
