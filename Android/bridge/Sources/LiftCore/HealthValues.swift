import Foundation
import LiftEngine
import SystemCore

/// What Health Connect last had to say, as LiftEngine's analysis takes it. It's held in memory beside the records (`LiftApp.Health`), as iOS's
/// model holds Apple Health's: it goes with the process, and is read again at the next look.
struct HealthValues: Equatable {
    /// The newest there is of a kind, whenever it was.
    struct Newest: Equatable {
        var value: Double
        var date: Date
    }

    var weight: Newest?
    var bodyFat: Newest?
    var vo2Max: Double?
    var restingHeartRate: Double?
    /// By the day each night ends on, and by the day.
    var sleepHours: [Day: Double] = [:]
    var hrv: [Day: Double] = [:]
    var restingDays: [Day: Double] = [:]
    var steps: [Day: Int] = [:]

    /// One entry a day for as far back as the recovery budget looks, or none at all.
    func recovery(through today: Day) -> [RecoveryDay] {
        HealthMath.recoveryDays(
            from: today.adding(days: -HealthWindows.recoveryDays), through: today, sleep: sleepHours, hrv: hrv, restingHeartRate: restingDays)
    }

    /// Lets go of what `kind` gave: the person allows it no longer.
    mutating func drop(_ kind: HealthStanding.Kind) {
        switch kind {
        case .weight: weight = nil
        case .bodyFat: bodyFat = nil
        case .sleep: sleepHours = [:]
        case .hrv: hrv = [:]
        case .restingHeartRate: (restingHeartRate, restingDays) = (nil, [:])
        case .vo2Max: vo2Max = nil
        case .steps: steps = [:]
        // What came in with these is in the log, which is the person's own.
        case .workouts, .heartRate, .distance, .saveWorkouts, .saveBodyFat: break
        }
    }

    /// Takes what a reading has of `kinds`, which are those it had an answer for. One that was cut short (`wholeFrom`) has the last word only
    /// on what it has all of, and what was known from before that stands. Returns how many of each kind were left out as what can't be.
    mutating func take(
        _ reading: HealthReading, of kinds: Set<HealthStanding.Kind>, wholeFrom: [HealthStanding.Kind: Date], calendar: Calendar
    ) -> [HealthStanding.Kind: Int] {
        var odd: [HealthStanding.Kind: Int] = [:]
        // Any app can write a weight of seven tonnes. It's no news of the person, so what was known of them stands.
        func newest(_ sample: HealthSample?, _ kind: HealthStanding.Kind, over known: Newest?, _ plausible: (Double?) -> Double?) -> Newest? {
            guard let sample else { return wholeFrom[kind] == nil ? nil : known }
            guard let value = plausible(sample.value) else {
                odd[kind, default: 0] += 1
                return known
            }
            return Newest(value: value, date: Date(millis: sample.atMillis))
        }
        func averages(_ samples: [HealthSample], _ kind: HealthStanding.Kind, over known: [Day: Double]) -> [Day: Double] {
            let read = HealthMath.dailyAverages(samples.map { (Date(millis: $0.atMillis), $0.value) }, calendar: calendar)
            let first = wholeFrom[kind].map { HealthMath.firstWholeDay(after: $0, calendar: calendar) }
            return HealthMath.days(read, wholeFrom: first, known: known)
        }
        if kinds.contains(.weight) { weight = newest(reading.weight, .weight, over: weight, BodyMeasurements.plausibleWeight) }
        if kinds.contains(.bodyFat) { bodyFat = newest(reading.bodyFat, .bodyFat, over: bodyFat, BodyMeasurements.plausibleBodyFat) }
        if kinds.contains(.vo2Max) {
            vo2Max = newest(reading.vo2Max, .vo2Max, over: vo2Max.map { Newest(value: $0, date: .distantPast) }) { $0 }?.value
        }
        if kinds.contains(.restingHeartRate) {
            let known = restingHeartRate.map { Newest(value: $0, date: .distantPast) }
            restingHeartRate = newest(reading.restingHeartRate, .restingHeartRate, over: known, Self.plausibleRate)?.value
            restingDays = averages(reading.restingDays.filter { Self.plausibleRate($0.value) != nil }, .restingHeartRate, over: restingDays)
        }
        if kinds.contains(.hrv) { hrv = averages(reading.hrv, .hrv, over: hrv) }
        if kinds.contains(.sleep) {
            var asleep: [DateInterval] = []
            for stretch in reading.sleep {
                // A `DateInterval` of a night that ends before it starts would end the app.
                guard let interval = DateInterval(fromMillis: stretch.fromMillis, toMillis: stretch.toMillis) else {
                    odd[.sleep, default: 0] += 1
                    continue
                }
                if SleepStage.isAsleep(stretch.stage) { asleep.append(interval) }
            }
            let first = wholeFrom[.sleep].map { HealthMath.firstWholeNight(after: $0, calendar: calendar) }
            sleepHours = HealthMath.days(HealthMath.sleepHours(asleep, calendar: calendar), wholeFrom: first, known: sleepHours)
        }
        if kinds.contains(.steps) {
            var counted: [Day: Int] = [:]
            for entry in reading.steps {
                guard let day = Day(iso: entry.day) else {
                    odd[.steps, default: 0] += 1
                    continue
                }
                // As a day's steps are read from a file, which is all the days there are of walking.
                counted[day] = Int(clamp(entry.count, 0, 1_000_000))
            }
            let first = wholeFrom[.steps].map { HealthMath.firstWholeDay(after: $0, calendar: calendar) }
            steps = HealthMath.days(counted, wholeFrom: first, known: steps)
        }
        return odd
    }

