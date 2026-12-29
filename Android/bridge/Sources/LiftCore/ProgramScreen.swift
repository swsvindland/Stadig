import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// Program, the block laid out for planning on a wide window, as Kotlin receives it: `BridgeJSON` of these values, decoded into
// `:lift:shared`'s `DeskContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them; `desk-*.json`,
// `slot-*.json`, `block-overview.json` and `next-block-column.json` in `Android/bridge/Contract` hold the two sides to one shape
// (ContractTests says how to change it). The facts are LiftEngine's (`ProgramDeskFacts`, `ProgramLayout`, `SlotFacts`, `ExercisePage`),
// and the sentences made of them are Kotlin's, as `ProgramDesk`, `DeskInspector` and `BlockCalendar` word them on iOS. A fact with
// nothing to show is left out, so Kotlin repeats no test of its own.

// MARK: - The desk

/// Which block to lay out, and what's selected.
struct DeskRequest: Codable, Equatable {
    /// "this" block, or the "next" one.
    var pane: String
    /// The slot selected, in either block.
    var selected: String?
}

/// Program for one moment.
struct DeskScreen: Codable, Equatable {
    /// Whose `desk` it is: "this" or "next". "none" without a block: "No block yet". A next block that isn't there any more is "this".
    var kind: String
    /// There's a next block to look at, and whether it's saved and waits for its start. One that isn't is as it would be planned now.
    var hasNext: Bool
    var nextPlanned: Bool
    /// "Plan the Next Block". So it can be when there's none to look at: the phase has to be asked first.
    var offersNextBlock: Bool
    /// The slot asked about, while a block here has it. Nil when none does: the page selects nothing.
    var selected: String?
    var desk: DeskView?
}

/// A block, its weeks across and each day's lifts down.
struct DeskView: Codable, Equatable {
    var mesocycleID: String
    /// What the kind of block is called, "Assessment", and its split.
    var kind: String
    var split: String
    /// Its first and last day, as trips leave them.
    var start: String
    var end: String
    /// What a session of it is planned for.
    var minutes: Int
    /// Why this plan.
    var headline: String
    /// Why it deloads when it does, where that isn't as planned.
    var deloadReason: String?
    /// The day a next block starts, once it's planned. Nil for one that's only offered, and for this block.
    var starts: String?
    /// Its lifts can be swapped: it's saved.
    var editable: Bool
    var weeks: [DeskWeekView]
    /// Its days, in the program's order.
    var days: [DeskDayView]
    /// The slots ↑ and ↓ go through. A line of extras is one stop, at its first.
    var order: [String]
    /// After each session, where the gym has one.
    var heat: PlanHeatView?
}

struct DeskWeekView: Codable, Equatable {
    /// "week" ("Week 3"), "deload", or "before" and "after": trained outside the block's dates, which a trip moved.
    var kind: String
    /// 1-based, a "week"'s only.
    var number: Int?
    /// Its first and last day, or the days trained of one outside the block.
    var start: String
    var end: String
    /// The one thing said of it: "now", "done", "deload" or "heaviest".
    var state: String?
    /// How hard it is against the heaviest, 0 to 1.
    var load: Double
    /// The week running now, whose column is lit. None in a next block.
    var current: Bool
    var done: Bool
}

/// A day of the block, as a session now would run it.
struct DeskDayView: Codable, Equatable {
    var dayID: String
    var name: String
    /// "6 lifts · 19 sets · ~57 min", the sets the first week's.
    var lifts: Int
    var workSets: Int
    var minutes: Int
    /// After the session. Nil when the day offers none.
    var mobilityMinutes: Int?
    /// Under the week it comes next in: "today", or "next" when it isn't today's. Nil for a day that doesn't come next.
    var next: String?
    /// What that session takes as it's planned now.
    var nextMinutes: Int?
    /// One for each of the desk's weeks.
    var weeks: [DeskDayWeekView]
    var rows: [DeskLiftView]
    /// The same every week.
    var cardio: [DeskLineView]
    /// Warm-ups, drills and stretches, a line for each part of the session.
    var extras: [DeskExtraView]
}

struct DeskDayWeekView: Codable, Equatable {
    /// The day it was done, the later of two in one column.
    var done: String?
    /// The next session. With `done` too, in a column of more than a week that has the day coming once more: it's drawn as next.
    var next: Bool
    /// Gone without being done: "Not done".
    var missed: Bool
}

