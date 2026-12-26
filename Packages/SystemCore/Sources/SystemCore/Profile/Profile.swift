import Foundation

/// The apps in the System. Each owns its own data and publishes summaries for the other.
/// `knowledge` is Stadig Mind and `hub` the hub app, which both left the family: the cases stay
/// because shared containers, iCloud and life modes on people's devices still name them, and they
/// have to go on decoding. Nothing here reads what either published.
public enum AppID: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable, Identifiable {
    case liftTrack, macroTrack, knowledge, hub

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .liftTrack: "Stadig Lift"
        case .macroTrack: "Stadig Macro"
        case .knowledge: "Stadig Mind"
        case .hub: "Stadig"
        }
    }
}

/// What the person wants, stated as outcomes. They never pick a cut or a bulk, or a program; the
/// apps choose from the data.
public enum OutcomeGoal: String, CaseIterable, Codable, Sendable, Identifiable {
    case leaner, biggerAndStronger, stronger, fitter, moreMobile, healthier

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .leaner: "Leaner"
        case .biggerAndStronger: "Bigger and stronger"
        case .stronger: "Stronger"
        case .fitter: "Fitter"
        case .moreMobile: "More mobile"
        case .healthier: "Healthier overall"
        }
    }

    public var detail: String {
        switch self {
        case .leaner: "Lose fat, keep the muscle. Visible abs."
        case .biggerAndStronger: "Build muscle and strength together."
        case .stronger: "Lift more on the big lifts."
        case .fitter: "Better engine for sport, class and life."
        case .moreMobile: "Move freely; loosen what's tight."
        case .healthier: "Feel good, sleep well, keep it sustainable."
        }
    }

    public var symbol: String {
        switch self {
        case .leaner: "figure.core.training"
        case .biggerAndStronger: "figure.strengthtraining.traditional"
        case .stronger: "scalemass.fill"
        case .fitter: "heart.circle.fill"
        case .moreMobile: "figure.flexibility"
        case .healthier: "leaf.fill"
        }
    }

    /// How much each goal pulls a session's time toward each kind of work.
    public var emphasis: GoalEmphasis {
        switch self {
        case .leaner: GoalEmphasis(strength: 0.8, hypertrophy: 1, conditioning: 0.9, mobility: 0.4)
        case .biggerAndStronger: GoalEmphasis(strength: 1, hypertrophy: 1, conditioning: 0.3, mobility: 0.3)
        case .stronger: GoalEmphasis(strength: 1.2, hypertrophy: 0.6, conditioning: 0.2, mobility: 0.3)
        case .fitter: GoalEmphasis(strength: 0.6, hypertrophy: 0.4, conditioning: 1.2, mobility: 0.5)
        case .moreMobile: GoalEmphasis(strength: 0.5, hypertrophy: 0.4, conditioning: 0.4, mobility: 1.2)
        case .healthier: GoalEmphasis(strength: 0.7, hypertrophy: 0.6, conditioning: 0.8, mobility: 0.7)
        }
    }
}

extension OutcomeGoal {
    /// The order the design lays the goals out in, two by two: strength and fitness first.
    public static let cardOrder: [OutcomeGoal] = [.stronger, .fitter, .leaner, .biggerAndStronger, .healthier, .moreMobile]
}

public struct GoalEmphasis: Hashable, Codable, Sendable {
    public var strength: Double
    public var hypertrophy: Double
    public var conditioning: Double
    public var mobility: Double

    public init(strength: Double, hypertrophy: Double, conditioning: Double, mobility: Double) {
        self.strength = strength
        self.hypertrophy = hypertrophy
        self.conditioning = conditioning
        self.mobility = mobility
    }

    public static func combined(_ goals: [OutcomeGoal]) -> GoalEmphasis {
        let list = goals.isEmpty ? [.healthier] : goals
        let n = Double(list.count)
        return GoalEmphasis(
            strength: list.map(\.emphasis.strength).reduce(0, +) / n,
            hypertrophy: list.map(\.emphasis.hypertrophy).reduce(0, +) / n,
            conditioning: list.map(\.emphasis.conditioning).reduce(0, +) / n,
            mobility: list.map(\.emphasis.mobility).reduce(0, +) / n)
    }
}

