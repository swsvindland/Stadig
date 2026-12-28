import Foundation
import SystemCore

// Lifting on a long fast. Stadig Macro publishes a fast while one runs. A strength session a day or
// more into one starts with the liver's glycogen spent and muscle's low, so heavy sets feel harder,
// and there's no protein around it to recover with. Today says so before the session, while
// there's time to eat or go lighter. A deload's lighter sessions are left alone.

public enum FastingTraining {
    /// Hours into a fast from which a heavy session gets a word.
    public static let hours = 24.0
    /// How many recent sessions say when this person usually starts.
    static let recentSessions = 8

    /// When this person usually starts a session on `day`: the median time of day of their last
    /// few, by the clock where they were; nil before the first.
    public static func usualStart(on day: Day, sessions: [SessionRecord], calendar: Calendar = .current) -> Date? {
        let recent = sessions.sorted { $0.start < $1.start }.suffix(recentSessions)
        let minutes = recent.map { session -> Int in
            var clock = Calendar(identifier: .gregorian)
            clock.timeZone = session.timeZoneID.flatMap(TimeZone.init(identifier:)) ?? calendar.timeZone
            let parts = clock.dateComponents([.hour, .minute], from: session.start)
            return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }.sorted()
        guard !minutes.isEmpty else { return nil }
        return day.at(minutes: minutes[minutes.count / 2], calendar: calendar)
    }

    /// The whole hours the word gives a fast at `now`; nil before it's long enough for one, and for a start that's no date. An analysis
    /// made when this was something else has the wrong word, or none.
    public static func hoursSaid(_ fast: PublishedFast?, now: Date) -> Int? {
        // A damaged shared file can hold a start that's no date, and its hours are too many for an Int.
        guard let fast, fast.start.storedMilliseconds != nil else { return nil }
        let into = fast.hours(at: now)
        return into >= hours ? Int(into) : nil
    }

    /// The word for today, when a strength session is planned and not done yet, outside a deload, and
    /// the person is a day or more into a fast now, or will be by their usual start with the fast's
    /// goal still running then.
    public static func note(
        fast: PublishedFast?, next: NextSession?, deload: Bool, trainedToday: Bool, usualStart: Date?, now: Date
    ) -> NextAction? {
        guard let fast, let next, next.scheduledToday, !next.day.strengthSlots.isEmpty, !deload, !trainedToday else { return nil }
        guard fast.start.storedMilliseconds != nil else { return nil }
        let said = hoursSaid(fast, now: now)
        let session = max(now, usualStart ?? now)
        let sessionHours = fast.hours(at: session)
        let byThen = session > now && session < fast.goalEnd && sessionHours >= hours
        guard said != nil || byThen else { return nil }
        let into =
            said.map { "You're \($0) hours into a fast" } ?? "You'll be about \(Int(sessionHours)) hours into a fast by your usual start"
        return NextAction(
            id: "fasting-\(Int(fast.start.timeIntervalSince1970))", kind: .fasting, stat: .vitality, title: "Lifting on a long fast",
            detail:
                "\(into) (Stadig Macro). Stored carbs are low by now, so sets may feel harder, and there's no protein around the session to recover with.",
            action: "Eat a meal with protein an hour or two before, or keep today light: the same lifts, fewer sets.", priority: 8)
    }
}
