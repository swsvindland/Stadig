import ExerciseLibrary
import Foundation
import SystemCore

/// The questions of Day 0, in the order they're asked.
public enum OnboardingStep: String, CaseIterable, Codable, Sendable, Comparable {
    case welcome, goals, focus, schedule, equipment, experience, outside, body, phase, health, ready

    public static func < (a: OnboardingStep, b: OnboardingStep) -> Bool { a.order < b.order }

    private var order: Int {
        switch self {
        case .welcome: 0
        case .goals: 1
        case .focus: 2
        case .schedule: 3
        case .equipment: 4
        case .experience: 5
        case .outside: 6
        case .body: 7
        case .phase: 8
        case .health: 9
        case .ready: 10
        }
    }
}

/// Which questions a person is asked, where they are in them, and what each one allows. The iOS
/// views and the Android screens both follow it.
public struct OnboardingGuide: Hashable, Sendable {
    /// Another app in the family already set up the shared profile.
    public var reusedProfile: Bool
    /// Stadig Macro has a plan, so it has already asked about the phase.
    public var nutritionPlanned: Bool
    /// The platform can read Health: where it can't, its step is left out.
    public var healthAvailable: Bool

    public init(reusedProfile: Bool, nutritionPlanned: Bool, healthAvailable: Bool) {
        self.reusedProfile = reusedProfile
        self.nutritionPlanned = nutritionPlanned
        self.healthAvailable = healthAvailable
    }

    public var steps: [OnboardingStep] {
        OnboardingStep.allCases.filter { step in
            if step == .phase { return !nutritionPlanned }
            if step == .health { return healthAvailable }
            // The focus is Stadig Lift's own, so it's asked even when the shared setup is reused.
            if reusedProfile { return [.welcome, .focus, .equipment, .phase, .health, .ready].contains(step) }
            return true
        }
    }

    /// By order, so a step that dropped out of the list (Stadig Macro took the phase) still has a place.
    public func position(of step: OnboardingStep) -> Int {
        steps.lastIndex { $0 <= step } ?? 0
    }

    /// The welcome isn't counted.
    public var count: Int { steps.count - 1 }

    /// By step order, not position in the list: the list can change under the current step (Stadig
    /// Macro set up meanwhile drops the phase question), and that step still needs a way on.
    public func step(after step: OnboardingStep) -> OnboardingStep? {
        steps.first { $0 > step }
    }

    public func step(before step: OnboardingStep) -> OnboardingStep? {
        steps.last { $0 < step }
    }

    public static func canContinue(_ step: OnboardingStep, goals: some Collection<OutcomeGoal>) -> Bool {
        switch step {
        case .goals: !goals.isEmpty
        default: true
        }
    }

    /// The region tapped: picked ones come off, and a new one joins only while there's room (quick
    /// taps can land before a row shows as full).
    public static func toggling(_ region: PhysiqueRegion, in focus: Set<PhysiqueRegion>) -> Set<PhysiqueRegion> {
        var focus = focus
        if focus.contains(region) {
            focus.remove(region)
        } else if focus.count < LiftSettings.focusLimit {
            focus.insert(region)
        }
        return focus
    }

    /// The first `LiftSettings.focusLimit` distinct regions, in the order picked.
    public static func limitedFocus(_ picked: [PhysiqueRegion]) -> [PhysiqueRegion] {
        var seen: Set<PhysiqueRegion> = []
        let distinct = picked.filter { seen.insert($0).inserted }
        return Array(distinct.prefix(LiftSettings.focusLimit))
    }

    public static let dayOptions: [Int] = Array(1...6)
    public static let minuteOptions: [Int] = [30, 45, 60, 75, 90]
}

/// The records onboarding ends with.
public enum OnboardingCompletion {
    /// The preset for the equipment, answering the recovery rooms, named for the equipment, saved at `now`.
    public static func gym(equipment: EquipmentAccess, unit: WeightUnit, rooms: Set<Apparatus>, now: Date) -> Gym {
        var gym = Gym.preset(equipment, unit: unit).answeringRecovery(rooms)
        gym.name = equipment.label
        gym.updatedAt = now
        return gym
    }

    /// nil when nothing was given. Over the day's `stored` one, when it has one already, only what was given changes.
    public static func measurements(
        weightKg: Double?, waistCm: Double?, shouldersCm: Double?, on day: Day, over stored: BodyMeasurements? = nil
    ) -> BodyMeasurements? {
        guard weightKg != nil || waistCm != nil || shouldersCm != nil else { return nil }
        var measurements = stored ?? BodyMeasurements(day: day)
        if let weightKg { measurements.weightKg = weightKg }
        if let waistCm { measurements.waistCm = waistCm }
        if let shouldersCm { measurements.shouldersCm = shouldersCm }
        return measurements
    }

    /// The settings to save once onboarding is done, or nil when another device already finished it.
    public static func settings(
        _ answers: LiftSettings, gym: Gym, stored: [LiftSettings], mesocycles: [Mesocycle], today: Day, now: Date
    ) -> LiftSettings? {
        guard !stored.contains(where: { $0.onboardedAt != nil }) else { return nil }
        var settings = answers
        // Under the one id every device uses, so two devices set up apart converge on the newest.
        settings.id = LiftSettings.singletonID
        settings.gymID = gym.id
        settings.onboardedAt = now
        // A block that synced in ahead of its settings carries on, counted from its start.
        settings.assessmentStart = mesocycles.map(\.block.start).min() ?? today
        if settings.selfReportedPhase != nil { settings.selfReportedPhaseSince = today }
        settings.updatedAt = now
        return settings
    }
}

extension RecurringActivity {
    /// What "add" starts from: a class twice a week.
    public static var starter: RecurringActivity {
        RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 60)
    }

    public static let editorMinutes: ClosedRange<Int> = 15...240
    public static let editorMinuteStep = 15
    public static let editorIntensity: ClosedRange<Int> = 1...10
}
