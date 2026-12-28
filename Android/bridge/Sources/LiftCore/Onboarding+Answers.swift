import BridgeSupport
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

    /// Where a person starts: with the profile another app has `shared`, or as somebody new, with the region's units. Every other answer is
    /// at the records' defaults.
    init(reusing shared: SharedProfile?, locale: Locale, now: Date) {
        profile = shared ?? SharedProfile(units: .regional(for: locale), createdBy: .liftTrack, createdAt: now, updatedAt: now)
        settings = LiftSettings(updatedAt: now)
        focus = []
        rooms = []
    }

    /// The answers as the records hold them: names looked up (an unknown one is `.invalidRequest`), and what the
    /// records and the editors keep to is kept to. `now` stamps a new profile and the settings. With a `shared` profile the answers began
    /// from, only what they changed goes on it: who made it and when stays, and so does what no control here could have set. The save
    /// dates it.
    init(_ answers: OnboardingAnswers, over shared: SharedProfile?, today: Day, now: Date) throws(LiftCoreError) {
        var goals: [OutcomeGoal] = []
        for raw in answers.goals {
            let goal: OutcomeGoal = try LiftApp.named(raw, "goal")
            if !goals.contains(goal) { goals.append(goal) }
        }
        var picked: [PhysiqueRegion] = []
        for raw in answers.focus { picked.append(try LiftApp.named(raw, "focus region")) }
        let weight: WeightUnit = try LiftApp.named(answers.weightUnit, "weight unit")
        let length: LengthUnit = try LiftApp.named(answers.lengthUnit, "length unit")
        var rooms: Set<Apparatus> = []
        for raw in answers.rooms {
            let room: Apparatus = try LiftApp.named(raw, "room")
            if room.isRecovery { rooms.insert(room) }
        }
        var recurring: [RecurringActivity] = []
        for answer in answers.recurring {
            if let activity = try answer.asActivity() { recurring.append(activity) }
        }
        var phase: SelfReportedPhase?
        if let raw = answers.phase { phase = try LiftApp.named(raw, "phase") }

        // Days a week and minutes are clamped by the schedule, as are a recurring activity's effort; the preferred
        // days are what the chips would hold: each once, in week order.
        let schedule = TrainingSchedule(
            daysPerWeek: answers.daysPerWeek, minutesPerSession: answers.minutesPerSession,
            preferredDays: try Weekday.inWeekOrder(answers.preferredDays))
        profile = SharedProfile(
            goals: goals, schedule: schedule, equipment: try LiftApp.named(answers.equipment, "equipment"),
            experience: try LiftApp.named(answers.experience, "experience"), recurring: recurring,
            sex: try LiftApp.named(answers.sex, "sex"),
            birthYear: answers.birthYear.flatMap { SharedProfile.plausibleBirthYears(on: today).contains($0) ? $0 : nil },
            heightCm: answers.heightCm, units: UnitPreference(weight: weight, length: length), createdBy: .liftTrack,
            createdAt: now, updatedAt: now)
        if let shared {
            let equipment = profile.equipment
            profile = try ProfileDraft(answers).profile(over: shared, today: today)
            profile.equipment = equipment
        }
        let limited = OnboardingGuide.limitedFocus(picked)
        focus = limited
        settings = LiftSettings(selfReportedPhase: phase, updatedAt: now)
        settings.focus = Set(limited)
        self.rooms = rooms
        bodyweightKg = BodyMeasurements.plausibleWeight(answers.bodyweightKg)
        waistCm = BodyMeasurements.plausibleSize(answers.waistCm)
        shouldersCm = BodyMeasurements.plausibleSize(answers.shouldersCm)
    }

    /// Puts the answers' profile over the `shared` one as it is now that setup ends, so that what was typed in Stadig Macro while it was open
    /// isn't lost. Over the one it `began` with, what they changed of that. Where it began with none they stand, and what they left blank
    /// is the other's, with who made it and when.
    mutating func end(over shared: SharedProfile?, begunWith began: SharedProfile?) {
        guard let shared else { return }
        guard let began else {
            if profile.sex == .unspecified { profile.sex = shared.sex }
            profile.birthYear = profile.birthYear ?? shared.birthYear
            profile.heightCm = profile.heightCm ?? shared.heightCm
            (profile.createdBy, profile.createdAt) = (shared.createdBy, shared.createdAt)
            return
        }
        // Asked of everybody, so it's an answer as it stands: the gym is made from it.
        let equipment = profile.equipment
        profile = shared.applying(profile, from: began)
        profile.equipment = equipment
    }

    /// Applies the text just typed in one field. Whether it was refused: empty text clears the field and is fine; text
    /// that isn't wholly a number (any script's decimal digits and at most one '.', ',' or '٫' as the decimal mark, which may trail), or a birth year or a height nobody could have, leaves the field
    /// empty and is refused, so what the screen shows never disagrees with what is kept.
    mutating func apply(_ typed: TypedText, today: Day) throws(LiftCoreError) -> Bool {
        let text = typed.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch typed.field {
        case "birthYear":
            guard !profile.take(birthYear: text, today: today) else { return false }
            profile.birthYear = nil
            return true
        case "height":
            guard !profile.take(height: text) else { return false }
            profile.heightCm = nil
            return true
        case "waist", "shoulders":
            let value = text.isEmpty ? nil : TypedNumber.decimal(text).map(profile.units.length.toCentimetres)
            let kept = BodyMeasurements.plausibleSize(value)
            if typed.field == "waist" { waistCm = kept } else { shouldersCm = kept }
            return !text.isEmpty && kept == nil
        case "bodyweight":
            let value = text.isEmpty ? nil : TypedNumber.decimal(text).map(profile.units.weight.toKilograms)
            bodyweightKg = BodyMeasurements.plausibleWeight(value)
            return !text.isEmpty && bodyweightKg == nil
        default:
            throw .invalidRequest("Unknown field '\(typed.field)'")
        }
    }
}

