import Foundation

/// How long since the last meal, or into a fast, as a widget says it at a moment.
public struct FastReading: Hashable, Sendable {
    public enum Kind: String, CaseIterable, Hashable, Sendable {
        /// Into a fast started on purpose.
        case fasting
        /// Since the last meal.
        case since
    }

    /// The moment it's read at.
    public var date: Date
    public var kind: Kind
    /// What the clock counts from: the fast's start, or the end of the last meal.
    public var from: Date
    /// The fast's goal; nil between meals.
    public var goalHours: Double?

    /// The end of the 3–5 hour band (``GapBand/spaced``), which the time between meals goes toward.
    public static let betweenMealsHours = 5.0

    private var towardHours: Double { goalHours ?? Self.betweenMealsHours }

    /// What the ruler ends at: the goal, or five hours after the meal.
    public var toward: Date { from.addingTimeInterval(towardHours * 3600) }
    public var hours: Double { max(0, date.timeIntervalSince(from) / 3600) }
    /// How far the ruler is filled, full at its end.
    public var progress: Double { min(1, hours / towardHours) }
    /// A phase only for a fast started on purpose: a long gap without one may be meals not logged.
    public var phase: FastPhase? { kind == .fasting ? FastPhase.at(hours: hours) : nil }
    public var symbol: String { phase?.symbol ?? "fork.knife" }

    /// The snapshot, as it was written, at a moment; nil while meal timing is off, or with nothing to count from.
    ///
    /// `over` is when the running fast is over if nobody ends it (``Fasting/overAt(_:nextMeal:)``): from then on it's the time since the
    /// last meal. Without it a forgotten fast goes on counting until the app is opened, as on the iPhone.
    public static func at(_ date: Date, snapshot: MacroSnapshot, over: Date? = nil) -> FastReading? {
        let shown = snapshot.fastShown(at: date)
        guard shown.tracksMealTiming == true else { return nil }
        if let start = shown.fastStart, over.map({ date < $0 }) ?? true {
            return FastReading(date: date, kind: .fasting, from: start, goalHours: shown.fastGoalHours)
        }
        return shown.lastMealEnd.map { FastReading(date: date, kind: .since, from: $0) }
    }

    /// When it changes by itself in the seconds of `horizon` from `now`: now, each new phase and the goal, a meal logged for later, which
    /// ends the fast at its time, and `over`; and every `step` seconds between, for the ruler. Empty with nothing to count from.
    public static func moments(
        from now: Date, horizon: TimeInterval, every step: TimeInterval? = nil, snapshot: MacroSnapshot, over: Date? = nil
    ) -> [Date] {
        guard let from = snapshot.fastStart ?? snapshot.lastMealEnd else { return [] }
        let end = now.addingTimeInterval(horizon)
        var dates = [now]
        if let step { dates += stride(from: 0, to: horizon, by: step).map { now.addingTimeInterval($0) } }
        dates += FastPhase.allCases.map { from.addingTimeInterval($0.startHours * 3600) }
        if let goal = snapshot.fastGoalHours { dates.append(from.addingTimeInterval(goal * 3600)) }
        dates += snapshot.laterDates(after: now, before: end)
        if let over { dates.append(over) }
        return Set(dates.filter { $0 >= now && $0 <= end }).sorted()
    }
}

// The iPhone's words for it, in English. Android has its own for the same kinds.
extension FastReading {
    /// "Fasting", or "Since you ate".
    public var title: String { kind == .fasting ? "Fasting" : "Since you ate" }

    /// "Fat burning", or "Between meals".
    public var phaseTitle: String { phase?.title ?? "Between meals" }

    /// "45m", "14h".
    public var wholeHours: String { hours < 1 ? "\(Int(hours * 60))m" : "\(Int(hours))h" }

    /// What the ruler ends at: "16 h goal", or "Toward 5 h".
    public var towardTitle: String { goalHours.map { "\(Int($0)) h goal" } ?? "Toward \(Int(Self.betweenMealsHours)) h" }

    /// "Fasting 14h · fat burning", or "3h since you ate", for the inline family.
    public var line: String { phase.map { "Fasting \(wholeHours) · \($0.title.lowercased())" } ?? "\(wholeHours) since you ate" }

    /// The same for VoiceOver: "Fasting 14h, fat burning".
    public var sentence: String { phase.map { "Fasting \(wholeHours), \($0.title.lowercased())" } ?? "\(wholeHours) since you ate" }
}
