import SystemCore

/// How a day is said within a sentence ("Same as yesterday"): by its name when it's today or the day
/// before, and otherwise by its date, which is the screen's to write.
public enum RelativeDay: String, CaseIterable, Sendable {
    case today, yesterday, date

    public init(_ day: Day, today: Day) {
        self =
            switch day.days(until: today) {
            case 0: .today
            case 1: .yesterday
            default: .date
            }
    }
}

/// How a day is said where food is added to it ("Add food to Tuesday"): by its weekday within six days either side, where there's only
/// one of it, and further off by its date. Today needs no saying.
public enum NearDay: String, CaseIterable, Sendable {
    case today, weekday, date

    public init(_ day: Day, today: Day) {
        self =
            switch abs(day.days(until: today)) {
            case 0: .today
            case 1...6: .weekday
            default: .date
            }
    }
}

/// How the day that food is taken to is said ("Moved 2 foods to tomorrow"): by its name when it's today or the day on either side of it,
/// and otherwise by its date.
public enum PlacedDay: String, CaseIterable, Sendable {
    case today, tomorrow, yesterday, date

    public init(_ day: Day, today: Day) {
        self =
            switch day.days(until: today) {
            case -1: .tomorrow
            case 0: .today
            case 1: .yesterday
            default: .date
            }
    }
}
