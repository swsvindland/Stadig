import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

// Onboarding's answers as Kotlin sends them, and the records they mean. Kotlin proposes, and this normalizes: the
// answers go through the records' own initializers and a few rules of the editors' own (iOS's chips and steppers
// keep them there), and come back as the screen's `answers`. Nothing here reads the clock, the zone or the device's
// locale: `now`, `today` and the locale tag come in.

/// What onboarding's answers are as the records that will hold them: the shared profile, Stadig Lift's settings, the
/// recovery rooms the gym answers for, and the measurements that go to the tape rather than the profile.
struct OnboardingRecords {
    var profile: SharedProfile
    var settings: LiftSettings
    /// In tap order; `settings.focus` is the same regions as a set.
    var focus: [PhysiqueRegion]
    var rooms: Set<Apparatus>
    var bodyweightKg: Double?
    var waistCm: Double?
    var shouldersCm: Double?

    /// Where a new person starts: the region's units, and every other answer at the records' defaults.
    init(locale: Locale, now: Date) {
        profile = SharedProfile(units: .regional(for: locale), createdBy: .liftTrack, createdAt: now, updatedAt: now)
        settings = LiftSettings(updatedAt: now)
        focus = []
        rooms = []
    }

    /// The answers as the records hold them: names looked up (an unknown one is `.invalidRequest`), and what the
    /// records and the editors keep to is kept to. `now` stamps the profile and the settings.
    init(_ answers: OnboardingAnswers, today: Day, now: Date) throws(LiftCoreError) {
        var goals: [OutcomeGoal] = []
        for raw in answers.goals {
            let goal: OutcomeGoal = try Self.named(raw, "goal")
            if !goals.contains(goal) { goals.append(goal) }
        }
        var picked: [PhysiqueRegion] = []
        for raw in answers.focus { picked.append(try Self.named(raw, "focus region")) }
        let weight: WeightUnit = try Self.named(answers.weightUnit, "weight unit")
        let length: LengthUnit = try Self.named(answers.lengthUnit, "length unit")
        var rooms: Set<Apparatus> = []
        for raw in answers.rooms {
            let room: Apparatus = try Self.named(raw, "room")
            if room.isRecovery { rooms.insert(room) }
        }
        var recurring: [RecurringActivity] = []
        for answer in answers.recurring {
            if let activity = try Self.recurring(answer) { recurring.append(activity) }
        }
        var phase: SelfReportedPhase?
        if let raw = answers.phase { phase = try Self.named(raw, "phase") }

        // Days a week and minutes are clamped by the schedule, as are a recurring activity's effort; the preferred
        // days are what the chips would hold: each once, in week order.
        let schedule = TrainingSchedule(
            daysPerWeek: answers.daysPerWeek, minutesPerSession: answers.minutesPerSession,
            preferredDays: try Self.weekdays(answers.preferredDays))
        profile = SharedProfile(
            goals: goals, schedule: schedule, equipment: try Self.named(answers.equipment, "equipment"),
            experience: try Self.named(answers.experience, "experience"), recurring: recurring,
            sex: try Self.named(answers.sex, "sex"),
            birthYear: answers.birthYear.flatMap { SharedProfile.plausibleBirthYears(on: today).contains($0) ? $0 : nil },
            heightCm: Self.plausible(answers.heightCm), units: UnitPreference(weight: weight, length: length), createdBy: .liftTrack,
            createdAt: now, updatedAt: now)
        let limited = OnboardingGuide.limitedFocus(picked)
        focus = limited
        settings = LiftSettings(selfReportedPhase: phase, updatedAt: now)
        settings.focus = Set(limited)
        self.rooms = rooms
        bodyweightKg = Self.plausible(answers.bodyweightKg)
        waistCm = Self.plausible(answers.waistCm)
        shouldersCm = Self.plausible(answers.shouldersCm)
    }

    /// Applies the text just typed in one field. Whether it was refused: empty text clears the field and is fine; text
    /// that isn't wholly a number (any script's decimal digits and at most one '.', ',' or '٫' as the decimal mark, which may trail), or a birth year outside `plausibleBirthYears`, leaves the field
    /// empty and is refused, so what the screen shows never disagrees with what is kept.
    mutating func apply(_ typed: TypedText, today: Day) throws(LiftCoreError) -> Bool {
        let text = typed.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch typed.field {
        case "birthYear":
            guard !text.isEmpty else {
                profile.birthYear = nil
                return false
            }
            // Digits only: "1,992" is not a year, whatever the locale does with a comma.
            let year = Self.parse(text, as: Int.self)
            if let year, SharedProfile.plausibleBirthYears(on: today).contains(year) {
                profile.birthYear = year
                return false
            }
            profile.birthYear = nil
            return true
        case "height", "waist", "shoulders":
            let value = text.isEmpty ? nil : Self.parse(text, as: Double.self).map(profile.units.length.toCentimetres)
            let kept = Self.plausible(value)
            switch typed.field {
            case "height": profile.heightCm = kept
            case "waist": waistCm = kept
            default: shouldersCm = kept
            }
            return !text.isEmpty && kept == nil
        case "bodyweight":
            let value = text.isEmpty ? nil : Self.parse(text, as: Double.self).map(profile.units.weight.toKilograms)
            bodyweightKg = Self.plausible(value)
            return !text.isEmpty && bodyweightKg == nil
        default:
            throw .invalidRequest("Unknown field '\(typed.field)'")
        }
    }

