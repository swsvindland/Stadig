import Foundation
import SystemCore

/// How hungry the week was, asked at the weekly check-in.
public enum Hunger: String, Codable, Sendable, CaseIterable {
    case notReally, some, aLot, allTheTime

    public var label: String {
        switch self {
        case .notReally: "Not really"
        case .some: "Some"
        case .aLot: "A lot"
        case .allTheTime: "All the time"
        }
    }
}

/// How tired the week was.
public enum Tiredness: String, Codable, Sendable, CaseIterable {
    case fresh, fine, tired, wipedOut

    public var label: String {
        switch self {
        case .fresh: "Fresh"
        case .fine: "Fine"
        case .tired: "Tired"
        case .wipedOut: "Wiped out"
        }
    }
}

/// Whether the person can keep going as they are.
public enum KeepGoing: String, Codable, Sendable, CaseIterable {
    case yes, notSure, no

    public var label: String {
        switch self {
        case .yes: "Yes"
        case .notSure: "Not sure"
        case .no: "No"
        }
    }
}

/// The three weekly questions and the answers to them. Each is optional so a half-answered week
/// can be kept; `complete` is all three.
public struct WeekAnswers: Hashable, Codable, Sendable {
    public static let hungerQuestion = "How hungry were you?"
    public static let tirednessQuestion = "How tired?"
    public static let keepGoingQuestion = "Can you keep going?"

    public var hunger: Hunger?
    public var tiredness: Tiredness?
    public var keepGoing: KeepGoing?

    public init(hunger: Hunger? = nil, tiredness: Tiredness? = nil, keepGoing: KeepGoing? = nil) {
        self.hunger = hunger
        self.tiredness = tiredness
        self.keepGoing = keepGoing
    }

    public var complete: Bool { hunger != nil && tiredness != nil && keepGoing != nil }
}

/// A tape measurement of the waist, and the day it was taken.
public struct TapeReading: Hashable, Codable, Sendable {
    public var cm: Double
    public var day: Day

    public init(cm: Double, day: Day) {
        self.cm = cm
        self.day = day
    }
}

extension TapeReading {
    /// As it was written, within a centimetre and ten metres: anything else is from a damaged backup.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cm = clamp(try c.decode(Double.self, forKey: .cm), 1, 1_000)
        day = try c.decode(Day.self, forKey: .day)
    }
}