// MARK: - What's typed of the profile

extension SharedProfile {
    /// Takes a birth year as it was typed; nothing typed clears it. False when it's refused, which changes nothing: digits only, since
    /// "1,992" is not a year, whatever the locale does with a comma, and of a year someone who trains could be born in.
    mutating func take(birthYear text: String, today: Day) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            birthYear = nil
            return true
        }
        guard let year = TypedNumber.whole(text), Self.plausibleBirthYears(on: today).contains(year) else { return false }
        birthYear = year
        return true
    }

    /// The same of a height, in the person's unit. The number its field shows changes nothing: the height behind it may say more.
    mutating func take(height text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            heightCm = nil
            return true
        }
        guard let typed = TypedNumber.decimal(text), let height = Self.plausibleHeight(units.length.toCentimetres(typed)) else { return false }
        if typed != shownHeight { heightCm = height }
        return true
    }

    /// What its field shows, in the person's unit to one decimal.
    var shownHeight: Double? { heightCm.map { (units.length.fromCentimetres($0) * 10).rounded() / 10 } }
}

// MARK: - Looking names up

extension Weekday {
    /// The days with these numbers, each once, in week order.
    static func inWeekOrder(_ numbers: [Int]) throws(LiftCoreError) -> [Weekday] {
        var days: Set<Weekday> = []
        for number in numbers {
            guard let day = Weekday(rawValue: number) else { throw .invalidRequest("No such weekday") }
            days.insert(day)
        }
        return days.sorted()
    }
}