    /// A heart rate, or none where nobody's is that: as a record's is read.
    static func plausibleRate(_ rate: Double?) -> Double? { rate.flatMap { (0...1_000).contains($0) ? $0 : nil } }
}

extension ActivityLog {
    /// A workout another app saved, as the log has it; nil for one that can't be one: its id is no id, or it ends no later than it begins.
    /// Its pauses don't count, as they don't in Apple Health's length of one. How hard it was goes by its heart rate and the person's age
    /// that day; without either it's what's usual for the activity.
    init?(_ workout: HealthWorkout, profile: SharedProfile?, zone: TimeZone) {
        guard let id = UUID(uuidString: workout.id), let whole = DateInterval(fromMillis: workout.fromMillis, toMillis: workout.toMillis)
        else { return nil }
        let pauses = workout.pauses.compactMap { DateInterval(fromMillis: $0.fromMillis, toMillis: $0.toMillis)?.intersection(with: whole) }
        let minutes = (whole.duration - HealthMath.mergedDuration(pauses)) / 60
        let heartRate = HealthValues.plausibleRate(workout.averageHeartRate)
        var intensity: Int?
        if let heartRate, let age = profile?.age(on: Day(whole.start, timeZone: zone)) {
            intensity = HealthMath.intensity(averageHeartRate: heartRate, maxHeartRate: HealthMath.maxHeartRate(age: age))
        }
        self.init(
            id: id, type: HealthWorkoutType.activity(named: workout.type), start: whole.start, minutes: Int(clamp(minutes.rounded(), 1, 1_000_000)),
            intensity: intensity, source: .health(id, sourceName: workout.app ?? ""), averageHeartRate: heartRate,
            distanceMeters: workout.meters)
    }
}

extension Date {
    init(millis: Int64) { self.init(timeIntervalSince1970: TimeInterval(millis) / 1000) }
}

extension DateInterval {
    /// Nil for one that ends before it begins, or as it does.
    fileprivate init?(fromMillis: Int64, toMillis: Int64) {
        guard fromMillis < toMillis else { return nil }
        self.init(start: Date(millis: fromMillis), end: Date(millis: toMillis))
    }
}
