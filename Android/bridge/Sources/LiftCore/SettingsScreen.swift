import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore

extension SettingsScreen {
    init(_ state: LiftApp.ReadState) {
        let settings = state.settings
        self.init(
            profile: state.profile.map(ProfileFactsView.init), gym: GymFactsView(state.gym), conditioning: settings.includeConditioning,
            mobility: settings.offersMobility, autoPrioritise: settings.autoPrioritise, supersets: settings.pairsSupersets,
            setStyles: settings.plansSetStyles, benchmark: settings.benchmark.rawValue,
            benchmarks: EnduranceBenchmark.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            phase: settings.selfReportedPhase?.rawValue, phases: ChoiceOption.phases, macroPhase: state.nutrition?.phase?.kind.label,
            focus: settings.focusInOrder.map(\.rawValue), focusAreas: ChoiceOption.focusAreas, focusLimit: LiftSettings.focusLimit,
            focusFull: settings.focus.count >= LiftSettings.focusLimit,
            proportions: settings.shownProportions(for: state.standards).rawValue,
            proportionTargets: ProportionTargets.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.detail) })
    }
}

extension LiftApp.ReadState {
    /// Whose standards the proportions go by.
    var standards: BiologicalSex { profile?.sex ?? .unspecified }
}

extension LiftSettings {
    /// The areas to bring up, as every list of them is ordered.
    var focusInOrder: [PhysiqueRegion] { PhysiqueRegion.allCases.filter(focus.contains) }
}

extension ProfileFactsView {
    init(_ profile: SharedProfile) {
        self.init(
            goals: OutcomeGoal.cardOrder.filter(profile.goals.contains).map(\.label), daysPerWeek: profile.schedule.daysPerWeek,
            minutes: profile.schedule.minutesPerSession,
            outside: profile.recurring.map { OutsideFactsView(activity: $0.activity.label, weekdays: $0.weekdays.map(\.rawValue)) })
    }
}

extension GymFactsView {
    init(_ gym: Gym) { self.init(name: gym.name, equipment: gym.equipment.count, unit: gym.unit.rawValue) }
}

// MARK: - The profile's pages

extension ProfileDraft {
    init(_ profile: SharedProfile) {
        self.init(
            goals: profile.goals.map(\.rawValue), daysPerWeek: profile.schedule.daysPerWeek,
            minutesPerSession: profile.schedule.minutesPerSession, preferredDays: profile.schedule.preferredDays.map(\.rawValue),
            experience: profile.experience.rawValue, recurring: profile.recurring.map(RecurringAnswer.init), sex: profile.sex.rawValue,
            birthYear: profile.birthYear, heightCm: profile.heightCm, weightUnit: profile.units.weight.rawValue,
            lengthUnit: profile.units.length.rawValue)
    }

    /// What setup's answers say of the profile.
    init(_ answers: OnboardingAnswers) {
        self.init(
            goals: answers.goals, daysPerWeek: answers.daysPerWeek, minutesPerSession: answers.minutesPerSession,
            preferredDays: answers.preferredDays, experience: answers.experience, recurring: answers.recurring, sex: answers.sex,
            birthYear: answers.birthYear, heightCm: answers.heightCm, weightUnit: answers.weightUnit, lengthUnit: answers.lengthUnit)
    }

    /// `latest` with the page's fields in it. Both halves of a page's copy are laid over the same one, so what isn't on the page is never a
    /// change. What `latest` has just so stays as it is, and only another value is held to what the page can set: the days a week can be
    /// none, by Stadig Macro's stepper, and an activity from an iPhone can be 50 minutes, which is on no step of the sheet here.
    func profile(over latest: SharedProfile, today: Day) throws(LiftCoreError) -> SharedProfile {
        let stored = ProfileDraft(latest)
        var profile = latest
        if goals != stored.goals {
            profile.goals = []
            for raw in goals {
                let goal: OutcomeGoal = try LiftApp.named(raw, "goal")
                if !profile.goals.contains(goal) { profile.goals.append(goal) }
            }
        }
        let schedule = TrainingSchedule(daysPerWeek: daysPerWeek, minutesPerSession: minutesPerSession)
        if daysPerWeek != stored.daysPerWeek { profile.schedule.daysPerWeek = schedule.daysPerWeek }
        if minutesPerSession != stored.minutesPerSession { profile.schedule.minutesPerSession = schedule.minutesPerSession }
        if preferredDays != stored.preferredDays { profile.schedule.preferredDays = try Weekday.inWeekOrder(preferredDays) }
        profile.experience = try LiftApp.named(experience, "experience")
        if recurring != stored.recurring {
            profile.recurring = []
            for answer in recurring {
                if let kept = latest.recurring.first(where: { RecurringAnswer($0) == answer }) {
                    profile.recurring.append(kept)
                } else if let activity = try answer.asActivity() {
                    profile.recurring.append(activity)
                }
            }
        }
        profile.sex = try LiftApp.named(sex, "sex")
        if birthYear != stored.birthYear {
            profile.birthYear = birthYear.flatMap { SharedProfile.plausibleBirthYears(on: today).contains($0) ? $0 : nil }
        }
        profile.heightCm = heightCm
        profile.units = UnitPreference(weight: try LiftApp.named(weightUnit, "weight unit"), length: try LiftApp.named(lengthUnit, "length unit"))
        return profile
    }
}