public enum TrainingExperience: String, CaseIterable, Codable, Sendable, Identifiable {
    case novice, intermediate, experienced

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .novice: "Under a year"
        case .intermediate: "1–3 years"
        case .experienced: "3+ years"
        }
    }

    /// How far self-reported effort is believed before any evidence. Beginners tend to
    /// underestimate how many reps they have left.
    public var startingTrust: Double {
        switch self {
        case .novice: 0.3
        case .intermediate: 0.5
        case .experienced: 0.7
        }
    }

    /// Stadig Lift's solo assessment, in weeks. Experienced lifters can stop early once their
    /// ratings have proven accurate.
    public var assessmentWeeks: Int {
        switch self {
        case .novice, .intermediate: 4
        case .experienced: 3
        }
    }
}

public enum BiologicalSex: String, CaseIterable, Codable, Sendable, Identifiable {
    case male, female, unspecified

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .male: "Male"
        case .female: "Female"
        case .unspecified: "Prefer not to say"
        }
    }
}

public struct TrainingSchedule: Hashable, Codable, Sendable {
    public var daysPerWeek: Int
    public var minutesPerSession: Int
    /// Days the person would rather train. Empty means any.
    public var preferredDays: [Weekday]

    public init(daysPerWeek: Int = 3, minutesPerSession: Int = 60, preferredDays: [Weekday] = []) {
        self.daysPerWeek = clamp(daysPerWeek, 1, 7)
        self.minutesPerSession = clamp(minutesPerSession, 20, 150)
        self.preferredDays = preferredDays
    }

    /// The training days of a week: the preferred ones, else spread evenly from Monday.
    public var trainingDays: [Weekday] {
        if preferredDays.count == daysPerWeek { return preferredDays.sorted() }
        let spreads: [Int: [Weekday]] = [
            1: [.wednesday], 2: [.monday, .thursday], 3: [.monday, .wednesday, .friday],
            4: [.monday, .tuesday, .thursday, .friday], 5: [.monday, .tuesday, .wednesday, .friday, .saturday],
            6: [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday], 7: Weekday.allCases,
        ]
        return spreads[daysPerWeek] ?? [.monday, .wednesday, .friday]
    }
}

extension TrainingSchedule {
    /// As it was written, within a week and a day. Past them it's from a damaged backup, and what multiplies it would stop the
    /// app. Stadig Macro's stepper goes down to no days, which `init` doesn't.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        daysPerWeek = clamp(try c.decode(Int.self, forKey: .daysPerWeek), 0, 7)
        minutesPerSession = clamp(try c.decode(Int.self, forKey: .minutesPerSession), 0, 24 * 60)
        preferredDays = try c.decode([Weekday].self, forKey: .preferredDays)
    }
}

public enum TimeOfDay: String, CaseIterable, Codable, Sendable {
    case morning, midday, evening

    public var label: String {
        switch self {
        case .morning: "Morning"
        case .midday: "Midday"
        case .evening: "Evening"
        }
    }
}

/// Training the person does outside the app on a schedule: "BJJ Tue/Thu evenings".
public struct RecurringActivity: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var activity: ActivityType
    public var weekdays: [Weekday]
    public var minutes: Int
    /// 1–10.
    public var intensity: Int
    public var timeOfDay: TimeOfDay

    public init(
        id: UUID = UUID(), activity: ActivityType, weekdays: [Weekday], minutes: Int = 60,
        intensity: Int? = nil, timeOfDay: TimeOfDay = .evening
    ) {
        self.id = id
        self.activity = activity
        self.weekdays = weekdays.sorted()
        self.minutes = minutes
        self.intensity = clamp(intensity ?? activity.typicalIntensity, 1, 10)
        self.timeOfDay = timeOfDay
    }

    public var summary: String {
        "\(activity.label) · \(weekdays.map(\.short).joined(separator: "/")) \(timeOfDay.label.lowercased())s"
    }
}

