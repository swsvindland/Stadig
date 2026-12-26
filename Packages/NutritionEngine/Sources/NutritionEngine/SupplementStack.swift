import Foundation

/// What a person keeps: the supplements being taken and those paused, in the order they came (`MacroReading.supplements` has them by name).
/// The stack is everything kept, paused included, so a paused one is never "None".
public struct SupplementStack: Hashable, Sendable {
    /// Being taken.
    public let active: [Supplement]
    /// Kept with their history but not being taken.
    public let paused: [Supplement]

    public init(_ all: [Supplement]) {
        active = all.filter { !$0.paused }
        paused = all.filter(\.paused)
    }

    public var count: Int { active.count + paused.count }

    /// The times of day the stack's doses are at, morning first: the ones a reminder can be for.
    public var timesInUse: [DoseTime] { DoseTime.allCases.filter { time in active.contains { $0.doses.contains { $0.time == time } } } }

    public var summary: StackSummary { StackSummary(all: count, paused: paused.count) }
}

/// How big the stack is, in words.
public struct StackSummary: Hashable, Sendable {
    public var all: Int
    public var paused: Int

    public init(all: Int, paused: Int) {
        self.all = all
        self.paused = paused
    }

    /// For the Settings row: "None", "3", or "3, all paused".
    public var countLabel: String {
        guard all > 0 else { return "None" }
        return paused == all ? "\(all), all paused" : "\(all)"
    }

    /// The same for the Plan card's header, which lists only what's being taken, so it says how many are
    /// paused too: "3 in your stack, 1 paused". Nil when there's no stack.
    public var label: String? {
        guard all > 0 else { return nil }
        let count = "\(all) in your stack"
        if paused == 0 { return count }
        return count + (paused == all ? ", all paused" : ", \(paused) paused")
    }
}
