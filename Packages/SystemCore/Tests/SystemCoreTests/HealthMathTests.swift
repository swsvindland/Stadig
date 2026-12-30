import Foundation
import Testing

@testable import SystemCore

private let chicago: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Chicago")!
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    chicago.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

@Suite struct SleepTests {
    @Test func nightBelongsToTheDayItEnds() {
        #expect(HealthMath.night(endingAt: date(2026, 10, 15, 6, 30), calendar: chicago) == Day(year: 2026, month: 10, day: 15))
        #expect(HealthMath.night(endingAt: date(2026, 10, 15, 11, 59), calendar: chicago) == Day(year: 2026, month: 10, day: 15))
        // Anything ending from noon on belongs to the next morning's night.
        #expect(HealthMath.night(endingAt: date(2026, 10, 15, 12, 0), calendar: chicago) == Day(year: 2026, month: 10, day: 16))
        #expect(HealthMath.night(endingAt: date(2026, 10, 15, 23, 45), calendar: chicago) == Day(year: 2026, month: 10, day: 16))
    }

    @Test func overlappingSourcesCountOnce() {
        let watch = [
            DateInterval(start: date(2026, 10, 14, 23), end: date(2026, 10, 15, 2)),
            DateInterval(start: date(2026, 10, 15, 2, 30), end: date(2026, 10, 15, 6)),
        ]
        let phone = [DateInterval(start: date(2026, 10, 15, 1), end: date(2026, 10, 15, 3))]
        let hours = HealthMath.sleepHours(watch + phone, calendar: chicago)
        // 23:00–03:00 merged, then 03:00–06:00 merged into it: 7 hours.
        #expect(hours == [Day(year: 2026, month: 10, day: 15): 7])
    }

    @Test func nightsAcrossDaylightSavingChanges() {
        // Chicago falls back at 2:00 on 1 November 2026 and springs forward at 2:00 on 8 March.
        let fallBack = [DateInterval(start: date(2026, 10, 31, 22), end: date(2026, 11, 1, 6))]
        #expect(HealthMath.sleepHours(fallBack, calendar: chicago) == [Day(year: 2026, month: 11, day: 1): 9], "the extra hour is slept")
        let springForward = [DateInterval(start: date(2026, 3, 7, 22), end: date(2026, 3, 8, 6))]
        #expect(HealthMath.sleepHours(springForward, calendar: chicago) == [Day(year: 2026, month: 3, day: 8): 7])
        #expect(HealthMath.night(endingAt: date(2026, 11, 1, 11, 59), calendar: chicago) == Day(year: 2026, month: 11, day: 1))
        #expect(HealthMath.night(endingAt: date(2026, 11, 1, 12), calendar: chicago) == Day(year: 2026, month: 11, day: 2))
        #expect(HealthMath.night(endingAt: date(2026, 3, 8, 12), calendar: chicago) == Day(year: 2026, month: 3, day: 9))
    }

    @Test func nightsSplitAtNoon() {
        let intervals = [
            DateInterval(start: date(2026, 10, 14, 0), end: date(2026, 10, 14, 7)),
            DateInterval(start: date(2026, 10, 14, 14), end: date(2026, 10, 14, 14, 30)),
            DateInterval(start: date(2026, 10, 14, 22), end: date(2026, 10, 15, 6)),
        ]
        let hours = HealthMath.sleepHours(intervals, calendar: chicago)
        #expect(hours[Day(year: 2026, month: 10, day: 14)] == 7)
        #expect(hours[Day(year: 2026, month: 10, day: 15)] == 8.5)
    }

    @Test func recoveryDaysCoverEveryDay() {
        let start = Day(year: 2026, month: 10, day: 10)
        let end = Day(year: 2026, month: 10, day: 13)
        let days = HealthMath.recoveryDays(
            from: start, through: end, sleep: [start: 7.5],
            hrv: [end: 62], restingHeartRate: [:])
        #expect(days.map(\.day) == [start, start.adding(days: 1), start.adding(days: 2), end])
        #expect(days.first?.sleepHours == 7.5)
        #expect(days.last?.hrv == 62)
        #expect(days[1] == RecoveryDay(day: start.adding(days: 1)))
        #expect(HealthMath.recoveryDays(from: start, through: end, sleep: [:], hrv: [:], restingHeartRate: [:]).isEmpty)
        // Data only outside the range (a nap that counts towards tomorrow's night) still means nothing to report.
        #expect(
            HealthMath.recoveryDays(
                from: start, through: end, sleep: [end.adding(days: 1): 0.5], hrv: [:],
                restingHeartRate: [:]
            ).isEmpty)
        #expect(HealthMath.recoveryDays(from: end, through: start, sleep: [start: 7], hrv: [:], restingHeartRate: [:]).isEmpty)
    }
}

