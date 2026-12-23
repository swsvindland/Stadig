import ExerciseLibrary
import Foundation
import SystemCore

/// What an exercise can be swapped for in the session: the same movement first, filtered by the gym and
/// injuries; a search looks through the gym's strength exercises, or for a cardio piece its cardio. A cardio
/// piece's own kind comes first: the nearest thing to a machine's steady piece is the same machine's intervals,
/// and someone who can't have the one isn't asking for the other.
public enum SwapOptions {
    public static func options(
        for current: Exercise, query: String, catalog: ExerciseCatalog, availability: Availability, injuries: [Injury], avoid: Set<String>
    ) -> [Exercise] {
        guard query.isEmpty else {
            let kind: ExerciseKind = current.kind == .conditioning ? .conditioning : .strength
            let allowed = InjuryFilter.allowed(catalog.of(kind: kind).filter { availability.allows($0) }, injuries: injuries)
            return Array(ExerciseSearch.search(allowed, query).prefix(30))
        }
        let best = Substitutions.candidates(
            for: current, in: catalog.all, availability: availability, injuries: injuries, avoid: avoid, limit: .max)
        guard let style = current.conditioning?.style else { return Array(best.prefix(20)) }
        return Array((best.filter { $0.conditioning?.style == style } + best.filter { $0.conditioning?.style != style }).prefix(20))
    }
}