    // MARK: Reading what the person typed

    /// A whole number, read whole: decimal digits only (any script's own), so "1,992", "1992abc" and "1,80" are not years.
    /// Nil when it isn't one (a refused answer is a value here, not a failure).
    private static func parse(_ text: String, as: Int.Type) -> Int? {
        guard let digits = digits(text), digits.count <= 9 else { return nil }
        return digits.reduce(0) { $0 * 10 + $1 }
    }

    /// A decimal number, read whole: decimal digits (any script's own) and at most one decimal mark, which is ".", "," or the Arabic "٫" (U+066B):
    /// a phone's number keyboard often offers the one the locale doesn't use. A mark may end the number ("80," is 80, as
    /// someone part-way through "80,5" has typed) or start it (".5"), but not stand alone. No grouping, no sign, no
    /// exponent, no trailing letters: "80kg", "80.5.1" and "1e2" are not numbers.
    ///
    /// Read by hand rather than by `NumberFormatter`, which on Android reads "80.5" as 80 under nb-NO and stops there.
    private static func parse(_ text: String, as: Double.Type) -> Double? {
        let isMark = { (character: Character) in character == "." || character == "," || character == "\u{066B}" }
        guard text.filter(isMark).count <= 1 else { return nil }
        let parts = text.split(omittingEmptySubsequences: false, whereSeparator: isMark).map(String.init)
        guard let whole = digits(parts[0], allowEmpty: parts.count > 1) else { return nil }
        // "80," is 80, so a refusal doesn't flash while "80,5" is being typed; a mark alone ("," or ".") is still no number.
        guard let fraction = parts.count > 1 ? digits(parts[1], allowEmpty: !whole.isEmpty) : [], whole.count + fraction.count <= 15
        else { return nil }
        // Back to plain digits, so Swift reads the nearest double to what was typed.
        let ascii = { (values: [Int]) in values.map(String.init).joined() }
        return Double("\(whole.isEmpty ? "0" : ascii(whole)).\(fraction.isEmpty ? "0" : ascii(fraction))")
    }

    /// The value of each character when every one is a decimal digit, else nil. Empty only where `allowEmpty` (".5" and "80." are
    /// numbers; "." is not).
    private static func digits(_ text: String, allowEmpty: Bool = false) -> [Int]? {
        var values: [Int] = []
        for scalar in text.unicodeScalars {
            guard scalar.properties.numericType == .decimal, let value = scalar.properties.numericValue else { return nil }
            values.append(Int(value))
        }
        return values.isEmpty && !allowEmpty ? nil : values
    }

    /// A measurement worth keeping: a number above nothing, and not past what a tape or a scale could say.
    static func plausible(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0, value <= 1000 else { return nil }
        return value
    }

    // MARK: Looking names up

    private static func named<Value: RawRepresentable>(_ raw: String, _ what: String) throws(LiftCoreError) -> Value where Value.RawValue == String {
        guard let value = Value(rawValue: raw) else { throw .invalidRequest("Unknown \(what) '\(raw)'") }
        return value
    }

    /// Each weekday once, in week order.
    private static func weekdays(_ numbers: [Int]) throws(LiftCoreError) -> [Weekday] {
        var days: Set<Weekday> = []
        for number in numbers {
            guard let day = Weekday(rawValue: number) else { throw .invalidRequest("Unknown weekday \(number)") }
            days.insert(day)
        }
        return days.sorted()
    }

    /// The activity as the editor would save it, or nil when it has no days (the editor can't save one).
    private static func recurring(_ answer: RecurringAnswer) throws(LiftCoreError) -> RecurringActivity? {
        guard let id = UUID(uuidString: answer.id) else { throw .invalidRequest("Not an id: '\(answer.id)'") }
        let activity: ActivityType = try named(answer.activity, "activity")
        let timeOfDay: TimeOfDay = try named(answer.timeOfDay, "time of day")
        let days = try weekdays(answer.weekdays)
        guard !days.isEmpty else { return nil }
        let minutes = snapped(answer.minutes)
        return RecurringActivity(
            id: id, activity: activity, weekdays: days, minutes: minutes,
            intensity: clamp(answer.intensity, RecurringActivity.editorIntensity.lowerBound, RecurringActivity.editorIntensity.upperBound),
            timeOfDay: timeOfDay)
    }