@Suite struct SampleTimeTests {
    @Test func aMeasurementIsNowTodayAndNoonBefore() {
        let now = date(2026, 11, 1, 7, 20)
        let today = Day(year: 2026, month: 11, day: 1)
        #expect(HealthMath.sampleTime(today, now: now, calendar: chicago) == now)
        #expect(HealthMath.sampleTime(today.adding(days: -1), now: now, calendar: chicago) == date(2026, 10, 31, 12))
        // The day the clocks go back, and the one they go forward: noon by the clock.
        #expect(HealthMath.sampleTime(today, now: date(2026, 11, 2, 9), calendar: chicago) == date(2026, 11, 1, 12))
        #expect(HealthMath.sampleTime(Day(year: 2026, month: 3, day: 8), now: now, calendar: chicago) == date(2026, 3, 8, 12))
        // Today is the person's own: still the evening before in Chicago when it's tomorrow in London.
        let evening = date(2026, 10, 31, 21)
        #expect(HealthMath.sampleTime(today.adding(days: -1), now: evening, calendar: chicago) == evening)
    }
}

@Suite struct IntensityTests {
    @Test func maxHeartRateFallsWithAge() {
        #expect(HealthMath.maxHeartRate(age: 20) == 194)
        #expect(HealthMath.maxHeartRate(age: 40) == 180)
    }

    @Test func intensityTracksShareOfMax() {
        #expect(HealthMath.intensity(averageHeartRate: 90, maxHeartRate: 180) == 2)
        #expect(HealthMath.intensity(averageHeartRate: 126, maxHeartRate: 180) == 6)
        #expect(HealthMath.intensity(averageHeartRate: 144, maxHeartRate: 180) == 8)
        #expect(HealthMath.intensity(averageHeartRate: 175, maxHeartRate: 180) == 10)
        #expect(HealthMath.intensity(averageHeartRate: 50, maxHeartRate: 180) == 1)
        #expect(HealthMath.intensity(averageHeartRate: 0, maxHeartRate: 180) == nil)
    }

    @Test func ageFromBirthDate() {
        let birth = DateComponents(year: 1990, month: 10, day: 20)
        #expect(HealthMath.age(birth: birth, on: date(2026, 10, 15, 12), calendar: chicago) == 35)
        #expect(HealthMath.age(birth: birth, on: date(2026, 10, 20, 12), calendar: chicago) == 36)
        #expect(HealthMath.age(birth: DateComponents(month: 1, day: 1), on: date(2026, 10, 15, 12), calendar: chicago) == nil)
        #expect(HealthMath.age(birth: DateComponents(year: 2030, month: 1, day: 1), on: date(2026, 10, 15, 12), calendar: chicago) == nil)
    }

    @Test(arguments: [Calendar.Identifier.buddhist, .japanese, .republicOfChina, .persian, .hebrew, .islamicUmmAlQura])
    func ageIsTheSameInEveryCalendar(_ identifier: Calendar.Identifier) {
        // HealthKit's birth date is Gregorian whatever calendar the person uses.
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = chicago.timeZone
        let birth = DateComponents(year: 1990, month: 10, day: 20)
        #expect(HealthMath.age(birth: birth, on: date(2026, 10, 15, 12), calendar: calendar) == 35)
        #expect(HealthMath.age(birth: birth, on: date(2026, 10, 20, 12), calendar: calendar) == 36)
    }

    @Test func mergedDurationHandlesGapsAndContainment() {
        let base = date(2026, 1, 1, 0)
        let intervals = [
            DateInterval(start: base, duration: 3600),
            DateInterval(start: base.addingTimeInterval(600), duration: 600),
            DateInterval(start: base.addingTimeInterval(7200), duration: 1800),
        ]
        #expect(HealthMath.mergedDuration(intervals) == 5400)
        #expect(HealthMath.mergedDuration([]) == 0)
    }
}

