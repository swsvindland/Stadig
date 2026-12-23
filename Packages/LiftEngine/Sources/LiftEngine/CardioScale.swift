import ExerciseLibrary
import Foundation
import SystemCore

/// What a number is typed with: whole numbers, a decimal, or a pace's minutes and seconds.
public enum CardioTyping: String, Codable, Sendable { case whole, decimal, minutesAndSeconds }

/// A measure in the person's units: its steps, how it reads, how it's typed. Values are kept metric (see
/// `CardioMeasure`); only speed, pace and distance read differently in miles, so switching units never
/// moves what was stored.
public struct CardioScale: Hashable, Sendable {
    public let measure: CardioMeasure
    public let distance: DistanceUnit

    static let metresPerMile = DistanceUnit.metresPerMile
    /// Float noise from converting units must not decide which side of a grid line a value falls on.
    private static let slack = 1e-9

    public init(_ measure: CardioMeasure, distance: DistanceUnit) {
        self.measure = measure
        self.distance = distance
    }

    private var miles: Bool { distance == .mile }

    private var step: Double { miles ? (measure.mileStep ?? measure.step) : measure.step }

    /// The number as the person sees it: more of it is more, except in the paces, where fewer seconds is.
    public func shown(_ stored: Double) -> Double {
        guard miles else {
            return measure.unit == .distance ? stored / 1000 : stored
        }
        switch measure.unit {
        case .speed: return stored / Self.metresPerMile * 1000
        case .pace: return stored * Self.metresPerMile / 1000
        case .distance: return stored / Self.metresPerMile
        default: return stored
        }
    }

    public func stored(_ shown: Double) -> Double {
        guard miles else {
            return measure.unit == .distance ? shown * 1000 : shown
        }
        switch measure.unit {
        case .speed: return shown * Self.metresPerMile / 1000
        case .pace: return shown / Self.metresPerMile * 1000
        case .distance: return shown * Self.metresPerMile
        default: return shown
        }
    }

    private func clamped(_ stored: Double) -> Double { clamp(stored, measure.range.lowerBound, measure.range.upperBound) }

    private func inRange(_ stored: Double) -> Bool {
        let room = Self.slack * max(1, abs(measure.range.upperBound))
        return stored >= measure.range.lowerBound - room && stored <= measure.range.upperBound + room
    }

    /// The nearest line of the grid of steps, as shown; a tie goes up.
    private func onGrid(_ shown: Double) -> Double { (shown / step + Self.slack).rounded(.toNearestOrAwayFromZero) * step }

    /// The number as shown goes up or down by `steps`, onto the grid and kept in range.
    public func stepped(_ stored: Double, by steps: Int) -> Double {
        clamped(self.stored(onGrid(shown(stored) + Double(steps) * step)))
    }

    /// More work or a harder intensity, `steps` steps past the value and onto the grid, so it is always harder than what was
    /// given; nil when the range ends first.
    public func harder(_ stored: Double, by steps: Int) -> Double? {
        move(stored, steps: steps, harder: true)
    }

    /// One step easier; nil at the range's end.
    public func easier(_ stored: Double) -> Double? {
        move(stored, steps: 1, harder: false)
    }

    private func move(_ stored: Double, steps: Int, harder: Bool) -> Double? {
        // Harder is a bigger number except in the paces; `harder` false goes the other way.
        let sign: Double = harder != measure.lowerIsHarder ? 1 : -1
        var line = onGrid(shown(stored) + sign * Double(steps) * step)
        var result = self.stored(line)
        // Rounding onto the grid can land on, or behind, the value it started from.
        while harder ? !isHarder(result, than: stored) : !isHarder(stored, than: result) {
            line += sign * step
            result = self.stored(line)
            if !inRange(result) { return nil }
        }
        return inRange(result) ? clamped(result) : nil
    }

    /// The nearest step, at least one, in range.
    public func rounded(_ stored: Double) -> Double {
        clamped(self.stored(max(step, onGrid(shown(stored)))))
    }

    public func roundedDown(_ stored: Double) -> Double {
        let lines = (shown(stored) / step + Self.slack).rounded(.down)
        return clamped(self.stored(max(1, lines) * step))
    }

    /// Within a twentieth of a step.
    public func isSame(_ a: Double, _ b: Double) -> Bool { abs(shown(a) - shown(b)) <= step / 20 + Self.slack }

    public func isHarder(_ a: Double, than b: Double) -> Bool {
        guard !isSame(a, b) else { return false }
        return measure.lowerIsHarder ? shown(a) < shown(b) : shown(a) > shown(b)
    }