extension ProfileTyping {
    /// Reads what's typed into the page's copy, and answers the fields where it can't be. Such a field counts as what the page started
    /// from, and not as the last of its typing that could be read: these pages save on the way out, over half a year as well, and what
    /// they save can't hang on how much of the typing had been answered by then.
    mutating func read(into edit: inout EditedCopy<SharedProfile>, today: Day) throws(LiftCoreError) -> [String] {
        var refused: [String] = []
        if let birthYear {
            edit.value.birthYear = edit.original.birthYear
            if !edit.value.take(birthYear: birthYear, today: today) { refused.append("birthYear") }
        }
        if let height {
            let unit = edit.value.units.length
            let typedIn: LengthUnit = try LiftApp.named(heightUnit ?? unit.rawValue, "length unit")
            // Said from here on: without it, the number would be read in whichever unit the page is in by the next time.
            heightUnit = typedIn.rawValue
            edit.value.heightCm = edit.original.heightCm
            edit.value.units.length = typedIn
            var taken = edit.value.take(height: height)
            edit.value.units.length = unit
            if taken, typedIn != unit {
                // It's shown in the other unit from here on.
                (self.height, heightUnit) = (nil, nil)
            } else if !taken, typedIn != unit {
                // Somebody who typed inches with centimetres picked, and then saw it.
                taken = edit.value.take(height: height)
                heightUnit = unit.rawValue
            }
            if !taken { refused.append("height") }
        }
        return refused
    }

    /// Lets go of what was typed where the page now has something else than was `read` from it: the profile has moved, and the page with
    /// it. Read again next time, it would be a change that nobody made. A height goes with its unit too, which is what the field says it's
    /// in. What's `refused` was never in there, and stays to be put right: a height in the unit the page has by now, as its limits are.
    mutating func follow(_ profile: SharedProfile, read: SharedProfile, refused: [String]) {
        if profile.birthYear != read.birthYear, !refused.contains("birthYear") { birthYear = nil }
        let unit = profile.units.length
        if refused.contains("height") {
            heightUnit = unit.rawValue
        } else if profile.heightCm != read.heightCm || unit != read.units.length {
            (height, heightUnit) = (nil, nil)
        }
    }
}

extension ProfileEditScreen {
    init(
        _ edit: EditedCopy<SharedProfile>, typing: ProfileTyping, refused: [String], settings: LiftSettings, today: Day, done: AppStatus?
    ) {
        let profile = edit.value
        self.init(
            original: ProfileDraft(edit.original), draft: ProfileDraft(profile), typing: typing, refused: refused,
            goals: ChoiceOption.goals, dayOptions: OnboardingGuide.dayOptions, minuteOptions: OnboardingGuide.minuteOptions,
            sessionLength: SessionLength.summary(minutes: profile.schedule.minutesPerSession, goals: profile.goals, settings: settings),
            experience: ChoiceOption.experience, sexes: ChoiceOption.sexes, birthYears: Bounds.birthYears(on: today),
            heights: Bounds.heights(in: profile.units.length), shownHeight: profile.shownHeight,
            shownUnit: profile.units.length.rawValue,
            activities: ActivityChoices(
                activities: ChoiceOption.activities, timesOfDay: ChoiceOption.timesOfDay, newActivity: RecurringAnswer(.starter),
                minutes: Bounds.activityMinutes, intensity: Bounds.intensity),
            done: done)
    }
}
