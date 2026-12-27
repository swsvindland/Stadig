/// Which way the day of the session a widget shows has gone. It's drawn on days of its own, which can be long after the app wrote what it
/// shows, so each drawing asks again.
public enum NextSessionDay: Hashable, Sendable {
    /// There's no day to go by, so it's never past.
    case upNext
    case today
    case next(Day)
    case past

    public init(_ day: Day?, on today: Day) {
        guard let day else {
            self = .upNext
            return
        }
        self = day == today ? .today : day > today ? .next(day) : .past
    }

    /// Whether the sessions counted in the week that began on `weekStart` are still this week's. With no week said, they are.
    public static func weekStands(_ weekStart: Day?, on today: Day) -> Bool {
        guard let weekStart else { return true }
        return today < weekStart.adding(days: 7)
    }

    /// The days from `today` on when what's shown reads another way, in order and `today` first: the session's own, the one after it, and
    /// the next week's first. Between two of them nothing changes, so a widget that can't ask has all it needs from a reading of each.
    public static func changes(day: Day?, weekStart: Day?, from today: Day) -> [Day] {
        let turns = [day, day?.adding(days: 1), weekStart?.adding(days: 7)].compactMap { $0 }.filter { $0 > today }
        return [today] + Set(turns).sorted()
    }
}
