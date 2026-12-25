import SystemCore

/// What a finished session's detail decides before any words.
public enum SessionDetailFacts {
    /// What a set is marked with in its exercise's list.
    public enum Badge: Hashable, Sendable {
        case warmup, fast
        /// Counted from 1 over the sets that count as work, as the session numbers them.
        case number(Int)
    }

    public static func badge(_ index: Int, in sets: [LoggedSet]) -> Badge {
        switch sets[index].kind {
        case .warmup: .warmup
        case .fast: .fast
        default: .number(sets[...index].count(where: \.kind.countsAsWork))
        }
    }

    /// Whether a summary offers every set: with lifting, a sauna or a mobility test to list. A session of cardio alone has nothing its
    /// summary doesn't say.
    public static func offersEverySet(_ record: SessionRecord) -> Bool {
        !record.exercises.isEmpty || !(record.heat ?? []).isEmpty || !record.tests.isEmpty
    }

    /// The word for an energy of 1 to 5, counted from 0. A number off the scale takes its nearest end.
    public static func energyIndex(_ energy: Int) -> Int { min(max(energy, 1), 5) - 1 }

    /// The word for a soreness of 0 to 3. A number off the scale takes its nearest end.
    public static func sorenessIndex(_ soreness: Int) -> Int { min(max(soreness, 0), 3) }
}
