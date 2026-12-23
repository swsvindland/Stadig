import ExerciseLibrary
import SystemCore

/// The life modes an Add menu offers, each with the period its editor opens on.
public enum LifeModeChoice: String, CaseIterable, Identifiable, Sendable {
    case vacation, crunch, injury, illness

    public var id: String { rawValue }

    /// A new period as its editor opens: a vacation a week from `today` for a week; a crunch from today for a
    /// week, with the default dials; an injury (no part yet, mild) or a head cold from today, open-ended.
    public func newPeriod(today: Day, app: AppID) -> LifeModePeriod {
        // The length an editor gives a period that has no end yet.
        let lastDay = LifeModePeriod.defaultDays - 1
        return switch self {
        case .vacation: LifeModePeriod(kind: .vacation, start: today.adding(days: 7), end: today.adding(days: 7 + lastDay), createdBy: app)
        case .crunch: LifeModePeriod(kind: .crunch(CrunchDials()), start: today, end: today.adding(days: lastDay), createdBy: app)
        case .injury: LifeModePeriod(kind: .injury(Injury(parts: [], severity: .mild)), start: today, createdBy: app)
        case .illness: LifeModePeriod(kind: .illness(.aboveNeck), start: today, createdBy: app)
        }
    }

    /// Crunch mode's "Free per session" choices in minutes, 0 for none.
    public static let crunchMinutes = [0, 15, 20, 30, 45]
}

extension LifeModePeriod {
    /// Whether "End it now" applies: the period has started and hasn't ended. One still to come has nothing to
    /// end; deleting it calls it off.
    public func canEnd(today: Day) -> Bool { start <= today && (end.map { $0 >= today } ?? true) }

    /// What ending a period now does to it.
    public enum Ending: Hashable, Sendable {
        /// The period to save, with its end.
        case ends(LifeModePeriod)
        /// It's called off: deleted.
        case callsOff
    }

    /// Ends a period yesterday, so today is back to normal. No range ends before it starts, so one that started
    /// today is called off, except an injury or illness: that keeps today, and the ramp or the lighter week back
    /// follows from tomorrow.
    public func ending(today: Day) -> Ending {
        var period = self
        let yesterday = today.adding(days: -1)
        if period.start <= yesterday {
            period.end = yesterday
            return .ends(period)
        }
        switch period.kind {
        case .injury, .illness:
            period.end = period.start
            return .ends(period)
        case .vacation, .crunch:
            return .callsOff
        }
    }
}

extension Injury {
    /// The strength exercises it sets aside, as the editor counts them.
    public func setAside(from catalog: ExerciseCatalog) -> [Exercise] { catalog.of(kind: .strength).filter { excludes($0) } }
}
