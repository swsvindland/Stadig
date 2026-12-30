/// How things stand between an app and Health Connect on this phone, from what the phone answers and what the person chose. HealthBridge has
/// iOS's (`HealthConnection`, `TrainingHealthConnection`), which only knows what may be saved: Apple Health never says what may be read. Health
/// Connect does, kind by kind, so this names what isn't allowed.
public struct HealthStanding: Hashable, Sendable {
    public enum Availability: String, CaseIterable, Sendable {
        case available
        /// Not installed, or too old.
        case missing
        /// The phone can't have it.
        case unavailable
    }

    /// What's asked for, in the order the person is told of it.
    public enum Kind: String, CaseIterable, Sendable {
        case weight, bodyFat, sleep, hrv, restingHeartRate, vo2Max, steps, workouts, heartRate, distance
        case saveWorkouts, saveBodyFat

        public var isRead: Bool { self != .saveWorkouts && self != .saveBodyFat }
    }

    public enum State: String, CaseIterable, Sendable {
        case unavailable, missing
        /// The person's choice in the app, whatever is still allowed.
        case disconnected
        /// Nothing is allowed: never asked for, or asked for and turned down (or taken back since).
        case notAsked, refused
        /// Sessions may be saved, or something else may but not that.
        case connected, savingOff
    }

    public let state: State
    /// What would be read or saved and isn't allowed, in `Kind`'s order, but for the sessions, which the state is about. Empty unless something
    /// is allowed: until then the state says it all.
    public let notAllowed: [Kind]

    /// Nil when it can't be told: the phone didn't answer (`availability` or `granted` is nil), which isn't news about the person, so what
    /// was known stands. A choice to disconnect holds without an answer.
    public init?(availability: Availability?, granted: Set<Kind>?, asked: Bool, choice: HealthChoice) {
        var notAllowed: [Kind] = []
        if availability == .unavailable {
            state = .unavailable
        } else if choice.isDisconnected {
            state = .disconnected
        } else if availability == .missing {
            state = .missing
        } else if availability == nil {
            return nil
        } else if let granted {
            if granted.isEmpty {
                state = asked ? .refused : .notAsked
            } else {
                state = granted.contains(.saveWorkouts) ? .connected : .savingOff
                notAllowed = Kind.allCases.filter { $0 != .saveWorkouts && !granted.contains($0) }
            }
        } else {
            return nil
        }
        self.notAllowed = notAllowed
    }
}
