import Foundation

/// The sauna's thermometer and timer, and the line that says where today's minutes come from.
public enum HeatEntry {
    /// The thermometer's − and +: 2 °C or 5 °F a step, onto round readings.
    public static func step(_ celsius: Double, fahrenheit: Bool, by direction: Double) -> Double {
        if fahrenheit {
            let f = (celsius * 9 / 5 + 32) / 5
            return (((f.rounded() + direction) * 5) - 32) * 5 / 9
        }
        return (celsius / 2).rounded() * 2 + 2 * direction
    }

    /// A reading as the thermometer shows it: whole degrees, in °F when `fahrenheit`.
    public static func shown(_ celsius: Double, fahrenheit: Bool) -> Int {
        fahrenheit ? Int((celsius * 9 / 5 + 32).rounded()) : Int(celsius.rounded())
    }

    /// What's logged: the timer's minutes when it ran (at least 1), else the minutes aimed for; to the half minute.
    public static func minutesSpent(started: Date?, ended: Date, aimed: Int) -> Double {
        let spent = started.map { max(1, ended.timeIntervalSince($0) / 60) } ?? Double(aimed)
        return (spent * 2).rounded() / 2
    }

    public enum Explanation: Equatable, Sendable {
        case first(minutes: Int, celsius: Double)
        case last(minutes: Int, celsius: Double?, change: HeatDose.Plan.Change, today: Comparison?)

        /// 2 °C or more either way.
        public enum Comparison: Sendable { case hotter, cooler }
    }

    /// Where today's minutes come from.
    public static func explanation(_ plan: HeatDose.Plan, today celsius: Double, room: String) -> Explanation {
        guard let last = plan.last else {
            return .first(minutes: Int(HeatDose.firstDose(room)), celsius: plan.temperatureC)
        }
        let comparison: Explanation.Comparison? = last.temperatureC.flatMap {
            celsius - $0 >= 2 ? .hotter : ($0 - celsius >= 2 ? .cooler : nil)
        }
        return .last(minutes: Int(last.minutes.rounded()), celsius: last.temperatureC, change: plan.change, today: comparison)
    }
}