extension RecurringActivity {
    /// As it was written, within a day and the ten efforts there are: a week of it is added up, and more than either is from a
    /// damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        activity = try c.decode(ActivityType.self, forKey: .activity)
        weekdays = try c.decode([Weekday].self, forKey: .weekdays)
        minutes = clamp(try c.decode(Int.self, forKey: .minutes), 0, 24 * 60)
        intensity = clamp(try c.decode(Int.self, forKey: .intensity), 1, 10)
        timeOfDay = try c.decode(TimeOfDay.self, forKey: .timeOfDay)
    }
}

/// Setup answers, asked once and shared through the core. A second app reads these instead of
/// asking again.
public struct SharedProfile: Hashable, Codable, Sendable {
    public static let schemaVersion = 1

    public var goals: [OutcomeGoal]
    public var schedule: TrainingSchedule
    public var equipment: EquipmentAccess
    public var experience: TrainingExperience
    public var recurring: [RecurringActivity]
    public var sex: BiologicalSex
    public var birthYear: Int?
    /// Nil when it isn't known. One outside `plausibleHeights` is never held, however it comes (typed,
    /// from Health, or stored by an app that let any number in), so nothing that reads it has to ask.
    public var heightCm: Double? {
        didSet { heightCm = Self.plausibleHeight(heightCm) }
    }
    public var units: UnitPreference
    public var createdBy: AppID
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        goals: [OutcomeGoal] = [], schedule: TrainingSchedule = TrainingSchedule(), equipment: EquipmentAccess = .fullGym,
        experience: TrainingExperience = .novice, recurring: [RecurringActivity] = [], sex: BiologicalSex = .unspecified,
        birthYear: Int? = nil, heightCm: Double? = nil, units: UnitPreference = .regional, createdBy: AppID,
        createdAt: Date = Date(), updatedAt: Date = Date()
    ) {
        self.goals = goals
        self.schedule = schedule
        self.equipment = equipment
        self.experience = experience
        self.recurring = recurring
        self.sex = sex
        self.birthYear = birthYear
        self.heightCm = Self.plausibleHeight(heightCm)
        self.units = units
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Heights someone could be, in centimetres. Anything else is a typo, another unit (1.8 for metres)
    /// or bad stored data, and the energy formula and the tape's body fat would make nonsense of it.
    public static let plausibleHeights: ClosedRange<Double> = 50...300

    /// The height, or nil when there's none or it's one nobody could be, so every use falls back as it
    /// does for a height never given.
    public static func plausibleHeight(_ cm: Double?) -> Double? { cm.flatMap { plausibleHeights.contains($0) ? $0 : nil } }

    /// `plausibleHeights` in whole units, for a field to say what it takes: 50 to 300 cm, 20 to 118 in.
    public static func plausibleHeights(in unit: LengthUnit) -> ClosedRange<Int> {
        let shortest = unit.fromCentimetres(plausibleHeights.lowerBound).rounded(.up)
        let tallest = unit.fromCentimetres(plausibleHeights.upperBound).rounded(.down)
        return Int(shortest)...Int(tallest)
    }

    /// Birth years that make someone 10 to 100 on the day. Anything else is a typo or bad stored
    /// data (0, 19990, next year), and an age made from it would set heart-rate zones, the step
    /// floor and the energy formula from nonsense.
    public static func plausibleBirthYears(on day: Day) -> ClosedRange<Int> { (day.year - 100)...(day.year - 10) }

    /// Nil without a birth year, or with one outside `plausibleBirthYears`, so every use falls back
    /// to its default age.
    public func age(on day: Day = .today) -> Int? {
        guard let birthYear, Self.plausibleBirthYears(on: day).contains(birthYear) else { return nil }
        return day.year - birthYear
    }

    /// Declared outside training on a day.
    public func declared(on day: Day) -> [RecurringActivity] { recurring.filter { $0.weekdays.contains(day.weekday) } }

    /// `new` in `old`'s place among the goals, the rest in their order and each goal once: at
    /// Stadig Macro's finish line, Bigger and stronger takes Leaner's place.
    public mutating func replaceGoal(_ old: OutcomeGoal, with new: OutcomeGoal) {
        var replaced: [OutcomeGoal] = []
        for goal in goals.map({ $0 == old ? new : $0 }) where !replaced.contains(goal) { replaced.append(goal) }
        goals = replaced
    }
}

