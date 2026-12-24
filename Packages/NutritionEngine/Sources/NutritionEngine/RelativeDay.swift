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
