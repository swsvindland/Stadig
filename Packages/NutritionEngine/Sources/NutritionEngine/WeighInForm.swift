import Foundation
import SystemCore

/// Weighing in by hand: what the form opens with, how a nudge moves it, which weights and times it takes, and what can be done to
/// one kept. Reading what's typed, and rounding what's shown, are the screen's.
public enum WeighInForm {
    /// How many of the last weigh-ins it lists.
    public static let recent = 10

    /// The last weight that counts, as the trend has it: one ignored is no place to start from, nor one nobody could be, as a damaged
    /// backup's is. `weighIns` are in order of time.
    public static func latest(_ weighIns: [WeighIn]) -> WeighIn? { weighIns.last(where: Weight.counts) }

    /// One step lighter or heavier: 0.1 kg, or 0.2 lb. From nothing when there's no weight yet, and never below it.
    public static func nudged(_ value: Double?, by direction: Double, in unit: WeightUnit) -> Double {
        let step = unit == .kg ? 0.1 : 0.2
        return max(0, (value ?? 0) + direction * step)
    }

    /// The weight in kilograms, while it's one a person could be (the trend's own rule).
    public static func kg(_ value: Double?, in unit: WeightUnit) -> Double? {
        guard let value else { return nil }
        let kg = unit.toKilograms(value)
        return Weight.isPlausible(kg: kg) ? kg : nil
    }

    /// The last weight kept, in `unit`, to start from, and when: now, or the morning of another day being looked at.
    public static func start(
        _ weighIns: [WeighIn], in unit: WeightUnit, day: Day, today: Day, now: Date, calendar: Calendar
    ) -> (value: Double?, date: Date) {
        (latest(weighIns).map { unit.fromKilograms($0.kg) }, day == today ? now : day.at(hour: 7, minute: 0, calendar: calendar))
    }

    /// The weigh-in to keep. Nil for a time to come.
    public static func weighIn(kg: Double, at date: Date, now: Date) -> WeighIn? {
        guard date <= now else { return nil }
        return WeighIn(date: date, kg: kg, updatedAt: now)
    }

    /// The weigh-in ignored (a misread, or weighed after a big meal) or used again.
    public static func excluding(_ excluded: Bool, _ weighIn: WeighIn, at now: Date) -> WeighIn {
        var weighIn = weighIn
        weighIn.excluded = excluded
        weighIn.updatedAt = now
        return weighIn
    }

    /// Whether it was typed by hand. One from the health store can only be ignored: deleted, it would come back from there.
    public static func canDelete(_ weighIn: WeighIn) -> Bool {
        switch weighIn.source {
        case .manual: true
        case .health: false
        }
    }
}
