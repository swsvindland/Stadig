import Foundation

/// What a running fast shows outside the app, on a Lock Screen or in a notification that stays: how long, the phase, the goal.
public struct FastFace: Hashable, Sendable {
    public var start: Date
    public var goalEnd: Date
    public var phase: FastPhase
    /// The next phase and when it begins; nil in the last one.
    public var next: FastPhase?
    public var nextAt: Date?

    public init(_ status: FastStatus) {
        start = status.fast.start
        goalEnd = status.fast.goalEnd
        phase = status.phase
        next = status.phase.next
        nextAt = status.nextPhaseAt
    }

    /// From when it's out of date, with the app closed: the next phase, or the next meal logged for later, which ends the fast. Nil when
    /// neither is ahead.
    public func staleDate(nextMeal: Date?) -> Date? { [nextAt, nextMeal].compactMap { $0 }.min() }
}
