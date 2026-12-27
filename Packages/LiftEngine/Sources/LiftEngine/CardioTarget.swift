import ExerciseLibrary
import Foundation
import SystemCore

/// The two numbers a cardio piece is asked for and takes back, in stored units.
public struct CardioNumbers: Codable, Hashable, Sendable {
    public var intensity: Double
    public var amount: Double

    public init(intensity: Double, amount: Double) {
        self.intensity = intensity
        self.amount = amount
    }
}

extension CardioNumbers {
    /// As they were written, within a million of anything a machine counts: they're said as whole numbers, and more is from a damaged file.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        intensity = Self.held(try c.decode(Double.self, forKey: .intensity))
        amount = Self.held(try c.decode(Double.self, forKey: .amount))
    }

    static func held(_ value: Double) -> Double { clamp(value, 0, 1_000_000) }
}

/// What today's cardio piece asks for, worked out from the piece's own logs and never stored beyond the session.
public struct CardioTarget: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Nothing to go on yet: do it at a level you can hold, and say what that was.
        case baseline
        /// Whatever the rules ask next; after a miss that can be the same or less.
        case progress
        /// Too long for this day's slice, so the same intensity for the minutes there are; it counts neither for nor against the progression.
        case held
        /// A deload week or the first week back: the same intensity at the window's bottom; it doesn't count either.
        case easy
    }

    public var kind: Kind
    public var spec: CardioSpec
    public var distance: DistanceUnit
    /// Nil for a baseline.
    public var intensity: Double?
    /// Nil for a steady baseline and a steady held piece, which are for a time.
    public var amount: Double?
    /// The incline or the easy interval's level, from last time.
    public var setting: Double?
    /// The minutes the day gives it.
    public var slice: Int
    public var window: ClosedRange<Int>

    public init(
        kind: Kind, spec: CardioSpec, distance: DistanceUnit, intensity: Double? = nil, amount: Double? = nil, setting: Double? = nil,
        slice: Int, window: ClosedRange<Int>
    ) {
        self.kind = kind
        self.spec = spec
        self.distance = distance
        self.intensity = intensity
        self.amount = amount
        self.setting = setting
        self.slice = slice
        self.window = window
    }

    /// Both numbers, or nil.
    public var numbers: CardioNumbers? {
        guard let intensity, let amount else { return nil }
        return CardioNumbers(intensity: intensity, amount: amount)
    }

    /// Whether it counts toward the next target: a baseline sets one and a progress piece moves it; a held or easy piece neither.
    public var counts: Bool { kind == .baseline || kind == .progress }
}

extension CardioTarget {
    /// As it was written, its numbers held as `CardioNumbers` are and its minutes to a day. Steps or ends no machine has can't be read,
    /// which leaves the piece for its minutes (`ConditioningPlan`): with a step of next to nothing there's no end of them to go through.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        spec = try c.decode(CardioSpec.self, forKey: .spec)
        guard spec.intensity.isAMachines, spec.amount.isAMachines else {
            throw DecodingError.dataCorruptedError(forKey: .spec, in: c, debugDescription: "Not in any machine's steps")
        }
        distance = try c.decode(DistanceUnit.self, forKey: .distance)
        intensity = try c.decodeIfPresent(Double.self, forKey: .intensity).map(CardioNumbers.held)
        amount = try c.decodeIfPresent(Double.self, forKey: .amount).map(CardioNumbers.held)
        setting = try c.decodeIfPresent(Double.self, forKey: .setting).map(CardioNumbers.held)
        let day = 0...24 * 60
        slice = clamp(try c.decode(Int.self, forKey: .slice), day.lowerBound, day.upperBound)
        window = try c.decode(ClosedRange<Int>.self, forKey: .window).clamped(to: day)
    }
}

extension CardioMeasure {
    /// Whether it steps by something and stays where a number can be said.
    fileprivate var isAMachines: Bool {
        let steps = 0.001...1_000_000.0
        let values = 0...1_000_000.0
        return steps.contains(step) && mileStep.map(steps.contains) ?? true && values.contains(start) && values.contains(range.lowerBound)
            && values.contains(range.upperBound)
    }
}

/// What the person confirmed after a piece.
public struct CardioResult: Codable, Hashable, Sendable {
    public var numbers: CardioNumbers?
    public var setting: Double?
    public var rating: SetRating?
    public var seconds: Int?

