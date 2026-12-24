import Foundation
import SystemCore

/// The life modes Stadig Macro starts and lists. An injury is Stadig Lift's to start, and is listed
/// here like the rest.
public enum MacroLifeModes: String, CaseIterable, Sendable {
    case vacation, ill, crunch

    /// One as its editor opens on it: from today, a vacation or a crunch for a week and an illness until
    /// it's better.
    public func period(from today: Day, id: UUID, now: Date) -> LifeModePeriod {
        switch self {
        case .vacation: LifeModePeriod(id: id, kind: .vacation, start: today, createdBy: .macroTrack, updatedAt: now).edited(openEnded: false)
        case .ill: LifeModePeriod(id: id, kind: .illness(.systemic), start: today, createdBy: .macroTrack, updatedAt: now)
        case .crunch:
            LifeModePeriod(id: id, kind: .crunch(CrunchDials()), start: today, createdBy: .macroTrack, updatedAt: now).edited(openEnded: false)
        }
    }

    /// The periods Settings lists, in the order given: those running or ahead, one that ends today
    /// among them.
    public static func listed(_ periods: [LifeModePeriod], today: Day) -> [LifeModePeriod] {
        periods.filter { ($0.end ?? today) >= today }
    }

    /// Whether its editor offers "End today". A period that hasn't started has nothing to end: delete it
    /// instead.
    public static func canEndToday(_ period: LifeModePeriod, today: Day) -> Bool { period.start <= today }
}
