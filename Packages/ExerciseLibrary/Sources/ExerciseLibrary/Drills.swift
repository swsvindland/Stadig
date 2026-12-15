import Foundation
import SystemCore

/// The non-strength parts of a session: mobility drills and band work, stretches, conditioning and heat.
public enum Drills {
    /// Mobility drills for a target, those aimed mainly at it first, in library order otherwise.
    public static func mobility(for target: MobilityTarget, in catalog: [Exercise], availability: Availability?) -> [Exercise] {
        let drills = catalog.filter { $0.kind == .mobility && $0.mobilityTargets.contains(target) && allows(availability, $0) }
        return drills.filter { $0.mobilityTargets.first == target } + drills.filter { $0.mobilityTargets.first != target }
    }

    /// The shoulder band and cable moves from the warm-ups, in library order: what an upper-body day's mobility
    /// block borrows to open the shoulders after pressing.
    public static func bandWork(in catalog: [Exercise], availability: Availability?) -> [Exercise] {
        catalog.filter {
            $0.kind == .warmup && $0.mobilityTargets.contains(.shoulders) && ($0.equipment == .band || $0.equipment == .cable)
                && allows(availability, $0)
        }
    }

    /// Static stretches for the muscles trained, in the order the muscles are given: stretches that
    /// target a muscle directly come before those that reach it secondarily.
    public static func stretches(for muscles: [Muscle], in catalog: [Exercise]) -> [Exercise] {
        let stretches = catalog.filter { $0.kind == .stretch }
        var result: [Exercise] = []
        var seen = Set<String>()
        for primary in [true, false] {
            for muscle in muscles {
                for stretch in stretches where !seen.contains(stretch.id) {
                    let weight = stretch.weight(of: muscle)
                    if primary ? weight >= 1 : weight > 0 {
                        result.append(stretch)
                        seen.insert(stretch.id)
                    }
                }
            }
        }
        return result
    }

    /// Conditioning work the place allows, optionally only steady or only intervals, in library order.
    public static func conditioning(in catalog: [Exercise], availability: Availability?, style: ConditioningSpec.Style?) -> [Exercise] {
        catalog.filter { exercise in
            guard exercise.kind == .conditioning, let spec = exercise.conditioning, allows(availability, exercise) else { return false }
            return style.map { spec.style == $0 } ?? true
        }
    }

    /// The steady entry on the same equipment that `allowed` accepts, the gentlest on the body first: what an
    /// interval piece falls back to when it isn't the day for intervals. Nil for an entry that's already steady.
    public static func steadyTwin(of exercise: Exercise, in catalog: [Exercise], where allowed: (Exercise) -> Bool) -> Exercise? {
        guard exercise.conditioning?.style == .intervals else { return nil }
        return catalog.enumerated()
            .filter { _, other in
                other.kind == .conditioning && other.conditioning?.style == .steady && other.equipment == exercise.equipment && allowed(other)
            }
            .min { a, b in
                a.element.fatigue.systemic != b.element.fatigue.systemic
                    ? a.element.fatigue.systemic < b.element.fatigue.systemic : a.offset < b.offset
            }?.element
    }

    /// Heat after training the place has: the sauna first, then the steam room.
    public static func recovery(in catalog: [Exercise], availability: Availability?) -> [Exercise] {
        catalog.filter { $0.kind == .recovery && allows(availability, $0) }
    }

    private static func allows(_ availability: Availability?, _ exercise: Exercise) -> Bool {
        availability?.allows(exercise) ?? true
    }
}