/// A lift across the weeks.
struct DeskLiftView: Codable, Equatable {
    var slotID: String
    var exerciseID: String
    var name: String
    /// "A": done in turn with the day's other lift that has the letter.
    var pair: String?
    /// Set aside: today's session swaps it out.
    var aside: Bool
    /// Each week's sets against its most, 0 to 1.
    var bars: [Double]
    var score: Int?
    /// The estimated one-rep max, a plain weight whatever the lift is loaded with. The cells' `share` is of it.
    var estimate: LoadView?
    /// One for each of the desk's weeks.
    var cells: [DeskCellView]
}

/// A lift in one week.
struct DeskCellView: Codable, Equatable {
    /// "done", "next", "planned" or "missed".
    var state: String
    /// "3 × 6". None for one its session was done without: "—".
    var sets: Int
    var reps: String
    /// Nil with none to show, and then the seconds of a timed one are, if it's that.
    var load: LoadView?
    var seconds: Int?
    /// How each set went, by `SetRating`'s names: all of them, and a cell draws as many as it has room for.
    var ratings: [String]
    /// The style its last sets are done in, by its name, and the tag a cell has room for: "pause" or "drop".
    var style: String?
    var styleTag: String?
    /// How the load moved from the time before: drawn for the next session, and said of one that's done too.
    var change: ChangeView?
    /// The load of the estimate, 0 to 1 and over: drawn while the lift is selected.
    var share: Double?
}

/// "same", "+2.5" or "−2.5".
struct ChangeView: Codable, Equatable {
    var same: Bool
    var more: Bool
    /// How much, whichever way it went. Nil for the same.
    var amount: LoadView?
}

/// What isn't lifted: a name to select.
struct DeskLineView: Codable, Equatable {
    var slotID: String
    var name: String
    /// What cardio asks for, "11 min · steady", and the part of it a narrow week has room for, "11 min".
    var summary: String?
    var short: String?
}

struct DeskExtraView: Codable, Equatable {
    /// The part of the session, "Mobility".
    var label: String
    /// Offered after the session, not part of its time: "Optional".
    var optional: Bool
    var slots: [DeskLineView]
}

// MARK: - The inspector

struct SlotRequest: Codable, Equatable {
    var mesocycleID: String
    var dayID: String
    var slotID: String
    /// The length to fit its day to, for a look. Nil: as it's planned.
    var minutes: Int?
    /// Every lift it could be swapped for, up to twenty. Else the first three.
    var all: Bool
}

struct SlotScreen: Codable, Equatable {
    /// Nil once neither the block running now nor the next has it: the page selects nothing.
    var slot: SlotView?
}

/// A slot in full.
struct SlotView: Codable, Equatable {
    var exerciseID: String
    var name: String
    var dayName: String
    /// "Barbell · Squat", after the day's name when the slot isn't in the next session.
    var kindLine: String
    /// What the next session asks of it, said there instead.
    var next: SlotNextView?
    /// Why it's here.
    var reason: String
    /// Set aside: today's session swaps it for something else.
    var aside: Bool
    /// It's lifted. The estimate, or that there's none yet, the weeks, the reps and the rests are a lift's only.
    var lift: Bool
    var estimate: EstimateView?
    var weeks: [WeekSetsView]
    /// "Working sets of 5–8".
    var reps: String?
    /// "Weeks 3–4: 2 × 12, then a drop set".
    var styleLine: String?
    /// "Then 2 fast sets of 3".
    var fastLine: String?
    var rest: Int?
    /// What's done in the rests, and the other lifts of its superset, by name.
    var filler: String?
    var partners: [String]
    /// It can be swapped for the rest of the block: a lift, in a block that's saved. With no `swaps`, nothing in the gym fits.
    var canSwap: Bool
    /// The best first.
    var swaps: [SubstituteView]
    /// There are more than the first three: "More options", and "Fewer" once they show.
    var moreSwaps: Bool
    var refit: DayFitView
    var facts: ExerciseFactsView
}

struct SlotNextView: Codable, Equatable {
    /// The session is today's.
    var today: Bool
    /// "3 × 6 at 42.5 kg". No load when it's picked on the day, or there's none to have.
    var sets: Int
    var reps: Int
    var load: LoadView?
}

struct WeekSetsView: Codable, Equatable {
    /// 1-based. The deload goes by its name instead.
    var number: Int
    var deload: Bool
    var sets: Int
}

/// The slot's day at another length, or as it's planned. A look only: nothing is saved.
struct DayFitView: Codable, Equatable {
    /// The length asked for, so that an answer to another choice can be told from this one's. Nil: as it's planned.
    var minutes: Int?
    var blocks: [DayFitBlockView]
    /// What moves to quests, by title.
    var overflow: [String]
}

