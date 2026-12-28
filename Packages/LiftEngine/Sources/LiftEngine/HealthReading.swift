import Foundation
import SystemCore

/// How often Stadig Lift reads the phone's health data, how far back, and how long a reading counts.
public enum HealthWindows {
    /// Workouts other apps saved, in days back.
    public static let workoutDays = 60
    /// Nights, heart rate variability and resting heart rate: long enough to know what's usual for the person.
    public static let recoveryDays = 42
    /// How long a body fat counts.
    public static let bodyFatDays = 14

    /// Whether it's to be read again, on a return to the app: ten minutes after the last time.
    public static func isDue(last: Date?, now: Date) -> Bool {
        if let last, now.timeIntervalSince(last) < 10 * 60 { return false }
        return true
    }

    /// A body fat, while it's recent enough to count.
    public static func bodyFat(_ percent: Double, on date: Date, now: Date) -> Double? {
        date > now.addingTimeInterval(-Double(bodyFatDays) * 86_400) ? percent : nil
    }

    /// The first day of steps to read: far enough back for the usual count before the current phase began.
    public static func stepsSince(_ state: LiftState?, today: Day) -> Day {
        state?.stepsNeededSince ?? today.adding(days: -56)
    }
}

/// Workouts between the app and the phone's health data: which of another app's come in, and which session goes out.
public enum HealthWorkouts {
    /// The workouts other apps saved that aren't in the log yet, as records of it. Each is stamped with when it happened, so a delete made
    /// here afterwards is newer than every later import of it and the workout stays deleted.
    public static func newWorkouts(_ outside: [ActivityLog], known: [ActivityLog]) -> [ActivityRecord] {
        let known = Set(known.compactMap(healthID))
        return outside.filter { log in healthID(log).map { !known.contains($0) } ?? false }
            .map { ActivityRecord(log: $0, updatedAt: $0.start) }
    }

    /// The id it has in the phone's health data, for one that came from there.
    public static func healthID(_ log: ActivityLog) -> UUID? {
        if case .health(let id, _) = log.source { return id }
        return nil
    }

    /// Whether a finished session is saved to the phone's health data from here: with saving on, and unless a watch did it.
    public static func saves(_ record: SessionRecord, on: Bool, byWatch: Bool) -> Bool {
        on && record.device != "Watch" && !byWatch
    }
}