    /// Levels, floors, metres, skips and rounds are counted; a speed and a distance have decimals.
    var typing: CardioTyping {
        switch measure.unit {
        case .level, .floors, .metres, .skips, .rounds: .whole
        case .speed, .distance: .decimal
        case .splitPace, .pace: .minutesAndSeconds
        }
    }

    /// "Floors", "Rounds" and "Skips a minute" are them; a level, a pace, a speed and a distance are it.
    var isPlural: Bool {
        switch measure.unit {
        case .floors, .rounds, .skips: true
        case .level, .speed, .splitPace, .pace, .metres, .distance: false
        }
    }

    /// The ends of its range as they're typed, the smaller number first.
    var ends: (low: String, high: String) {
        (number(measure.range.lowerBound, grouping: .never), number(measure.range.upperBound, grouping: .never))
    }

    private var isPace: Bool { typing == .minutesAndSeconds }

    /// "8", "2:30", "5.5", "1,200"; "1200" when it's to be typed over, where the comma would be read as a point.
    public func number(_ stored: Double, grouping: NumberFormatStyleConfiguration.Grouping = .automatic) -> String {
        let value = shown(stored)
        guard value.isFinite else { return "–" }
        if isPace {
            let seconds = Int(value.rounded())
            return String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
        let style = FloatingPointFormatStyle<Double>.number.grouping(grouping)
        switch measure.unit {
        case .floors, .metres, .level, .skips, .rounds: return value.formatted(style.precision(.fractionLength(0)))
        // As the machine says it: 9 km/h is 5.59 mph, and no treadmill is set to that.
        case .speed: return value.formatted(style.precision(.fractionLength(0...1)))
        default: return value.formatted(style.precision(.fractionLength(0...2)))
        }
    }

    /// Nil for a level, which reads as a word before its number.
    public var symbol: String? {
        switch measure.unit {
        case .level: nil
        case .speed: miles ? "mph" : "km/h"
        case .splitPace: "/500 m"
        case .pace: miles ? "/mi" : "/km"
        case .skips: "skips/min"
        case .floors: "floors"
        case .metres: "m"
        case .distance: distance.symbol
        case .rounds: "rounds"
        }
    }

    /// "level 8", "120 floors", "1 floor", "2:30 /500 m", "1 round".
    public func text(_ stored: Double) -> String {
        let value = number(stored)
        switch measure.unit {
        case .level: return "level \(value)"
        case .floors: return "\(value) \(isSame(stored, 1) ? "floor" : "floors")"
        case .rounds: return "\(value) \(isSame(stored, 1) ? "round" : "rounds")"
        default: return "\(value) \(symbol ?? "")"
        }
    }

    /// What a person typed, in stored units; nil when it isn't a number or sits outside the range. What reads the same as
    /// an end is that end: 9 km/h is 5.59 mph, and the treadmill says 5.6. A comma is a point, and a pace takes "5:30",
    /// "5.30" or "530" (a decimal pad has no colon) but not a bare "5". What's counted is taken whole, as it's shown: no
    /// machine has a level 8.4. `decimals` keeps them for an incline, which is set in halves.
    public func typed(_ text: String, decimals: Bool = false) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let value: Double
        if isPace {
            guard let seconds = Self.seconds(trimmed) else { return nil }
            value = seconds
        } else {
            let point = trimmed.replacingOccurrences(of: ",", with: ".")
            guard point.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }), point.filter({ $0 == "." }).count <= 1,
                point.contains(where: \.isNumber), let number = Double(point)
            else { return nil }
            value = typing == .whole && !decimals ? number.rounded() : number
        }
        let result = clamped(stored(value))
        return inRange(stored(value)) || number(stored(value)) == number(result) ? result : nil
    }

    private static func seconds(_ text: String) -> Double? {
        let parts = text.split(omittingEmptySubsequences: false, whereSeparator: { ":.,".contains($0) }).map(String.init)
        guard parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        let minutes: Int
        let seconds: Int
        switch parts.count {
        case 1:
            guard parts[0].count >= 3, let all = Int(parts[0]) else { return nil }
            (minutes, seconds) = (all / 100, all % 100)
        case 2:
            guard parts[1].count == 2, let m = Int(parts[0]), let s = Int(parts[1]) else { return nil }
            (minutes, seconds) = (m, s)
        default: return nil
        }
        return seconds < 60 ? Double(minutes * 60 + seconds) : nil
    }
}
