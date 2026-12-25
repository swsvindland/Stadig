import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore

// Setup's answers as Kotlin sends them, what they mean, and the screen made of them. The rules are `MacroOnboarding`'s, which
// iOS's onboarding follows too. Nothing here reads the clock, the zone or the device's locale: `now`, `today` and the locale
// tag come in.

/// Setup's answers as the profile that will hold them, with the two numbers as they were typed.
struct OnboardingRecords {
    var profile: SharedProfile
    var heightText: String
    var weightText: String

    /// Where a new person starts: the region's units and nothing typed.
    init(locale: Locale, now: Date) {
        profile = MacroOnboarding.fresh(units: .regional(for: locale), now: now)
        heightText = ""
        weightText = ""
    }

    /// The answers as the profile holds them: names looked up (an unknown one is `.invalidRequest`), each goal once, and a week
    /// kept to its seven days. `now` stamps the profile.
    init(_ answers: MacroOnboardingAnswers, now: Date) throws(MacroCoreError) {
        let weight: WeightUnit = try Self.named(answers.weightUnit, "weight unit")
        let units = UnitPreference(weight: weight, length: weight == .kg ? .cm : .inch)
        profile = MacroOnboarding.fresh(units: units, now: now)
        for raw in answers.goals {
            let goal: OutcomeGoal = try Self.named(raw, "goal")
            if !profile.goals.contains(goal) { profile.goals.append(goal) }
        }
        profile.sex = try Self.named(answers.sex, "sex")
        profile.birthYear = answers.birthYear
        profile.experience = try Self.named(answers.experience, "experience")
        // Set on the schedule, whose initializer has no week without training: setup's stepper goes down to 0.
        profile.schedule.daysPerWeek = clamp(answers.daysPerWeek, 0, 7)
        profile.heightCm = MacroOnboarding.heightCm(Self.number(answers.heightText), unit: units.length, current: nil)
        heightText = answers.heightText
        weightText = answers.weightText
    }