struct DayFitBlockView: Codable, Equatable {
    /// What the part is called, "Main lifts".
    var label: String
    var minutes: Int
    var slots: [DayFitSlotView]
}

struct DayFitSlotView: Codable, Equatable {
    var name: String
    var superset: Bool
    /// "3 × 5–8", the first week's sets. A lift's only.
    var sets: Int?
    var reps: String?
}

// MARK: - The block, with nothing selected

struct BlockOverviewScreen: Codable, Equatable {
    /// Nil without a block.
    var block: BlockOverviewView?
}

/// The block running now, around its trips.
struct BlockOverviewView: Codable, Equatable {
    var kind: String
    var start: String
    var end: String
    var headline: String
    var reasons: [String]
    /// How sure the plan is, when there's little to go on.
    var confidence: String?
    /// What it favours or holds back, in the engine's whole sentences, and with no score. Empty: no card.
    var priorities: [PriorityView]
    var deloadReason: String?
    var calendar: [CalendarWeekView]
}

/// Seven days, counted from the block's first.
struct CalendarWeekView: Codable, Equatable {
    /// "W3". Nil for the deload, which goes by its name, and for a row that only runs on from the one above.
    var number: Int?
    var deload: Bool
    var days: [CalendarDayView]
}

struct CalendarDayView: Codable, Equatable {
    var day: String
    var inBlock: Bool
    var trained: Bool
    var training: Bool
    var vacation: Bool
    var deload: Bool
    var checkIn: Bool
    var today: Bool
}

// MARK: - The next block beside this one

struct NextBlockColumnScreen: Codable, Equatable {
    /// "starts", on `start`, for one that's planned, or "offered". Nil with none to show: no column.
    var title: String?
    var start: String?
    var block: NextBlockColumnView?
    /// "Plan It…": it's offered, and not planned yet.
    var canPlan: Bool
}

struct NextBlockColumnView: Codable, Equatable {
    /// What the kind of block is called, "Training block", and its split.
    var kind: String
    var split: String
    /// "4 weeks + deload", or without one.
    var loadingWeeks: Int
    var deload: Bool
    var headline: String
    /// "Why?"
    var reasons: [String]
    var confidence: String?
    /// Its days as Plan's cards have them, none of them next.
    var days: [PlanDayCard]
}

// MARK: - The desk's facts as views

extension DeskView {
    /// The mesocycle `desk` was made of: the one running now as its trips leave it.
    init(
        _ mesocycle: Mesocycle, desk: ProgramDeskFacts, starts: Day?, editable: Bool, heat: PlanHeatView?,
        scheduledToday: Bool, unit: WeightUnit
    ) throws(LiftCoreError) {
        let block = mesocycle.block
        var days: [DeskDayView] = []
        for day in desk.days { days.append(try DeskDayView(day, scheduledToday: scheduledToday, unit: unit)) }
        self.init(
            mesocycleID: mesocycle.id.uuidString, kind: block.kind.label, split: mesocycle.split.label, start: block.start.iso,
            end: block.end.iso, minutes: mesocycle.minutesPerSession, headline: mesocycle.rationale.headline,
            deloadReason: block.deloadReason, starts: starts?.iso, editable: editable, weeks: desk.weeks.map(DeskWeekView.init), days: days,
            order: desk.order.map(\.uuidString), heat: heat)
    }
}

extension DeskWeekView {
    fileprivate init(_ week: ProgramDeskFacts.Week) {
        let state: String? =
            switch week.state {
            case .now: "now"
            case .done: "done"
            case .deload: "deload"
            case .heaviest: "heaviest"
            case nil: nil
            }
        let kind =
            switch week.week {
            case .loading: "week"
            case .deload: "deload"
            case .before: "before"
            case .after: "after"
            }
        self.init(
            kind: kind, number: week.number, start: week.range.start.iso, end: week.range.end.iso, state: state, load: week.load,
            current: week.isNow, done: week.isDone)
    }
}

extension DeskDayView {
    fileprivate init(_ day: ProgramDeskFacts.DeskDay, scheduledToday: Bool, unit: WeightUnit) throws(LiftCoreError) {
        let comesNext = day.weeks.contains(where: \.isNext)
        var rows: [DeskLiftView] = []
        for lift in day.lifts { rows.append(try DeskLiftView(lift, unit: unit)) }
        self.init(
            dayID: day.id.uuidString, name: day.name, lifts: day.lifts.count, workSets: day.workSets, minutes: day.minutes,
            mobilityMinutes: day.mobilityMinutes > 0 ? day.mobilityMinutes : nil,
            next: comesNext ? (scheduledToday ? "today" : "next") : nil, nextMinutes: comesNext ? day.nextMinutes : nil,
            weeks: day.weeks.map { DeskDayWeekView(done: $0.done?.iso, next: $0.isNext, missed: $0.missed) }, rows: rows,
            cardio: day.conditioning.map(DeskLineView.init(cardio:)),
            extras: day.extras.map { extra in
                DeskExtraView(
                    label: extra.kind.label, optional: extra.kind.isOptionalExtra,
                    slots: extra.rows.map { DeskLineView(slotID: $0.id.uuidString, name: $0.exercise, summary: nil, short: nil) })
            })
    }
}

