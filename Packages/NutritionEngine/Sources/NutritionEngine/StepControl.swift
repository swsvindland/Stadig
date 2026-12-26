/// Where a control of − and + goes next, as SwiftUI's own `Stepper` does: a step on from where it stands, held in its range, and
/// nowhere from an end. A value outside the range, which an older version or a damaged backup may have left, comes to its nearer end.
enum StepControl {
    static func next(after value: Double, by step: Double, from least: Double, to most: Double) -> Double? {
        let next = min(max(least, value + step), most)
        return next > value ? next : nil
    }

    static func next(before value: Double, by step: Double, from least: Double, to most: Double) -> Double? {
        let next = min(max(least, value - step), most)
        return next < value ? next : nil
    }
}
