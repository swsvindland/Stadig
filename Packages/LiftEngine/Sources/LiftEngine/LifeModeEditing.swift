import ExerciseLibrary
import Foundation
import SystemCore

/// The life modes an Add menu offers, each with the period its editor opens on.
public enum LifeModeChoice: String, CaseIterable, Identifiable, Sendable {
    case vacation, crunch, injury, illness

    public var id: String { rawValue }

    /// The choice a period of this kind was made from.
    public init(_ kind: LifeModeKind) {
        self =
            switch kind {
            case .vacation: .vacation
            case .crunch: .crunch
            case .injury: .injury
            case .illness: .illness
            }
    }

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

    /// With an exercise its injury rules out allowed, or one it allows set aside again: the same override
    /// the injury's own list makes. Nil for a period that's no injury.
    public func togglingOverride(for exercise: Exercise) -> LifeModePeriod? {
        guard case .injury(var injury) = kind else { return nil }
        injury.toggleOverride(for: exercise)
        var period = self
        period.kind = .injury(injury)
        return period
    }
}

extension Injury {
    /// The strength exercises it sets aside, as the editor counts them.
    public func setAside(from catalog: ExerciseCatalog) -> [Exercise] { catalog.of(kind: .strength).filter { excludes($0) } }

    /// A row of its own list of exercises.
    public struct Listed: Sendable {
        public var exercise: Exercise
        /// How hard it loads the joints that hurt; empty for one taken out by hand that loads none of them.
        public var loads: [JointLoad]
        /// Set aside; else allowed.
        public var out: Bool
    }

    /// What a tap in the list asks for: an exercise set aside, or allowed. A draft of an injury holds these and not the lists they end up
    /// in: an exercise's own page can change those while the draft is open, or waiting to be saved again.
    public struct Change: Hashable, Sendable {
        public var exerciseID: String
        /// Set aside; else allowed.
        public var out: Bool

        public init(exerciseID: String, out: Bool) {
            self.exerciseID = exerciseID
            self.out = out
        }
    }

    /// With each exercise in `changes` as they have it, and every other as it was.
    public func applying(_ changes: [Change]) -> Injury {
        var injury = self
        for change in changes { injury.toggleOverride(for: change.exerciseID, currentlyExcluded: !change.out) }
        return injury
    }

    /// `changes` with a tap on `exercise` in the list as they leave it. An exercise has one change, the last that was asked for.
    public func tapping(_ exercise: Exercise, after changes: [Change]) -> [Change] {
        let tapped = Change(exerciseID: exercise.id, out: !applying(changes).excludes(exercise))
        return changes.filter { $0.exerciseID != exercise.id } + [tapped]
    }

    /// The strength exercises it touches or that were taken out by hand, by name search, in library order.
    public func exercises(in catalog: ExerciseCatalog, matching query: String) -> [Listed] {
        catalog.of(kind: .strength)
            .filter { affects($0) || removed.contains($0.id) }
            .filter { ExerciseSearch.names($0, query) }
            .map { exercise in
                Listed(exercise: exercise, loads: exercise.joints.filter { joints.contains($0.joint) }, out: excludes(exercise))
            }
    }
}
