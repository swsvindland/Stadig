/// Which way the day of the session a widget shows has gone. It's drawn on days of its own, which can be long after the app wrote what it
/// shows, so each drawing asks again.
public enum NextSessionDay: Hashable, Sendable {
    /// There's no day to go by, so it's never past.
    case upNext
    case today
    case next(Day)
    case past

    /// `isAway` is whether `day` is one of a trip's. The app names one only on the day itself, and where it's still the day before (a phone
    /// taken there by that trip, say) nobody is told to train on it.
    public init(_ day: Day?, isAway: Bool = false, on today: Day) {
        guard let day else {
            self = .upNext
            return
        }
        self = day == today ? .today : day < today ? .past : isAway ? .upNext : .next(day)
    }

    /// Whether the sessions counted in the week that began on `weekStart` are still this week's. With no week said, they are.
    public static func weekStands(_ weekStart: Day?, on today: Day) -> Bool {
        guard let weekStart else { return true }
        return today < weekStart.adding(days: 7)
    }
}