extension SharedProfile {
    /// As it was written, but for a stamp that can't be one, which is the oldest there is from here on (`Date.asStamp`). Both apps
    /// pick the newer of two profiles by it and write it back, from a record or the shared file. A record's own is mended the
    /// same way (`RecordCoding`), but that one is beside this.
    ///
    /// A height nobody could be is as though none was given (`plausibleHeight`). Not everything that reads one asks: a height of
    /// 0, or of 1.8 for one typed in metres, made an 82 kg man's calories 950 a day, and 1e300 a number no file can hold.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        goals = try c.decode([OutcomeGoal].self, forKey: .goals)
        schedule = try c.decode(TrainingSchedule.self, forKey: .schedule)
        equipment = try c.decode(EquipmentAccess.self, forKey: .equipment)
        experience = try c.decode(TrainingExperience.self, forKey: .experience)
        recurring = try c.decode([RecurringActivity].self, forKey: .recurring)
        sex = try c.decode(BiologicalSex.self, forKey: .sex)
        birthYear = try c.decodeIfPresent(Int.self, forKey: .birthYear)
        heightCm = Self.plausibleHeight(try c.decodeIfPresent(Double.self, forKey: .heightCm))
        units = try c.decode(UnitPreference.self, forKey: .units)
        createdBy = try c.decode(AppID.self, forKey: .createdBy)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt).asStamp
    }

    /// What Stadig Lift should leave in the shared file: the file as it stands, with Stadig Lift's
    /// training days and classes. Stadig Lift owns those two and edits them nowhere else, and other
    /// apps plan around them, so a copy another app or a freshly set-up device wrote mustn't stand.
    /// Nil when the file already has them, or when it's newer and came from Stadig Lift itself: an
    /// edit on another device, whose profile record is still on its way here.
    public func sharing(over file: SharedProfile?, writtenBy: @autoclosure () -> AppID?, now: Date) -> SharedProfile? {
        guard var file else { return self }
        guard file.schedule != schedule || file.recurring != recurring else { return nil }
        if file.updatedAt.asStamp > updatedAt.asStamp, writtenBy() == .liftTrack { return nil }
        file.schedule = schedule
        file.recurring = recurring
        file.updatedAt = now
        return file
    }

    /// This shared profile where an app takes it up in place of its `own`: once set up, and only when this is the newer, in whole
    /// milliseconds, the precision both are stored at. Two edits of the same millisecond are settled for the file's, or the two apps would
    /// each keep their own for good. Nil when its own stands. Setup reads the shared one itself.
    public func adopted(over own: SharedProfile?, onboarded: Bool) -> SharedProfile? {
        func milliseconds(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded() }
        guard onboarded, let own else { return nil }
        let (shared, kept) = (milliseconds(updatedAt), milliseconds(own.updatedAt))
        guard shared > kept || (shared == kept && !saysTheSame(as: own)) else { return nil }
        return self
    }

    /// Whether the two say the same of the person, whatever their dates: one that was made between two milliseconds comes back from the
    /// store on one of them, and that's no other profile.
    private func saysTheSame(as other: SharedProfile) -> Bool {
        var other = other
        (other.createdAt, other.updatedAt) = (createdAt, updatedAt)
        return self == other
    }

    /// The newer of an app's `own` profile and the shared one, to make an edit from: one made in the other app isn't written over with an
    /// older copy.
    public static func newest(_ own: SharedProfile, shared: SharedProfile?) -> SharedProfile {
        shared.map { $0.updatedAt > own.updatedAt ? $0 : own } ?? own
    }
}
