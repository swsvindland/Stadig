// Settings, and the two of its pages that edit the profile (About you and Outside the gym). SettingsContract.kt mirrors these field for
// field, strictly decoded; the settings-*.json, setting-request.json and profile-edit-*.json files hold the two to one shape
// (ContractTests).
//
// Labels and sentences that are rules cross as text; the captions made of the facts are Kotlin's.

// MARK: Settings

struct SettingsScreen: Codable, Equatable {
    /// Nil before setup: there is no "About you" then.
    var profile: ProfileFactsView?
    var gym: GymFactsView
    var conditioning: Bool
    var mobility: Bool
    /// Changed by Plan's own answer (`PlanAnswer`, "prioritise"), which its menu sends too.
    var autoPrioritise: Bool
    var supersets: Bool
    var setStyles: Bool
    /// An `EnduranceBenchmark` raw value.
    var benchmark: String
    var benchmarks: [ChoiceOption]
    /// A `SelfReportedPhase` raw value; nil is "Not set".
    var phase: String?
    var phases: [ChoiceOption]
    /// The label of Stadig Macro's phase for as long as its plan counts. The phase isn't asked for then, and the answer there was stays for
    /// when it doesn't.
    var macroPhase: String?
    /// The ids of the areas picked, in the areas' own order.
    var focus: [String]
    var focusAreas: [ChoiceOption]
    var focusLimit: Int
    /// No room for another: the ones that aren't picked can't be.
    var focusFull: Bool
    /// The targets the program works toward: the ones picked, or those of the person's standards.
    var proportions: String
    /// `detail` is what the footer says of the ones in use.
    var proportionTargets: [ChoiceOption]
}

/// What the rows of "About you" say is set.
struct ProfileFactsView: Codable, Equatable {
    /// Labels, in the cards' order.
    var goals: [String]
    var daysPerWeek: Int
    var minutes: Int
    var outside: [OutsideFactsView]
}

struct OutsideFactsView: Codable, Equatable {
    /// Its label: "BJJ".
    var activity: String
    /// `Weekday` numbers, 1 is Monday.
    var weekdays: [Int]
}

struct GymFactsView: Codable, Equatable {
    var name: String
    /// How many kinds of equipment it has.
    var equipment: Int
    /// What its plates are in: "kg" or "lb".
    var unit: String
}

/// One setting as it should be, so that the same one twice changes nothing the second time.
struct SettingRequest: Codable, Equatable {
    /// "conditioning", "mobility", "supersets", "setStyles", "benchmark", "phase", "proportions" or "focus".
    var name: String
    /// A toggle's, and whether the area `choice` is one to bring up.
    var on: Bool?
    /// What's picked, by its id. Nil for a phase is "Not set".
    var choice: String?
}

// MARK: The profile's pages

/// What the two pages edit of the profile. Kotlin holds it and sends it back.
struct ProfileDraft: Codable, Equatable {
    /// `OutcomeGoal` raw values, in the order picked.
    var goals: [String]
    var daysPerWeek: Int
    var minutesPerSession: Int
    /// `Weekday` numbers, 1 is Monday.
    var preferredDays: [Int]
    /// A `TrainingExperience` raw value.
    var experience: String
    var recurring: [RecurringAnswer]
    /// A `BiologicalSex` raw value.
    var sex: String
    var birthYear: Int?
    /// As it's stored, so one nobody typed in is never rounded to what its field shows.
    var heightCm: Double?
    /// `WeightUnit` ("kg", "lb") and `LengthUnit` ("cm", "inch") raw values.
    var weightUnit: String
    var lengthUnit: String
}

/// What the person typed in a field, which is part of the page's copy: Kotlin sends back what the last answer has of it, with what was typed
/// since, and it's read again each time. So a height nobody has in centimetres is one once the unit is inches.
struct ProfileTyping: Codable, Equatable {
    var birthYear: String?
    var height: String?
    /// The unit `height` was typed in, which the page's may not be any more. The page's, when there's none; the answer says which.
    var heightUnit: String?
}

/// One of the pages opened, changed or saved.
struct ProfileEditRequest: Codable, Equatable {
    /// What the page changed is put onto the profile as it is by now, field by field. With nothing changed nothing is written.
    var save: Bool
    /// The two halves of the page's copy, from the last answer. Neither to open one on the profile as it is.
    var original: ProfileDraft?
    var draft: ProfileDraft?
    var typing: ProfileTyping
}

struct ProfileEditScreen: Codable, Equatable {
    /// What the page started from, and what's on it. Both are the profile as it is for as long as nothing on the page has been changed.
    var original: ProfileDraft
    var draft: ProfileDraft
    /// What was typed, as it was. Nil again where the page has moved on from it: the profile did, or the height is shown in another unit.
    var typing: ProfileTyping
    /// The fields whose typing can't be, "birthYear" and "height". The draft has what the page started from there.
    var refused: [String]
    /// In the cards' order.
    var goals: [ChoiceOption]
    var dayOptions: [Int]
    var minuteOptions: [Int]
    /// What the longest session means for the ones that are planned.
    var sessionLength: String
    var experience: [ChoiceOption]
    var sexes: [ChoiceOption]
    /// The years and the heights there can be, the heights in the unit shown.
    var birthYears: Bounds
    var heights: Bounds
    /// In the unit shown, to one decimal.
    var shownHeight: Double?
    /// Which that is, "cm" or "inch". Kotlin's draft can have the other already, with this the answer until Swift has read it.
    var shownUnit: String
    var activities: ActivityChoices
    /// The status after a save, also one that had nothing to write.
    var done: AppStatus?
}

/// What an activity outside the gym can be, for its sheet.
struct ActivityChoices: Codable, Equatable {
    var activities: [ChoiceOption]
    var timesOfDay: [ChoiceOption]
    /// What "Add an activity" starts from, under an id of its own.
    var newActivity: RecurringAnswer
    var minutes: Bounds
    var intensity: Bounds
}
