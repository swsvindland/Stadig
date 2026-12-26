import Foundation

// Stadig Lift's app model as Kotlin receives it: `BridgeJSON` of these values, decoded into `:lift:shared`'s
// `AppContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them; the files
// `app-status.json`, `onboarding-request.json` and `onboarding-screen.json` in `Android/bridge/Contract` hold the two
// sides to one shape (ContractTests says how to change it). The rules for them: no field has a default value, and an
// optional is nullable (a nil one is left out, and Kotlin reads a missing key as null). Each enum crosses as its Swift
// `rawValue`, `Weekday` as its number (1 is Monday), a day as `Day.iso` and an id as `UUID.uuidString`.

/// Whether the person has set up, and which write and day the answer is for.
struct AppStatus: Codable, Equatable {
    var onboarded: Bool
    /// The writes this handle has made, from 0, and its moves to another zone: Kotlin reads its screens again when it moves.
    var revision: Int
    /// The id of the finished session whose summary Kotlin hasn't opened: a session left past the window, closed when this handle read
    /// it, or one the app was closed on as it was finished, before Kotlin had the answer. Finishing never sets it; reading the summary
    /// clears it. Nil when there is none.
    var summary: String?
    /// Today in the zone the call named, as "2026-12-12".
    var today: String
}

/// What onboarding's ViewModel asks for: the step it is on, how far to move, and the answers as they stand.
struct OnboardingRequest: Codable, Equatable {
    /// An `OnboardingStep` raw value.
    var step: String
    /// 1 forward, -1 back, 0 stay (a screen for the step as it is).
    var move: Int
    /// Nil on the first request: Swift starts from fresh answers.
    var answers: OnboardingAnswers?
    /// One field the person just typed in, which Swift reads whole: decimal digits in any script and one decimal mark, '.', ',' or '٫'.
    var typed: TypedText?
    var healthAvailable: Bool
    /// A language tag ("nb-NO"): its region picks the first units. What is typed reads the same in every locale.
    var localeID: String
}

/// What the person typed in one field, as they typed it.
struct TypedText: Codable, Equatable {
    /// height, bodyweight, waist, shoulders or birthYear.
    var field: String
    var text: String
}

/// Every answer onboarding collects. Measurements are in centimetres and kilograms whatever the units shown.
struct OnboardingAnswers: Codable, Equatable {
    /// `OutcomeGoal` raw values, in the order picked.
    var goals: [String]
    /// `PhysiqueRegion` raw values, in tap order.
    var focus: [String]
    var daysPerWeek: Int
    var minutesPerSession: Int
    /// `Weekday` numbers, 1 is Monday.
    var preferredDays: [Int]
    /// An `EquipmentAccess` raw value.
    var equipment: String
    /// `WeightUnit` ("kg", "lb") and `LengthUnit` ("cm", "inch") raw values.
    var weightUnit: String
    var lengthUnit: String
    /// `Apparatus` raw values of the recovery rooms the gym has.
    var rooms: [String]
    /// A `TrainingExperience` raw value.
    var experience: String
    var recurring: [RecurringAnswer]
    /// A `BiologicalSex` raw value.
    var sex: String
    var birthYear: Int?
    var heightCm: Double?
    var bodyweightKg: Double?
    var waistCm: Double?
    var shouldersCm: Double?
    /// A `SelfReportedPhase` raw value.
    var phase: String?
}

/// One class or sport outside the gym.
struct RecurringAnswer: Codable, Equatable {
    var id: String
    /// An `ActivityType` raw value.
    var activity: String
    var weekdays: [Int]
    var minutes: Int
    var intensity: Int
    /// A `TimeOfDay` raw value.
    var timeOfDay: String
}

/// One card or chip: what Swift sends back and Kotlin sends again as `id`.
struct ChoiceOption: Codable, Equatable {
    var id: String
    var label: String
    var detail: String?
}

struct Bounds: Codable, Equatable {
    var lower: Int
    var upper: Int
    var step: Int
}

/// The measurements as the person's units show them, to one decimal.
struct ShownMeasures: Codable, Equatable {
    var height: Double?
    var bodyweight: Double?
    var waist: Double?
    var shoulders: Double?
}

/// Onboarding's screen: the answers as Swift normalized them and everything the step shows.
struct OnboardingScreen: Codable, Equatable {
    var step: String
    var position: Int
    var count: Int
    var canContinue: Bool
    var isLast: Bool
    var reusedProfile: Bool
    var answers: OnboardingAnswers
    /// In card order, with `OutcomeGoal.label` and `.detail`.
    var goals: [ChoiceOption]
    /// The summary sentence's names, in card order.
    var pickedGoalLabels: [String]
    var focus: [ChoiceOption]
    var focusFull: Bool
    var dayOptions: [Int]
    var minuteOptions: [Int]
    /// `SessionLength.summary`.
    var sessionLength: String
    var equipment: [ChoiceOption]
    var rooms: [ChoiceOption]
    var experience: [ChoiceOption]
    var phases: [ChoiceOption]
    var sexes: [ChoiceOption]
    var activities: [ChoiceOption]
    var timesOfDay: [ChoiceOption]
    /// What "add" starts a new recurring activity from. Its id is drawn fresh on every screen.
    var newActivity: RecurringAnswer
    var activityMinutes: Bounds
    var intensity: Bounds
    var birthYears: Bounds
    /// The heights the field takes, in the person's length unit.
    var heights: Bounds
    /// The text just typed was refused.
    var typedInvalid: Bool
    var shown: ShownMeasures
    var assessmentWeeks: Int
}
