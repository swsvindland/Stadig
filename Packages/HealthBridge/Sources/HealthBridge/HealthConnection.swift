import Foundation

#if canImport(HealthKit)
import HealthKit
#endif

/// What Stadig Macro may save to Health on this device, as far as Health says. Permission is each
/// device's own and never syncs. Health doesn't say whether reading was allowed, so neither does this.
public enum HealthConnection: Hashable, Sendable {
    /// No Health here (the Mac), or the bridge is switched off (`HealthBridge.disable()`).
    case unavailable
    /// Not asked on this device yet. It's the one state in which asking shows the system's sheet:
    /// iOS shows it once, and after that the answer changes only in the Health app.
    case notAsked
    /// Food and weigh-ins are both allowed.
    case connected
    /// Food is allowed and weigh-ins aren't.
    case foodOnly
    /// Weigh-ins are allowed and food isn't.
    case weighInsOnly
    /// Asked, and neither is allowed.
    case off

    /// How the person answered for one kind of sample; nil while they haven't been asked.
    init(food: Bool?, weighIns: Bool?) {
        switch (food, weighIns) {
        case (nil, _), (_, nil): self = .notAsked
        case (true?, true?): self = .connected
        case (true?, false?): self = .foodOnly
        case (false?, true?): self = .weighInsOnly
        case (false?, false?): self = .off
        }
    }

    public var savesFood: Bool { self == .connected || self == .foodOnly }
    public var savesWeighIns: Bool { self == .connected || self == .weighInsOnly }
}

/// The three macros Health has a switch for beside a food's energy. With one off, foods are still
/// saved, only without it, which `HealthConnection` doesn't show.
public enum HealthMacro: String, CaseIterable, Hashable, Sendable {
    case protein, carbs, fat
}

/// What Stadig Lift may save to Health on this device. It goes by workouts, the one thing every
/// session writes; reading isn't in it, since Health doesn't say whether that was allowed.
public enum TrainingHealthConnection: Hashable, Sendable {
    /// No Health here, or the bridge is switched off.
    case unavailable
    /// Not asked on this device yet, so asking shows the system's sheet.
    case notAsked
    case connected
    /// Asked, and saving workouts isn't allowed.
    case off
}

extension HealthBridge {
    /// What this device allows Stadig Lift to save now. Asks nothing. Off the caller's actor, as
    /// `nutritionConnection` is.
    @concurrent
    public func trainingConnection() async -> TrainingHealthConnection {
        #if canImport(HealthKit)
        guard let store else { return .unavailable }
        switch store.authorizationStatus(for: HKObjectType.workoutType()) {
        case .notDetermined: return .notAsked
        case .sharingAuthorized: return .connected
        default: return .off
        }
        #else
        return .unavailable
        #endif
    }

    /// The macros Health won't take from Stadig Macro on this device now, in the order the app shows
    /// them. Read it beside `nutritionConnection`: before the person has been asked, it's all three.
    @concurrent
    public func macrosTurnedOff() async -> [HealthMacro] {
        #if canImport(HealthKit)
        guard let store else { return [] }
        return HealthMacro.allCases.filter { macro in
            HealthTypes.dietary.contains { $0.key == macro.rawValue && store.authorizationStatus(for: $0.type) != .sharingAuthorized }
        }
        #else
        return []
        #endif
    }

    /// What this device allows Stadig Macro to save now. Asks nothing, and can change whenever the
    /// person has been in the Health app, so read it again when the app comes to the front. Food goes
    /// by its energy, which every food saved has and `saveFoods` goes by too.
    ///
    /// Off the caller's actor: HealthKit's status calls wait for the health daemon to answer, which can
    /// take seconds just after the device starts, and on the main thread that's a frozen launch.
    @concurrent
    public func nutritionConnection() async -> HealthConnection {
        #if canImport(HealthKit)
        guard let store else { return .unavailable }
        func allowed(_ type: HKQuantityType) -> Bool? {
            switch store.authorizationStatus(for: type) {
            case .notDetermined: nil
            case .sharingAuthorized: true
            default: false
            }
        }
        return HealthConnection(food: allowed(HKQuantityType(.dietaryEnergyConsumed)), weighIns: allowed(HealthTypes.bodyMass))
        #else
        return .unavailable
        #endif
    }
}