    public init(numbers: CardioNumbers? = nil, setting: Double? = nil, rating: SetRating? = nil, seconds: Int? = nil) {
        self.numbers = numbers
        self.setting = setting
        self.rating = rating
        self.seconds = seconds
    }
}

extension CardioResult {
    // As in the log it becomes (`ConditioningLog`), and held as that is: a change from a Watch a version ahead still logs the piece.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        numbers = (try? c.decodeIfPresent(CardioNumbers.self, forKey: .numbers)) ?? nil
        setting = try c.decodeIfPresent(Double.self, forKey: .setting).map(CardioNumbers.held)
        rating = (try? c.decodeIfPresent(SetRating.self, forKey: .rating)) ?? nil
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds).map { clamp($0, 0, 100_000_000) }
    }
}

public enum CardioText {
    public static func rating(_ rating: SetRating) -> String {
        switch rating {
        case .green: "Easy"
        case .orange: "Just right"
        case .red: "Didn't finish"
        }
    }
}

extension CardioTarget {
    /// The incline as a person says it; nil for a piece without one.
    var settingText: String? {
        guard spec.setting == .incline, let setting else { return nil }
        return "\(setting.formatted(.number.precision(.fractionLength(0...1))))% incline"
    }
}

extension ConditioningPlan {
    /// What the piece asks for in a line, with the interval pattern as before ("60s on / 60s off").
    public var summary: String {
        let pattern = style == .intervals ? workSeconds.flatMap { work in restSeconds.map { "\(work)s on / \($0)s off" } } : nil
        guard let target else {
            return "\(minutes) min · \(pattern ?? (style == .intervals ? "intervals" : "steady"))"
        }
        let intensity = CardioScale(target.spec.intensity, distance: target.distance)
        let amount = CardioScale(target.spec.amount, distance: target.distance)
        let about = "about \(minutes) min"
        func parts(_ items: String?...) -> String { items.compactMap { $0 }.joined(separator: " · ") }

        guard target.kind != .baseline, let value = target.intensity else {
            let word =
                switch target.spec.intensity.unit {
                case .level: "a level"
                case .speed: "a speed"
                default: "a pace"
                }
            if let work = workSeconds, let rest = restSeconds, style == .intervals, work + rest > 0 {
                let rounds = target.amount.map { max(1, Int($0.rounded())) } ?? max(1, Int((Double(minutes * 60) / Double(work + rest)).rounded()))
                return parts("\(rounds) \(rounds == 1 ? "round" : "rounds") at \(word) you can hold", pattern, about)
            }
            return "\(minutes) minutes at \(word) you can hold"
        }
        let level = intensity.text(value).capitalizedFirst
        if style == .intervals {
            let rounds = target.amount.map { amount.text($0) } ?? "\(minutes) min"
            return parts("\(level) for \(rounds)", pattern, about)
        }
        if target.kind == .held || target.amount == nil {
            return parts("\(level) for \(minutes) min", target.settingText)
        }
        return parts("\(level) until \(amount.text(target.amount ?? 0))", target.settingText, about)
    }
}

extension ConditioningPlan {
    /// What to do, without the rest of the summary: "Level 8 until 120 floors", "12 minutes at a level you can hold", "15 min".
    /// It has no " · " in it.
    public var shortSummary: String { summary.components(separatedBy: " · ").first ?? summary }

    /// Where there's room for a word or two, beside the Dynamic Island's camera: what the machine is set to, or the minutes.
    public var shortest: String {
        guard let target, target.kind != .baseline, let intensity = target.intensity else { return "\(minutes) min" }
        return CardioScale(target.spec.intensity, distance: target.distance).text(intensity).capitalizedFirst
    }
}

extension LiveItem {
    /// What the Lock Screen says is up for an item with no sets to count: that it's a mobility test, or what a cardio piece asks
    /// for, which is read there on the machine. Nil for sets, which say which one it is.
    public var upNow: String? { mobilityTest != nil ? "Mobility test" : cardioPlan?.shortSummary }
}

extension ConditioningLog {
    /// "Level 8 · 120 floors · 15 min", or just the minutes without numbers or a spec.
    public func summary(_ spec: CardioSpec?, distance: DistanceUnit) -> String {
        guard let spec, let numbers else { return "\(minutes) min" }
        let intensity = CardioScale(spec.intensity, distance: distance).text(numbers.intensity).capitalizedFirst
        return "\(intensity) · \(CardioScale(spec.amount, distance: distance).text(numbers.amount)) · \(minutes) min"
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