extension RecurringAnswer {
    /// The activity as the editor would save it, or nil when it has no days (the editor can't save one).
    func asActivity() throws(LiftCoreError) -> RecurringActivity? {
        let id = try LiftApp.id(id, "recurring activity")
        let activity: ActivityType = try LiftApp.named(activity, "activity")
        let timeOfDay: TimeOfDay = try LiftApp.named(timeOfDay, "time of day")
        let days = try Weekday.inWeekOrder(weekdays)
        guard !days.isEmpty else { return nil }
        return RecurringActivity(
            id: id, activity: activity, weekdays: days, minutes: Self.snapped(minutes),
            intensity: clamp(intensity, RecurringActivity.editorIntensity.lowerBound, RecurringActivity.editorIntensity.upperBound),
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

    // What setup asks and Settings asks again, in the same words and order.
    static var goals: [ChoiceOption] { OutcomeGoal.cardOrder.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.detail) } }
    static var focusAreas: [ChoiceOption] { PhysiqueRegion.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) } }
    static var experience: [ChoiceOption] { TrainingExperience.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) } }
    static var phases: [ChoiceOption] { SelfReportedPhase.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) } }
    static var sexes: [ChoiceOption] { BiologicalSex.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) } }
    static var activities: [ChoiceOption] { ActivityType.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) } }
    static var timesOfDay: [ChoiceOption] { TimeOfDay.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) } }
}

extension Bounds {
    init(_ range: ClosedRange<Int>, step: Int = 1) { self.init(lower: range.lowerBound, upper: range.upperBound, step: step) }

    static var activityMinutes: Bounds { Bounds(RecurringActivity.editorMinutes, step: RecurringActivity.editorMinuteStep) }
    static var intensity: Bounds { Bounds(RecurringActivity.editorIntensity) }
    static func birthYears(on today: Day) -> Bounds { Bounds(SharedProfile.plausibleBirthYears(on: today)) }
    static func heights(in unit: LengthUnit) -> Bounds { Bounds(SharedProfile.plausibleHeights(in: unit)) }
}

extension ShownMeasures {
    /// The measurements in the person's units, to one decimal: what a field shows once the typing is done.
    init(_ records: OnboardingRecords) {
        let units = records.profile.units
        func shown(_ value: Double?, _ convert: (Double) -> Double) -> Double? {
            value.map { (convert($0) * 10).rounded() / 10 }
        }
        self.init(
            height: records.profile.shownHeight,
            bodyweight: shown(records.bodyweightKg, units.weight.fromKilograms),
            waist: shown(records.waistCm, units.length.fromCentimetres), shoulders: shown(records.shouldersCm, units.length.fromCentimetres))
    }
}

extension OnboardingScreen {
    /// The screen for `step` over `records`, with every list the step might show: Kotlin picks, so the words stay
    /// the engine's. `typedInvalid` says the text just typed was refused.
    init(step: OnboardingStep, guide: OnboardingGuide, records: OnboardingRecords, typedInvalid: Bool, today: Day) {
        let profile = records.profile
        self.init(
            step: step.rawValue, position: guide.position(of: step), count: guide.count,
            canContinue: OnboardingGuide.canContinue(step, goals: profile.goals), isLast: guide.step(after: step) == nil,
            reusedProfile: guide.reusedProfile, answers: OnboardingAnswers(records),
            goals: ChoiceOption.goals,
            pickedGoalLabels: OutcomeGoal.cardOrder.filter { profile.goals.contains($0) }.map(\.label),
            focus: ChoiceOption.focusAreas,
            focusFull: records.focus.count >= LiftSettings.focusLimit, dayOptions: OnboardingGuide.dayOptions,
            minuteOptions: OnboardingGuide.minuteOptions,
            sessionLength: SessionLength.summary(
                minutes: profile.schedule.minutesPerSession, goals: profile.goals, settings: records.settings),
            equipment: EquipmentAccess.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.detail) },
            rooms: Apparatus.allCases.filter(\.isRecovery).map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            experience: ChoiceOption.experience, phases: ChoiceOption.phases, sexes: ChoiceOption.sexes, activities: ChoiceOption.activities,
            timesOfDay: ChoiceOption.timesOfDay,
            newActivity: RecurringAnswer(.starter), activityMinutes: Bounds.activityMinutes, intensity: Bounds.intensity,
            birthYears: Bounds.birthYears(on: today), heights: Bounds.heights(in: profile.units.length), typedInvalid: typedInvalid,
            shown: ShownMeasures(records), assessmentWeeks: profile.experience.assessmentWeeks)
    }
}