    /// Whether anything is typed for the height: an empty one is fine, and an average one is used.
    var heightTyped: Bool { !heightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Whether what's typed isn't a height a person could be, which the profile never holds (`SharedProfile.plausibleHeight`).
    var heightRefused: Bool { heightTyped && profile.heightCm == nil }

    /// Whether anything is typed for the weight: an empty one is fine, and setup ends there.
    var weightTyped: Bool { !weightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The weight typed, when it's one a person could be.
    var weightKg: Double? { MacroOnboarding.weightKg(Self.number(weightText), unit: profile.units.weight) }

    /// The number typed, in any script's digits. One past a million isn't one, as on iOS (`FoodUnits.parseCount`): nobody means
    /// it, and the calories worked out from it wouldn't fit Kotlin's `Int`.
    private static func number(_ text: String) -> Double? {
        TypedNumber.decimal(text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0 <= 1_000_000 ? $0 : nil }
    }

    private static func named<Value: RawRepresentable>(_ raw: String, _ what: String) throws(MacroCoreError) -> Value
    where Value.RawValue == String {
        guard let value = Value(rawValue: raw) else { throw .invalidRequest("Unknown \(what) '\(raw)'") }
        return value
    }

    // MARK: Steps

    /// Android has no health link yet, and shares no setup with Stadig Lift.
    private static let health = false
    private static let reused = false

    /// The steps the ruler counts.
    static let counted = MacroOnboarding.counted(health: health)

    /// A step's name as Kotlin sends it: one setup asks here.
    static func step(_ raw: String) throws(MacroCoreError) -> MacroOnboardingStep {
        guard let step = MacroOnboardingStep(rawValue: raw), step == .welcome || counted.contains(step) else {
            throw .invalidRequest("Unknown step '\(raw)'")
        }
        return step
    }

    func canContinue(_ step: MacroOnboardingStep) -> Bool {
        MacroOnboarding.canContinue(
            step, goals: profile.goals, heightTyped: heightTyped, heightCm: profile.heightCm, weightTyped: weightTyped, weightKg: weightKg)
    }

    /// The step after, or nil when setup finishes there.
    func next(after step: MacroOnboardingStep) -> MacroOnboardingStep? {
        MacroOnboarding.next(after: step, health: Self.health, reused: Self.reused, hasStart: weightKg != nil)
    }

    /// The step a move reaches. A forward one holds while the step needs an answer, and where setup finishes; one back from the
    /// welcome stays there.
    func moved(from step: MacroOnboardingStep, by move: Int) throws(MacroCoreError) -> MacroOnboardingStep {
        switch move {
        case 0: step
        case 1: canContinue(step) ? next(after: step) ?? step : step
        case -1: MacroOnboarding.before(step, health: Self.health, reused: Self.reused) ?? step
        default: throw .invalidRequest("A move is -1, 0 or 1, not \(move)")
        }
    }

    /// The profile finishing saves.
    func answered(today: Day) -> SharedProfile { MacroOnboarding.answered(profile, reused: Self.reused, today: today) }
}

// MARK: - The screen

extension MacroOnboardingAnswers {
    /// The records as answers: what Kotlin shows and sends again.
    init(_ records: OnboardingRecords) {
        let profile = records.profile
        self.init(
            goals: profile.goals.map(\.rawValue), weightUnit: profile.units.weight.rawValue, sex: profile.sex.rawValue,
            birthYear: profile.birthYear, heightText: records.heightText, daysPerWeek: profile.schedule.daysPerWeek,
            experience: profile.experience.rawValue, weightText: records.weightText)
    }
}

extension MacroOnboardingScreen {
    /// The screen for `step` over `records`, with every list the step might show: the words stay the engine's.
    init(step: MacroOnboardingStep, records: OnboardingRecords, today: Day) {
        let profile = records.profile
        let birthYears = SharedProfile.plausibleBirthYears(on: today)
        let heights = SharedProfile.plausibleHeights(in: profile.units.length)
        let start = step == .start ? MacroOnboarding.startingPoint(profile: profile, weightKg: records.weightKg, today: today) : nil
        self.init(
            step: step.rawValue, position: OnboardingRecords.counted.firstIndex(of: step).map { $0 + 1 } ?? 0,
            count: OnboardingRecords.counted.count, answers: MacroOnboardingAnswers(records),
            goals: OutcomeGoal.allCases.map { MacroChoice(id: $0.rawValue, label: $0.label) },
            sexes: BiologicalSex.allCases.map { MacroChoice(id: $0.rawValue, label: $0.label) },
            experiences: TrainingExperience.allCases.map { MacroChoice(id: $0.rawValue, label: $0.label) },
            birthYear: MacroOnboarding.birthYear(of: profile, today: today), firstYear: birthYears.lowerBound, lastYear: birthYears.upperBound,
            weightSymbol: profile.units.weight.symbol, lengthSymbol: profile.units.length.symbol,
            heightRefused: records.heightRefused, shortestHeight: heights.lowerBound, tallestHeight: heights.upperBound,
            weightRefused: records.weightTyped && records.weightKg == nil, canContinue: records.canContinue(step),
            finishes: records.canContinue(step) && records.next(after: step) == nil, start: start.map(MacroStart.init))
    }
}

extension MacroStart {
    init(_ point: StartingPoint) {
        let shares = point.shares
        self.init(
            kcal: Int(whole: point.kcal), protein: MacroShare(grams: point.protein, share: shares.protein),
            carbs: MacroShare(grams: point.carbs, share: shares.carbs), fat: MacroShare(grams: point.fat, share: shares.fat),
            assessmentDays: point.assessmentDays)
    }
}

extension MacroShare {
    /// A half rounds to the even percent, as iOS's percent format does.
    init(grams: Double, share: Double) {
        self.init(grams: Int(whole: grams), percent: Int(whole: (share * 100).rounded(.toNearestOrEven)), share: share)
    }
}
