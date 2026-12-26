import Foundation
import SystemCore

// Today's numbers and the choices in them, for each app that shows the day: where it is in the plan, what's left of it, and its
// week. They're rounded here, so two apps can't round one day apart; the words and the drawing are each app's own.

/// A day's food: what's been eaten by now, and what's logged for later.
public struct DayIntake: Equatable, Sendable {
    public var eaten: Nutrients
    public var later: Nutrients

    public init(eaten: Nutrients, later: Nutrients) {
        self.eaten = eaten
        self.later = later
    }

    /// A day's `entries` by whether they've happened by `now`, with the day's doses taken counted as eaten.
    public init(_ entries: [FoodEntry], doses: [SupplementLog], now: Date) {
        let split = FoodLog(entries, now: now)
        self.init(eaten: Intake.total(split.eaten, doses: doses), later: Intake.total(split.upcoming))
    }

    /// What the day's macros count, on any day: all its food, the food for later included. Food
    /// logged ahead is the plan for the day, and leaving it out would show room the day hasn't got.
    public var counted: Nutrients { eaten + later }
}

/// A tile on Today, for something the person tracks.
public enum Glance: String, CaseIterable, Identifiable, Sendable {
    case weight, water, supplements, lastMeal

    public var id: String { rawValue }

    /// Today's tiles, in their order, each only while what it measures is tracked: `weight` as `WeightGlance.isShown` has it, and
    /// `doses` only on a day with some due.
    public static func shown(weight: Bool, drinks: Bool, doses: Bool, mealTiming: Bool) -> [Glance] {
        allCases.filter { glance in
            switch glance {
            case .weight: weight
            case .water: drinks
            case .supplements: doses
            case .lastMeal: mealTiming
            }
        }
    }
}

/// Where the day is in the plan, or whose targets it has: what the eyebrow says after the date.
public enum TodayPlace: Hashable, Sendable {
    /// Nothing to say but the date.
    case none
    case ownTargets
    case assessment(day: Int, of: Int)
    /// The assessment's targets with no count of its days.
    case assessing
    /// The phase's name, and which of its weeks this is.
    case phase(String, week: Int, of: Int)
    case miniCutMaintenance
    case dietBreak
    case deloadWeek
    case crunch
    case ill
    case vacation

    public init(_ analysis: MacroAnalysis?, today: Day) {
        self = analysis.map { Self.place($0, today: today) } ?? .none
    }

    private static func place(_ analysis: MacroAnalysis, today: Day) -> TodayPlace {
        switch analysis.targets.mode {
        case .own: return .ownTargets
        case .assessment:
            return analysis.assessment.map { .assessment(day: $0.day, of: $0.totalDays) } ?? .assessing
        case .phase:
            guard let phase = analysis.phase else { return .none }
            return .phase(phase.kind.label, week: phase.week(on: today), of: phase.weeks)
        // A managed mini-cut's last week is at maintenance too, but it ends the mini-cut rather than
        // breaking it, and the targets' note says what it's for.
        case .dietBreak: return ManagedPlan.miniCutEnds(analysis.plan, on: today) ? .miniCutMaintenance : .dietBreak
        case .bulkDeload: return .deloadWeek
        case .crunch: return .crunch
        case .illness: return .ill
        case .vacation: return .vacation
        }
    }
}

/// What's left today, as Today's hero has it: calories, then each macro. It counts all the day's food, what's logged for later
/// included, and says how much of that is still to come.
public struct TodayHeroFacts: Hashable, Sendable {
    /// What a number is: left of a target or over it, or without one the day's own, eaten so far or, once some of it is for
    /// later, logged.
    public enum Reading: String, Sendable { case left, over, eaten, logged }

    /// One macro against its target, in whole grams.
    public struct MacroGrams: Hashable, Sendable {
        public enum Kind: String, Sendable { case protein, carbs, fat }

        public var kind: Kind
        /// Left of the target or over it; the day's own without a target.
        public var grams: Int
        /// `left` or `over`; `logged` without a target.
        public var reading: Reading
        /// What's left as it's said aloud, never less than none. Nil without a target.
        public var leftToSay: Int?
        public var target: Int?
        /// How much of the target is counted, 0 to 1: the ruler. 0 without a target.
        public var fraction: Double

        init(_ kind: Kind, counted: Double, target: Double?) {
            self.kind = kind
            leftToSay = target.map { whole(max(0, $0 - counted)) }
            self.target = target.map(whole)
            if let target, target > 0 {
                let left = LeftOfTarget(target, counted: counted)
                grams = left.amount
                reading = left.isOver ? .over : .left
                fraction = share(counted, of: target)
            } else {
                grams = whole(counted)
                reading = .logged
                fraction = 0
            }
        }
    }