extension DeskLineView {
    fileprivate init(cardio row: ProgramRow) {
        self.init(slotID: row.id.uuidString, name: row.exercise, summary: nil, short: nil)
        guard !row.sets.isEmpty else { return }
        summary = row.sets
        short = row.sets.components(separatedBy: " · ").first
    }
}

extension DeskLiftView {
    fileprivate init(_ lift: ProgramDeskFacts.Lift, unit: WeightUnit) throws(LiftCoreError) {
        var cells: [DeskCellView] = []
        for cell in lift.cells { cells.append(try DeskCellView(cell, of: lift, unit: unit)) }
        self.init(
            slotID: lift.id.uuidString, exerciseID: lift.exercise.id, name: lift.row.exercise,
            pair: lift.row.superset.isEmpty ? nil : lift.row.superset, aside: lift.row.setAside, bars: lift.volume,
            score: lift.score.map(Int.init(whole:)), estimate: nil, cells: cells)
        if let estimate = lift.estimateKg { self.estimate = try LoadView(kg: estimate, basis: .external, unit: unit) }
    }
}

extension DeskCellView {
    fileprivate init(_ cell: ProgramLayout.LedgerCell, of lift: ProgramDeskFacts.Lift, unit: WeightUnit) throws(LiftCoreError) {
        let state =
            switch cell.state {
            case .done: "done"
            case .next: "next"
            case .planned: "planned"
            case .missed: "missed"
            }
        let styleTag: String? =
            switch cell.style {
            case .restPause: "pause"
            case .dropSet: "drop"
            case nil: nil
            }
        self.init(
            state: state, sets: cell.sets, reps: cell.reps, load: try LoadView(shown: cell.loadKg, of: lift.exercise, unit: unit), seconds: nil,
            ratings: cell.ratings.map(\.rawValue), style: cell.style?.label, styleTag: styleTag,
            change: try cell.change(unit: unit).map { change throws(LiftCoreError) in try ChangeView(change, unit: unit) },
            share: try LiveSessionBuilder.finite(cell.share(ofEstimateKg: lift.estimateKg, basis: lift.exercise.loadBasis)))
        if load == nil { seconds = cell.seconds }
    }
}

extension LoadView {
    /// A load where one that isn't there is left out, not picked: nil too for an exercise that takes none.
    fileprivate init?(shown kg: Double?, of exercise: Exercise, unit: WeightUnit) throws(LiftCoreError) {
        guard let kg, exercise.loadBasis.showsLoad else { return nil }
        try self.init(kg: kg, basis: exercise.loadBasis, unit: unit)
    }
}

extension ChangeView {
    fileprivate init(_ change: ProgramLayout.LedgerChange, unit: WeightUnit) throws(LiftCoreError) {
        switch change {
        case .same: self.init(same: true, more: false, amount: nil)
        case .by(let amount): self.init(same: false, more: amount > 0, amount: try LoadView(.external(abs(amount)), unit: unit))
        }
    }
}

// MARK: - The inspector's

