import Foundation
import SystemCore

/// Setup's steps, in order.
public enum MacroOnboardingStep: String, CaseIterable, Sendable { case welcome, about, weight, health, start }

/// A minute of setup: which steps a person is asked, what each one allows, and what their answers
/// mean. The iOS view and the Android screens both follow it.
public enum MacroOnboarding {
    /// The answers setup starts from: no goals, 1–3 years of training, made by Stadig Macro.
    public static func fresh(units: UnitPreference, now: Date) -> SharedProfile {
        SharedProfile(goals: [], experience: .intermediate, units: units, createdBy: .macroTrack, createdAt: now, updatedAt: now)
    }

    // MARK: Steps

    /// The steps the ruler counts, without the welcome. `health` false leaves Health's out.
    public static func counted(health: Bool) -> [MacroOnboardingStep] {
        MacroOnboardingStep.allCases.filter { $0 != .welcome && (health || $0 != .health) }
    }

    /// The step after, or nil when setup finishes there: no weight means no starting point to show.
    /// `hasStart` is whether there's one (`startingPoint`).
    public static func next(after step: MacroOnboardingStep, health: Bool, reused: Bool, hasStart: Bool) -> MacroOnboardingStep? {
        switch step {
        case .welcome: reused ? .weight : .about
        case .about: .weight
        case .weight: health ? .health : hasStart ? .start : nil
        case .health: hasStart ? .start : nil
        case .start: nil
        }
    }

    /// The step before, or nil at the welcome. A setup reused from another app skipped About you on
    /// the way in.
    public static func before(_ step: MacroOnboardingStep, health: Bool, reused: Bool) -> MacroOnboardingStep? {
        switch step {
        case .welcome: nil
        case .about: .welcome
        case .weight: reused ? .welcome : .about
        case .health: .weight
        case .start: health ? .health : .weight
        }
    }

    /// About you needs a goal; the height and the weight may be empty, but not implausible. The numbers are the ones a person
    /// could have, nil for what was typed when it isn't one. A caller that leaves the height out isn't held by it.
    public static func canContinue(
        _ step: MacroOnboardingStep, goals: [OutcomeGoal], heightTyped: Bool = false, heightCm: Double? = nil, weightTyped: Bool,
        weightKg: Double?
    ) -> Bool {
        switch step {
        case .about: !goals.isEmpty && (!heightTyped || heightCm != nil)
        case .weight: !weightTyped || weightKg != nil
        case .welcome, .health, .start: true
        }
    }

    // MARK: Answers

    /// The year the picker shows: the profile's, unless there's none or it's one nobody could be
    /// born in (bad data from another app), then 1990.
    public static func birthYear(of profile: SharedProfile, today: Day) -> Int {
        let birthYears = SharedProfile.plausibleBirthYears(on: today)
        return profile.birthYear.flatMap { birthYears.contains($0) ? $0 : nil } ?? 1990
    }

    /// The weight typed, while it's one a person could be (the trend's own rule): a weight typed
    /// in the wrong unit, or a typo, isn't the first weigh-in.
    public static func weightKg(_ typed: Double?, unit: WeightUnit) -> Double? {
        guard let typed else { return nil }
        let kg = unit.toKilograms(typed)
        return Weight.isPlausible(kg: kg) ? kg : nil
    }

    /// The height typed, in centimetres, once it's above zero; anything else (nothing typed, or not a
    /// number) leaves `current`, the profile's.
    public static func heightCm(_ typed: Double?, unit: LengthUnit, current: Double?) -> Double? {
        guard let typed, typed > 0 else { return current }
        return unit.toCentimetres(typed)
    }

    /// The numbers the starting point shows, from the answers and today's weight; nil without one.
    public static func startingPoint(profile: SharedProfile, weightKg: Double?, today: Day) -> StartingPoint? {
        guard let weightKg else { return nil }
        var profile = profile
        profile.birthYear = profile.birthYear ?? birthYear(of: profile, today: today)
        return StartingPoint.make(profile: profile, weightKg: weightKg, today: today)
    }

    /// The profile finishing saves. What the picker showed is what's saved. A setup reused from
    /// another app skips the picker, so its year is kept as it is unless there's none.
    public static func answered(_ profile: SharedProfile, reused: Bool, today: Day) -> SharedProfile {
        var profile = profile
        if !reused || profile.birthYear == nil { profile.birthYear = birthYear(of: profile, today: today) }
        return profile
    }
}

/// What finishing setup saves: the shared answers and Stadig Macro's own settings, which start the
/// assessment, and the first weigh-in. Each is nil when the store already has it: when setup was
/// already done on another device and has just synced in, it's kept as it is (its profile, settings
/// and assessment), not started again.
public struct MacroSetup: Sendable {
    public var profile: SharedProfile?
    public var settings: MacroSettings?
    public var weighIn: WeighIn?

    /// `hasProfile`, `settings` and `weighIns` are what the store has now, not copies in memory.
    /// `timeZone` is the one `today` was read in, so a weigh-in stored earlier today is found by the
    /// same day.
    public static func finishing(
        _ profile: SharedProfile, weightKg: Double?, hasProfile: Bool, settings: [MacroSettings], weighIns: [WeighIn], today: Day,
        now: Date, timeZone: TimeZone
    ) -> MacroSetup {
        var setup = MacroSetup()
        let synced = MacroSettings.inForce(settings)
        if synced?.onboardedAt == nil || !hasProfile {
            var profile = profile
            profile.updatedAt = now
            setup.profile = profile
            var s = synced ?? MacroSettings(id: MacroSettings.singletonID)
            s.onboardedAt = now
            s.assessmentStart = today
            s.updatedAt = now
            setup.settings = s
        }
        if let weightKg, !weighIns.contains(where: { Day($0.date, timeZone: timeZone) == today }) {
            setup.weighIn = WeighIn(date: now, kg: weightKg, updatedAt: now)
        }
        return setup
    }
}