@Suite struct DailyAverageTests {
    /// The same moments are other days in Oslo, and a day of 23 or 25 hours is one day like any.
    @Test func dailyAveragesFollowThePersonsDay() {
        var oslo = Calendar(identifier: .gregorian)
        oslo.timeZone = TimeZone(identifier: "Europe/Oslo")!
        for (sunday, first, last) in [
            (Day(year: 2026, month: 3, day: 8), date(2026, 3, 8, 0), date(2026, 3, 8, 23, 59)),
            (Day(year: 2026, month: 11, day: 1), date(2026, 11, 1, 0), date(2026, 11, 1, 23, 59)),
        ] {
            let samples = [
                (first.addingTimeInterval(-60), 90.0), (first, 40), (last.addingTimeInterval(-43_200), 50), (last, 60),
                (last.addingTimeInterval(60), 20),
            ]
            #expect(
                HealthMath.dailyAverages(samples, calendar: chicago) == [sunday.adding(days: -1): 90, sunday: 50, sunday.adding(days: 1): 20])
        }
        // Oslo's own changes, 29 March and 25 October: 23:30 on Saturday to 23:30 on Sunday.
        for (sunday, hours) in [(Day(year: 2026, month: 3, day: 29), 23.0), (Day(year: 2026, month: 10, day: 25), 25)] {
            let late = sunday.at(hour: 23, minute: 30, timeZone: oslo.timeZone)
            let samples = [(late.addingTimeInterval(-hours * 3600), 30.0), (late.addingTimeInterval(-(hours - 1) * 3600), 40), (late, 60)]
            #expect(HealthMath.dailyAverages(samples, calendar: oslo) == [sunday.adding(days: -1): 30, sunday: 50])
        }
        let evening = [(date(2026, 10, 15, 18), 60.0), (date(2026, 10, 15, 12), 40)]
        #expect(HealthMath.dailyAverages(evening, calendar: chicago) == [Day(year: 2026, month: 10, day: 15): 50])
        #expect(
            HealthMath.dailyAverages(evening, calendar: oslo) == [Day(year: 2026, month: 10, day: 15): 40, Day(year: 2026, month: 10, day: 16): 60])
        #expect(HealthMath.dailyAverages([], calendar: chicago).isEmpty)
    }
}

/// A reading that has only what began from some moment on: what of it is news, and what's kept from before.
@Suite struct CutShortTests {
    let known = Dictionary(uniqueKeysWithValues: (1...20).map { (Day(year: 2026, month: 10, day: $0), 7.0) })

    @Test func sleepIsNewsFromTheSecondNoonAfter() {
        // The night to the 12th began ten minutes before the moment, so it isn't whole. The one after it needn't be either.
        #expect(HealthMath.firstWholeNight(after: date(2026, 10, 11, 22, 50), calendar: chicago) == Day(year: 2026, month: 10, day: 14))
        #expect(HealthMath.firstWholeNight(after: date(2026, 10, 12, 3), calendar: chicago) == Day(year: 2026, month: 10, day: 14))
        #expect(HealthMath.firstWholeNight(after: date(2026, 10, 12, 11, 59), calendar: chicago) == Day(year: 2026, month: 10, day: 14))
        #expect(HealthMath.firstWholeNight(after: date(2026, 10, 12, 12), calendar: chicago) == Day(year: 2026, month: 10, day: 15))
        // Across the clocks going back.
        #expect(HealthMath.firstWholeNight(after: date(2026, 11, 1, 1, 30), calendar: chicago) == Day(year: 2026, month: 11, day: 3))
    }

    /// Somebody who works nights sleeps across noon, which counts to the night that starts there. One that began before the moment doesn't
    /// come at all, though the noon it goes on past is after the moment.
    @Test func aSleepAcrossNoonIsKept() {
        let slept = (10...14).map { DateInterval(start: date(2026, 10, $0, 10, 10), end: date(2026, 10, $0, 19, 25)) }
        let known = HealthMath.sleepHours(slept, calendar: chicago)
        #expect(known[Day(year: 2026, month: 10, day: 13)] == 9.25, "the sleep on the 12th")
        let moment = date(2026, 10, 12, 11, 15)
        let read = HealthMath.sleepHours(slept.filter { $0.start >= moment }, calendar: chicago)
        #expect(read[Day(year: 2026, month: 10, day: 13)] == nil)
        #expect(HealthMath.days(read, wholeFrom: HealthMath.firstWholeNight(after: moment, calendar: chicago), known: known) == known)
    }

