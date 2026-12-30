import Foundation
import SystemCore

/// What's left today, as a widget says it at a moment: calories, and each macro with a target.
public struct LeftTodayReading: Hashable, Sendable {
    /// What a number says: what's left of a target or over it, or before targets, what's been eaten, which is "logged" with some of it
    /// still to come.
    public enum Kind: String, CaseIterable, Hashable, Sendable {
        case left, over, eaten, logged
    }

    public enum MacroKey: String, CaseIterable, Hashable, Sendable {
        case protein, carbs, fat
    }

    /// One macro's grams: never over, since past its target there's nothing left of it.
    public struct Macro: Hashable, Sendable, Identifiable {
        public var key: MacroKey
        public var kind: Kind
        /// Grams left, never below nothing; before a target, grams eaten.
        public var grams: Int
        /// How much of the target is eaten, past 1 once it's over; nil before one.
        public var fraction: Double?

        public var id: MacroKey { key }
    }

    public var kind: Kind
    /// The number for `kind`: the calories left, over or eaten.
    public var kcal: Int
    public var target: Int?
    /// The day's calories, what's logged for later included.
    public var eaten: Int
    /// How much of the target is eaten, past 1 once it's over; nil before one.
    public var fraction: Double?
    /// What `eaten` says, whatever `kind` is: `eaten`, or `logged` with some still to come.
    public var counted: Kind
    /// Protein always, as before targets it's still eaten; carbs and fat where they have a target.
    public var macros: [Macro]
    /// "Day 5 of 21", "Diet break", "Vacation".
    public var badge: String?
    public var weighedToday: Bool

    /// The snapshot, as it was written, at a moment.
    public init(_ snapshot: MacroSnapshot, at now: Date, calendar: Calendar) {
        let shown = snapshot.current(now: now, calendar: calendar)
        let counted: Kind = shown.hasPlanned(calendar: calendar) ? .logged : .eaten
        // Over by a whole kcal or more (`MacroProgress.isOver`'s rule), so a fraction over never reads "0 over".
        let isOver = (shown.kcalLeft ?? 0) <= -1
        kind = shown.kcalLeft == nil ? counted : isOver ? .over : .left
        kcal = Int(whole: shown.kcalLeft.map { max(0, isOver ? -$0 : $0) } ?? shown.kcal)
        target = shown.kcalTarget.map { Int(whole: $0) }
        eaten = Int(whole: shown.kcal)
        fraction = shown.kcalTarget.map { Self.fraction(shown.kcal, of: $0) }
        self.counted = counted
        func macro(_ key: MacroKey, eaten: Double, target: Double?) -> Macro {
            Macro(
                key: key, kind: target == nil ? counted : .left, grams: Int(whole: target.map { max(0, $0 - eaten) } ?? eaten),
                fraction: target.map { Self.fraction(eaten, of: $0) })
        }
        macros = [macro(.protein, eaten: shown.protein, target: shown.proteinTarget)]
        if let carbs = shown.carbsTarget { macros.append(macro(.carbs, eaten: shown.carbs, target: carbs)) }
        if let fat = shown.fatTarget { macros.append(macro(.fat, eaten: shown.fat, target: fat)) }
        badge = shown.badge
        weighedToday = shown.weighedToday
    }

    private static func fraction(_ eaten: Double, of target: Double) -> Double { target > 0 ? eaten / target : 0 }

    /// When the numbers change by themselves: now, one for each food logged for later today, and a fresh day at midnight.
    public static func moments(from now: Date, snapshot: MacroSnapshot, calendar: Calendar) -> [Date] {
        // The next calendar day, not 24 hours on, which misses midnight or lands before it when the clocks change.
        let midnight = Day(now, calendar: calendar).adding(days: 1).date(calendar: calendar)
        return [now] + snapshot.laterDates(after: now, before: midnight) + [midnight]
    }

    /// All that a widget says on a day with nothing more logged: a reading from the day's start, or from now when it's begun, and one from
    /// each food logged for later whose time changes it.
    public static func through(_ day: Day, now: Date, snapshot: MacroSnapshot, calendar: Calendar) -> [(from: Date, reading: LeftTodayReading)] {
        let start = max(now, day.date(calendar: calendar))
        var readings: [(from: Date, reading: LeftTodayReading)] = []
        for date in moments(from: start, snapshot: snapshot, calendar: calendar).dropLast().sorted() {
            let reading = LeftTodayReading(snapshot, at: date, calendar: calendar)
            if readings.last?.reading != reading { readings.append((date, reading)) }
        }
        return readings
    }
}

// The iPhone's words for it, in English. Android has its own for the same kinds.
extension LeftTodayReading.Kind {
    /// After a number and its unit: "left".
    public var word: String {
        switch self {
        case .left: "left"
        case .over: "over"
        case .eaten: "eaten"
        case .logged: "logged"
        }
    }
}

extension LeftTodayReading {
    /// "1,601": the hero number.
    public func number(locale: Locale) -> String { kcal.formatted(.number.locale(locale)) }

    /// "Left today", "Over today", "Eaten today" (or "Logged today", with some still to come).
    public var eyebrow: String {
        switch kind {
        case .left: "Left today"
        case .over: "Over today"
        case .eaten: "Eaten today"
        case .logged: "Logged today"
        }
    }

    /// Under the number: "kcal of 2,200", "kcal over 2,200", or "kcal" before targets.
    public func ofTarget(locale: Locale) -> String {
        guard let target else { return "kcal" }
        return "kcal \(kind == .over ? "over" : "of") \(target.formatted(.number.locale(locale)))"
    }

    /// "1,601 kcal left", for the inline family and VoiceOver.
    public func line(locale: Locale) -> String { "\(number(locale: locale)) kcal \(kind.word)" }

    /// "1,240 eaten", in the badge's place while there's none.
    public func eatenLine(locale: Locale) -> String { "\(eaten.formatted(.number.locale(locale))) \(counted.word)" }

    /// "74 g protein to go", for the Lock Screen's strip; before a target, the day's badge.
    public var proteinLine: String? {
        guard let protein = macros.first(where: { $0.key == .protein }), protein.kind == .left else { return badge }
        return "\(protein.grams) g protein to go"
    }
}

extension LeftTodayReading.Macro {
    /// "Protein".
    public var name: String {
        switch key {
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        }
    }

    /// "P", beside the grams where there's no room for the name.
    public var letter: String { String(name.prefix(1)) }

    /// "74 g protein left", for VoiceOver.
    public var sentence: String { "\(grams) g \(name.lowercased()) \(kind.word)" }
}