    /// Minutes as the editor's stepper holds them: within its range, on its step.
    static func snapped(_ minutes: Int) -> Int {
        let range = RecurringActivity.editorMinutes
        let step = RecurringActivity.editorMinuteStep
        let inRange = clamp(minutes, range.lowerBound, range.upperBound)
        let steps = (inRange - range.lowerBound + step / 2) / step
        return min(range.upperBound, range.lowerBound + steps * step)
    }
}

// MARK: - Back to answers

extension OnboardingAnswers {
    /// The records as answers: what Kotlin shows and sends again.
    init(_ records: OnboardingRecords) {
        let profile = records.profile
        self.init(
            goals: profile.goals.map(\.rawValue), focus: records.focus.map(\.rawValue), daysPerWeek: profile.schedule.daysPerWeek,
            minutesPerSession: profile.schedule.minutesPerSession, preferredDays: profile.schedule.preferredDays.map(\.rawValue),
            equipment: profile.equipment.rawValue, weightUnit: profile.units.weight.rawValue, lengthUnit: profile.units.length.rawValue,
            rooms: Apparatus.allCases.filter { records.rooms.contains($0) }.map(\.rawValue), experience: profile.experience.rawValue,
            recurring: profile.recurring.map(RecurringAnswer.init), sex: profile.sex.rawValue, birthYear: profile.birthYear,
            heightCm: profile.heightCm, bodyweightKg: records.bodyweightKg, waistCm: records.waistCm, shouldersCm: records.shouldersCm,
            phase: records.settings.selfReportedPhase?.rawValue)
    }
}

extension RecurringAnswer {
    init(_ activity: RecurringActivity) {
        self.init(
            id: activity.id.uuidString, activity: activity.activity.rawValue, weekdays: activity.weekdays.map(\.rawValue),
            minutes: activity.minutes, intensity: activity.intensity, timeOfDay: activity.timeOfDay.rawValue)
    }
}

// MARK: - The screen

extension ChoiceOption {
    init(id: String, label: String) { self.init(id: id, label: label, detail: nil) }
}

extension ShownMeasures {
    /// The measurements in the person's units, to one decimal: what a field shows once the typing is done.
    init(_ records: OnboardingRecords) {
        let units = records.profile.units
        func shown(_ value: Double?, _ convert: (Double) -> Double) -> Double? {
            value.map { (convert($0) * 10).rounded() / 10 }
        }
        self.init(
            height: shown(records.profile.heightCm, units.length.fromCentimetres),
            bodyweight: shown(records.bodyweightKg, units.weight.fromKilograms),
            waist: shown(records.waistCm, units.length.fromCentimetres), shoulders: shown(records.shouldersCm, units.length.fromCentimetres))
    }
}

extension OnboardingScreen {
    /// The screen for `step` over `records`, with every list the step might show: Kotlin picks, so the words stay
    /// the engine's. `typedInvalid` says the text just typed was refused.
    init(step: OnboardingStep, guide: OnboardingGuide, records: OnboardingRecords, typedInvalid: Bool, today: Day) {
        let profile = records.profile
        let birthYears = SharedProfile.plausibleBirthYears(on: today)
        self.init(
            step: step.rawValue, position: guide.position(of: step), count: guide.count,
            canContinue: OnboardingGuide.canContinue(step, goals: profile.goals), isLast: guide.step(after: step) == nil,
            reusedProfile: guide.reusedProfile, answers: OnboardingAnswers(records),
            goals: OutcomeGoal.cardOrder.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.detail) },
            pickedGoalLabels: OutcomeGoal.cardOrder.filter { profile.goals.contains($0) }.map(\.label),
            focus: PhysiqueRegion.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            focusFull: records.focus.count >= LiftSettings.focusLimit, dayOptions: OnboardingGuide.dayOptions,
            minuteOptions: OnboardingGuide.minuteOptions,
            sessionLength: SessionLength.summary(
                minutes: profile.schedule.minutesPerSession, goals: profile.goals, settings: records.settings),
            equipment: EquipmentAccess.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.detail) },
            rooms: Apparatus.allCases.filter(\.isRecovery).map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            experience: TrainingExperience.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            phases: SelfReportedPhase.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            sexes: BiologicalSex.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            activities: ActivityType.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            timesOfDay: TimeOfDay.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            newActivity: RecurringAnswer(.starter),
            activityMinutes: Bounds(
                lower: RecurringActivity.editorMinutes.lowerBound, upper: RecurringActivity.editorMinutes.upperBound,
                step: RecurringActivity.editorMinuteStep),
            intensity: Bounds(lower: RecurringActivity.editorIntensity.lowerBound, upper: RecurringActivity.editorIntensity.upperBound, step: 1),
            birthYears: Bounds(lower: birthYears.lowerBound, upper: birthYears.upperBound, step: 1), typedInvalid: typedInvalid,
            shown: ShownMeasures(records), assessmentWeeks: profile.experience.assessmentWeeks)
    }
}