    /// Where nothing has changed, a reading changes nothing, wherever it's cut short: people who sleep at any hour, some nights in two.
    @Test func aCutChangesNoNightThatHasntChanged() {
        var random = SplitMix(seed: 17)
        for person in 0..<40 {
            let bedtime = Double.random(in: 0..<24, using: &random) * 3600
            var slept: [DateInterval] = []
            for day in 1...20 {
                let start = date(2026, 10, 20 + day, 0).addingTimeInterval(bedtime + .random(in: -5400...5400, using: &random))
                let hours = Double.random(in: 4...10, using: &random)
                slept.append(DateInterval(start: start, duration: hours * 1800))
                let awake = Bool.random(using: &random) ? 0 : Double.random(in: 300...5400, using: &random)
                slept.append(DateInterval(start: start.addingTimeInterval(hours * 1800 + awake), duration: hours * 1800))
            }
            let known = HealthMath.sleepHours(slept, calendar: chicago)
            for _ in 0..<25 {
                let moment = date(2026, 10, 25, 0).addingTimeInterval(.random(in: 0...(12 * 86_400), using: &random))
                let read = HealthMath.sleepHours(slept.filter { $0.start >= moment }, calendar: chicago)
                let first = HealthMath.firstWholeNight(after: moment, calendar: chicago)
                #expect(HealthMath.days(read, wholeFrom: first, known: known) == known, "person \(person), cut at \(moment)")
            }
        }
    }

    @Test func aDaysSamplesAreNewsFromTheNextDay() {
        #expect(HealthMath.firstWholeDay(after: date(2026, 10, 12, 0, 1), calendar: chicago) == Day(year: 2026, month: 10, day: 13))
        #expect(HealthMath.firstWholeDay(after: date(2026, 10, 12, 23, 59), calendar: chicago) == Day(year: 2026, month: 10, day: 13))
    }

    /// One night in two stretches with the moment between them: only the later one comes, and it isn't the night.
    @Test func aNightInTwoStretchesIsKeptWhole() {
        let moment = date(2026, 10, 12, 3)
        let read = HealthMath.sleepHours(
            [
                DateInterval(start: date(2026, 10, 12, 3, 30), end: date(2026, 10, 12, 6)),
                DateInterval(start: date(2026, 10, 12, 23), end: date(2026, 10, 13, 5)),
                DateInterval(start: date(2026, 10, 13, 23), end: date(2026, 10, 14, 5)),
            ], calendar: chicago)
        let now = HealthMath.days(read, wholeFrom: HealthMath.firstWholeNight(after: moment, calendar: chicago), known: known)
        #expect(now[Day(year: 2026, month: 10, day: 12)] == 7, "what was known of it, not the 2.5 hours that came")
        #expect(now[Day(year: 2026, month: 10, day: 13)] == 7, "it came whole, and a sleep across noon wouldn't have")
        #expect(now[Day(year: 2026, month: 10, day: 14)] == 6)
        #expect(now[Day(year: 2026, month: 10, day: 1)] == 7, "from before the reading")
        #expect(now[Day(year: 2026, month: 10, day: 15)] == nil, "gone from Health, and the reading is whole there")
    }

    @Test func aWholeReadingHasTheLastWord() {
        let day = Day(year: 2026, month: 10, day: 3)
        #expect(HealthMath.days([day: 5], wholeFrom: nil, known: known) == [day: 5])
        #expect(HealthMath.days([:], wholeFrom: nil, known: known).isEmpty)
        // Nothing known of the days before it: nothing is made of the part that came.
        #expect(HealthMath.days([day: 5], wholeFrom: day.adding(days: 1), known: [:]).isEmpty)
    }
}

@Suite struct SleepStageTests {
    @Test func onlySleepCounts() {
        for name in ["sleeping", "light", "deep", "rem", "whole"] { #expect(SleepStage.isAsleep(name), "\(name)") }
        for name in ["awake", "awake_in_bed", "out_of_bed", "unknown", "", "REM"] { #expect(!SleepStage.isAsleep(name), "\(name)") }
        #expect(SleepStage.allCases.count == 8)
    }
}