    /// Left of the target or over it; the day's own without a target.
    public var calories: Int
    public var reading: Reading
    /// By now.
    public var eaten: Int
    /// Logged for later, once it's enough to round to a calorie.
    public var planned: Int?
    /// Nil without a target to draw a ruler to.
    public var target: Int?
    /// How much of the target is counted, 0 to 1: the ruler. Nil without a target.
    public var fraction: Double?
    /// What the targets say of themselves while they aren't the phase's own, which say nothing the place doesn't.
    public var note: String?
    /// Protein, carbs and fat; protein alone while the other two are off.
    public var macros: [MacroGrams]

    public init(targets: DailyTargets?, intake: DayIntake, showAllMacros: Bool) {
        let counted = intake.counted
        eaten = whole(intake.eaten.kcal)
        planned = worthSaying(intake.later.kcal)
        if let kcal = targets?.kcal {
            let left = LeftOfTarget(kcal, counted: counted.kcal)
            calories = left.amount
            reading = left.isOver ? .over : .left
            target = kcal > 0 ? whole(kcal) : nil
            fraction = kcal > 0 ? share(counted.kcal, of: kcal) : nil
        } else {
            calories = whole(counted.kcal)
            reading = planned == nil ? .eaten : .logged
        }
        note = targets?.noteOnToday
        macros = [MacroGrams(.protein, counted: counted.protein, target: targets?.protein)]
        if showAllMacros {
            macros.append(MacroGrams(.carbs, counted: counted.carbs, target: targets?.carbs))
            macros.append(MacroGrams(.fat, counted: counted.fat, target: targets?.fat))
        }
    }
}

/// The week under way, as Today's card has it: a ruler for each day against its own target, and the week's average day. The
/// numbers are the week desk's (`WeekDesk.board`), so the two never disagree.
public struct WeekCardFacts: Hashable, Sendable {
    /// What the line across the rulers is: nothing to draw one to, one target all week, or each day's own.
    public enum Line: Hashable, Sendable {
        case none
        case one(Int)
        case eachDay
    }

    /// One day's ruler. Its shares are of the ruler's height, 0 to 1, on one scale all week.
    public struct DayRuler: Hashable, Sendable {
        public var day: Day
        public var timing: WeekDay.Timing
        public var eaten: Int
        /// Still to come, once it's enough to round to a calorie.
        public var planned: Int?
        /// Whether anything with calories has been eaten, however little `eaten` rounds to: a day that's over and isn't had
        /// nothing logged.
        public var logged: Bool
        public var target: Int?
        /// What's eaten, over 0 once anything is.
        public var eatenShare: Double
        /// What's eaten and still to come.
        public var totalShare: Double
        /// Where the target's line goes.
        public var targetShare: Double?

        init(_ day: WeekDay, top: Double) {
            self.day = day.day
            timing = day.timing
            eaten = whole(day.eaten.kcal)
            planned = worthSaying(day.ahead.kcal)
            logged = day.eaten.kcal > 0
            eatenShare = share(day.eaten.kcal, of: top)
            totalShare = share(day.total.kcal, of: top)
            if let kcal = day.target?.kcal, kcal > 0 {
                target = whole(kcal)
                targetShare = share(kcal, of: top)
            }
        }
    }

    /// The week's average day, over the days that say something (`WeekAverage`).
    public struct Average: Hashable, Sendable {
        public var kcal: Int
        /// How many of its days are over and logged, and how many still planned.
        public var logged: Int
        public var planned: Int
        public var protein: Int
        /// The same days' own protein targets, averaged. Nil without any.
        public var proteinTarget: Int?

        init(_ average: WeekAverage) {
            kcal = whole(average.kcal)
            logged = average.logged
            planned = average.planned
            protein = whole(average.protein)
            proteinTarget = average.proteinTarget.flatMap { $0 > 0 ? whole($0) : nil }
        }
    }

    public var line: Line
    /// Monday to Sunday.
    public var days: [DayRuler]
    /// Nil until a day says something.
    public var average: Average?

    public init(_ board: WeekBoard) {
        days = board.days.map { DayRuler($0, top: board.scaleTop) }
        let targets = Set(days.compactMap(\.target))
        if let target = targets.first {
            line = targets.count == 1 ? .one(target) : .eachDay
        } else {
            line = .none
        }
        average = board.average.map(Average.init)
    }
}

/// What's left of a target, or how far past it the day is, as a whole number. A part of one past is over, though it rounds to 0.
struct LeftOfTarget {
    let amount: Int
    let isOver: Bool

    init(_ target: Double, counted: Double) {
        let left = target - counted
        amount = whole(abs(left))
        isOver = left < 0
    }
}

/// A number as a person reads it.
private func whole(_ value: Double) -> Int { Int(whole: value) }

/// Food still to come in whole calories, once there's half of one: less would be said as 0.
private func worthSaying(_ kcal: Double) -> Int? { kcal >= 0.5 ? whole(kcal) : nil }

/// A part of a ruler, 0 to 1; 0 where there's nothing to measure it by.
func share(_ value: Double, of whole: Double) -> Double {
    let share = value / whole
    return share.isFinite ? min(1, max(0, share)) : 0
}
