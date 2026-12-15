import ExerciseLibrary
import Foundation
import SystemCore

/// What an exercise can be swapped for in the session: the same movement first, filtered by the gym and
/// injuries; a search looks through the gym's strength exercises, or for a cardio piece its cardio.
public enum SwapOptions {
    public static func options(
        for current: Exercise, query: String, catalog: ExerciseCatalog, availability: Availability, injuries: [Injury], avoid: Set<String>
    ) -> [Exercise] {
        let found =
            query.isEmpty
            ? Substitutions.candidates(
                for: current, in: catalog.all, availability: availability,
                injuries: injuries, avoid: avoid, limit: 20)
            : ExerciseSearch.search(
                InjuryFilter.allowed(
                    catalog.of(kind: current.kind == .conditioning ? .conditioning : .strength).filter { availability.allows($0) }, injuries: injuries
                ),
                query)
        return Array(found.prefix(30))
    }
}