extension SlotView {
    /// `current` is the block running now, where the next session's targets mean something.
    init(
        _ slot: SlotPlan, day: PlannedDay, of mesocycle: Mesocycle, current: Bool, editable: Bool, all: Bool, refit: DayFitView,
        in snapshot: LiftSnapshot, zone: TimeZone
    ) throws(LiftCoreError) {
        let exercise = snapshot.catalog.resolve(slot.exerciseID)
        let unit = snapshot.gym.unit
        let facts = SlotFacts.of(slot, day: day, of: mesocycle, current: current, in: snapshot)
        self.init(
            exerciseID: exercise.id, name: exercise.name, dayName: day.name, kindLine: exercise.kindLine, next: nil,
            reason: slot.reason ?? ProgramRows.defaultReason(slot.role), aside: snapshot.settings.avoid.contains(exercise.id), lift: slot.isLift,
            estimate: nil, weeks: [], reps: nil, styleLine: nil, fastLine: nil, rest: nil, filler: nil, partners: [],
            canSwap: slot.isLift && editable, swaps: [], moreSwaps: false, refit: refit, facts: ExerciseFactsView(exercise))
        if let next = facts.next {
            self.next = SlotNextView(
                today: next.today, sets: next.sets, reps: next.reps, load: try LoadView(shown: next.loadKg, of: exercise, unit: unit))
        }
        guard slot.isLift else { return }
        estimate = try EstimateView(ExercisePage(exercise, snapshot: snapshot, timeZone: zone), unit: unit)
        let weeks = ProgramLayout.setsByWeek(
            slot, block: mesocycle.block, styles: snapshot.slotStyles(for: day, of: mesocycle)[slot.id] ?? [:])
        let reps = slot.repRange.label
        self.weeks = weeks.enumerated().map { WeekSetsView(number: $0.offset + 1, deload: $0.element.isDeload, sets: $0.element.sets) }
        self.reps = reps
        styleLine = ProgramLayout.styleLine(weeks, reps: reps)
        fastLine = FastSets.line(slot)
        (rest, filler, partners) = (facts.rests.seconds, facts.rests.filler?.name, facts.rests.partners.map(\.name))
        guard editable else { return }
        let fits = snapshot.swapCandidates(for: slot.exerciseID)
        swaps = fits.prefix(all ? 20 : 3).map(SubstituteView.init)
        moreSwaps = fits.count > 3
    }
}

extension DayFitView {
    /// The day as its session would run it at `minutes`, or as it's planned. Nothing to show when it can't be fitted.
    init(_ day: PlannedDay, of mesocycle: Mesocycle, minutes: Int?, in snapshot: LiftSnapshot) {
        let fitted = if let minutes { snapshot.refitted(day, of: mesocycle, minutes: minutes) } else { day }
        guard let shown = fitted.map({ snapshot.shown($0, minutes: minutes ?? mesocycle.minutesPerSession) }) else {
            self.init(minutes: minutes, blocks: [], overflow: [])
            return
        }
        self.init(
            minutes: minutes,
            blocks: shown.blocks.map { block in
                DayFitBlockView(
                    label: block.kind.label, minutes: block.minutes,
                    slots: block.slots.map {
                        DayFitSlotView(
                            name: snapshot.catalog.resolve($0.exerciseID).name, superset: $0.supersetGroup != nil,
                            sets: $0.isLift ? $0.sets(week: 0) : nil, reps: $0.isLift ? $0.repRange.label : nil)
                    })
            }, overflow: shown.overflow.map(\.title))
    }
}

// MARK: - The overview's

extension BlockOverviewView {
    init(_ mesocycle: Mesocycle, calendar: [ProgramLayout.CalendarWeek]) {
        let block = mesocycle.block
        self.init(
            kind: block.kind.label, start: block.start.iso, end: block.end.iso, headline: mesocycle.rationale.headline,
            reasons: mesocycle.rationale.reasons, confidence: mesocycle.rationale.confidence,
            priorities: mesocycle.weighedPriorities.map { PriorityView(label: $0.label, reason: $0.reason, less: $0.emphasis < 0, score: nil) },
            deloadReason: block.deloadReason, calendar: calendar.map(CalendarWeekView.init))
    }
}

extension CalendarWeekView {
    fileprivate init(_ week: ProgramLayout.CalendarWeek) {
        let number: Int? = if case .loading(let index) = week.week { index + 1 } else { nil }
        self.init(number: number, deload: week.week == .deload, days: week.days.map(CalendarDayView.init))
    }
}

extension CalendarDayView {
    fileprivate init(_ day: ProgramLayout.CalendarDay) {
        self.init(
            day: day.day.iso, inBlock: day.inBlock, trained: day.trained, training: day.training, vacation: day.vacation,
            deload: day.week.isDeload, checkIn: day.checkIn, today: day.isToday)
    }
}

// MARK: - The next block's

extension NextBlockColumnView {
    init(_ mesocycle: Mesocycle, heat: PlanHeatView?, snapshot: LiftSnapshot, catalog: ExerciseCatalog) {
        let (block, rationale) = (mesocycle.block, mesocycle.rationale)
        self.init(
            kind: block.kind.label, split: mesocycle.split.label, loadingWeeks: block.loadingWeeks, deload: block.deloadRange != nil,
            headline: rationale.headline, reasons: rationale.reasons, confidence: rationale.confidence,
            days: mesocycle.days.map { PlanDayCard($0, of: mesocycle, next: false, heat: heat, snapshot: snapshot, catalog: catalog) })
    }
}
