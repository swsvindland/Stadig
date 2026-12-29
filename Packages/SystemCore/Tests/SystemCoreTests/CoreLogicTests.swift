import Foundation
import Testing

@testable import SystemCore

@Suite("Days")
struct DayTests {
    @Test func arithmeticAndWeekdays() {
        let day = Day(year: 2026, month: 10, day: 15)
        #expect(day.weekday == .thursday)
        #expect(day.iso == "2026-10-15")
        #expect(Day(iso: "2026-10-15") == day)
        #expect(day.adding(days: 17) == Day(year: 2026, month: 11, day: 1))
        #expect(Day(year: 2024, month: 3, day: 1).adding(days: -1) == Day(year: 2024, month: 2, day: 29))
        #expect(day.startOfWeek == Day(year: 2026, month: 10, day: 12))
        #expect(Day(ordinal: 0).iso == "1970-01-01")
        let data = try! JSONEncoder().encode([day])
        #expect(String(data: data, encoding: .utf8) == "[\"2026-10-15\"]")
    }

    @Test("a week runs Monday to Sunday, and a day's nearest Sunday is at most three days off")
    func weeks() {
        func d(_ month: Int, _ day: Int, _ year: Int = 2026) -> Day { Day(year: year, month: month, day: day) }
        // December 2026: Monday the 7th to Sunday the 13th.
        #expect(d(12, 9).endOfWeek == d(12, 13) && d(12, 13).endOfWeek == d(12, 13) && d(12, 14).endOfWeek == d(12, 20))
        #expect([7, 8, 9].map { d(12, $0).nearestSunday } == Array(repeating: d(12, 6), count: 3))
        #expect([10, 11, 12, 13].map { d(12, $0).nearestSunday } == Array(repeating: d(12, 13), count: 4))
        #expect(d(12, 15).nearestSunday == d(12, 13))
        #expect([7, 8, 9, 10].map { d(12, $0).nearestMonday } == Array(repeating: d(12, 7), count: 4))
        #expect([11, 12, 13, 14].map { d(12, $0).nearestMonday } == Array(repeating: d(12, 14), count: 4))
        #expect(d(12, 7).mondayOnOrAfter == d(12, 7) && d(12, 8).mondayOnOrAfter == d(12, 14) && d(12, 13).mondayOnOrAfter == d(12, 14))
        for day in DayRange(d(12, 1), d(1, 31, 2027)).days {
            #expect(day.nearestSunday.weekday == .sunday && abs(day.days(until: day.nearestSunday)) <= 3)
            #expect(day.nearestMonday.weekday == .monday && day.endOfWeek.weekday == .sunday)
        }
    }

    static func gregorian(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    @Test(arguments: [Calendar.Identifier.buddhist, .japanese, .hebrew, .islamicUmmAlQura, .persian])
    func aPhoneOnAnotherCalendarStillCountsGregorianDays(_ identifier: Calendar.Identifier) throws {
        var device = Calendar(identifier: identifier)
        device.timeZone = TimeZone(identifier: "Asia/Bangkok")!
        let noon = try #require(Self.gregorian("Asia/Bangkok").date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 12)))
        let day = Day(noon, calendar: device)
        // Sunday 18 October 2026, not Buddhist 2569 (a Wednesday) or Reiwa 8.
        #expect(day == Day(year: 2026, month: 10, day: 18))
        #expect(day.weekday == .sunday)
        #expect(day.iso == "2026-10-18")
        #expect(day.date(calendar: device) == Self.gregorian("Asia/Bangkok").startOfDay(for: noon))
        // Every real day is the next Day, across the other calendar's month and year ends.
        for offset in 0..<400 {
            let date = noon.addingTimeInterval(Double(offset) * 86_400)
            #expect(Day(date, calendar: device) == day.adding(days: offset))
            #expect(Day(Day(date, calendar: device).date(calendar: device), calendar: device) == day.adding(days: offset))
        }
    }

    @Test func daysFollowTheTimeZoneAndItsClockChanges() throws {
        // 06:30 UTC on 8 March 2026 is still the 7th in Los Angeles and already the 8th in Tokyo.
        let moment = try #require(Self.gregorian("UTC").date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 6, minute: 30)))
        #expect(Day(moment, timeZone: TimeZone(identifier: "America/Los_Angeles")!) == Day(year: 2026, month: 3, day: 7))
        #expect(Day(moment, timeZone: TimeZone(identifier: "Asia/Tokyo")!) == Day(year: 2026, month: 3, day: 8))
        // Agrees with the Gregorian calendar every six hours for three years, daylight saving included.
        for zone in ["America/New_York", "Europe/London", "Australia/Sydney", "Asia/Kolkata"] {
            let calendar = Self.gregorian(zone)
            for step in 0..<(3 * 365 * 4) {
                let date = moment.addingTimeInterval(Double(step) * 6 * 3600)
                let parts = calendar.dateComponents([.year, .month, .day], from: date)
                #expect(Day(date, calendar: calendar) == Day(year: parts.year!, month: parts.month!, day: parts.day!))
            }
        }
        // New York springs forward on 8 March: that day starts at 05:00 UTC, the next at 04:00.
        let newYork = TimeZone(identifier: "America/New_York")!
        #expect(Day(year: 2026, month: 3, day: 8).date(timeZone: newYork) == moment.addingTimeInterval(-1.5 * 3600))
        #expect(Day(year: 2026, month: 3, day: 9).date(timeZone: newYork) == moment.addingTimeInterval(21.5 * 3600))
        // São Paulo's clocks skipped midnight on 4 November 2018: the day starts at its first moment.
        let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
        let skipped = Day(year: 2018, month: 11, day: 4)
        let start = skipped.date(timeZone: saoPaulo)
        #expect(Day(start, timeZone: saoPaulo) == skipped)
        #expect(Day(start.addingTimeInterval(-1), timeZone: saoPaulo) == skipped.adding(days: -1))
    }

    /// New York's clocks go forward on 14 March 2027 (a 23-hour day) and back on 7 November (25 hours).
    @Test(arguments: [Day(year: 2027, month: 3, day: 14), Day(year: 2027, month: 11, day: 7)])
    func aTimeOnTheClockKeepsItsTimeAndItsDayWhenTheClocksChange(_ day: Day) throws {
        let newYork = TimeZone(identifier: "America/New_York")!
        let clock = Self.gregorian("America/New_York")
        for (hour, minute) in [(7, 0), (23, 30)] {
            let time = day.at(hour: hour, minute: minute, timeZone: newYork)
            let shown = clock.dateComponents([.hour, .minute], from: time)
            #expect(shown.hour == hour && shown.minute == minute, "\(day) \(hour):\(minute)")
            #expect(Day(time, timeZone: newYork) == day)
            #expect(day.at(minutes: hour * 60 + minute, timeZone: newYork) == time)
            // The same time of day taken from another day, with no clock change.
            let other = try #require(clock.date(from: DateComponents(year: 2027, month: 6, day: 1, hour: hour, minute: minute)))
            #expect(day.at(sameTimeAs: other, timeZone: newYork) == time)
            // Midnight plus the hours would be an hour off, or on the next day.
            #expect(time != day.date(timeZone: newYork).addingTimeInterval(Double(hour * 3600 + minute * 60)))
        }
    }

    @Test func aTimeTheClocksSkipComesOutJustAfterTheChange() throws {
        let newYork = TimeZone(identifier: "America/New_York")!
        let day = Day(year: 2027, month: 3, day: 14)
        let time = day.at(hour: 2, minute: 30, timeZone: newYork)
        let shown = Self.gregorian("America/New_York").dateComponents([.hour, .minute], from: time)
        #expect(shown.hour == 3 && shown.minute == 30)
        #expect(Day(time, timeZone: newYork) == day)
    }

    /// A day that starts at 4 keeps the small hours with the evening before, by the clock, on the
    /// nights the clocks go forward (14 March 2027) and back (7 November) too.
    @Test(arguments: [Day(year: 2027, month: 3, day: 14), Day(year: 2027, month: 11, day: 7), Day(year: 2027, month: 6, day: 1)])
    func aDayThatStartsAtFourKeepsTheSmallHoursWithTheNightBefore(_ day: Day) {
        let newYork = TimeZone(identifier: "America/New_York")!
        let evening = day.adding(days: -1)
        for (hour, minute) in [(0, 0), (1, 30), (3, 59)] {
            #expect(Day(day.at(hour: hour, minute: minute, timeZone: newYork), dayStartsAt: 4, timeZone: newYork) == evening, "\(hour):\(minute)")
        }
        let four = day.at(hour: 4, minute: 0, timeZone: newYork)
        #expect(Day(four, dayStartsAt: 4, timeZone: newYork) == day)
        #expect(Day(four.addingTimeInterval(-1), dayStartsAt: 4, timeZone: newYork) == evening)
        #expect(Day(day.at(hour: 23, minute: 59, timeZone: newYork), dayStartsAt: 4, timeZone: newYork) == day)
        // Starting at midnight is the plain calendar day.
        for hour in [0, 3, 12, 23] {
            let time = day.at(hour: hour, minute: 0, timeZone: newYork)
            #expect(Day(time, dayStartsAt: 0, timeZone: newYork) == Day(time, timeZone: newYork))
        }
    }

    @Test(arguments: [Calendar.Identifier.buddhist, .japanese])
    func aPhoneOnAnotherCalendarGetsTheSameTimes(_ identifier: Calendar.Identifier) throws {
        var device = Calendar(identifier: identifier)
        device.timeZone = TimeZone(identifier: "America/New_York")!
        let gregorian = Self.gregorian("America/New_York")
        for day in [Day(year: 2027, month: 3, day: 14), Day(year: 2027, month: 11, day: 7)] {
            let time = day.at(hour: 7, minute: 0, calendar: device)
            #expect(time == day.at(hour: 7, minute: 0, timeZone: gregorian.timeZone))
            #expect(time == gregorian.date(from: DateComponents(year: day.year, month: day.month, day: day.dayOfMonth, hour: 7)))
            #expect(day.at(minutes: 23 * 60 + 30, calendar: device) == day.at(hour: 23, minute: 30, timeZone: gregorian.timeZone))
            #expect(day.at(sameTimeAs: time, calendar: device) == time)
            #expect(Day(time, calendar: device) == day)
        }
    }

    @Test func isoAcceptsOnlyRealDates() {
        #expect(Day(iso: "2024-02-29") == Day(year: 2024, month: 2, day: 29))
        for text in [
            "2026-02-29", "2026-02-30", "2026-13-01", "2026-00-10", "2026-10-00", "2026-x-10-18", "2026-10", "", "2026-10-18T00:00",
            "2026--10-18", "2026-01-9223372036854775807", "9223372036854775807-01-01", "2026-9223372036854775807-01",
        ] {
            #expect(Day(iso: text) == nil, "\(text)")
        }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([Day].self, from: Data(#"["2026-02-30"]"#.utf8)) }
    }

    /// A damaged backup can hold any number of weeks, and a whole number is 32 bits on some phones and watches. Real ones, and
    /// thousands of years of them, are seven days each.
    @Test func weeksPastAnyCalendarFitThirtyTwoBits() {
        let start = Day(year: 2026, month: 10, day: 5)
        for weeks in [-1_000_000, -5_000, -1, 0, 1, 52, 5_000, 1_000_000] { #expect(start.adding(weeks: weeks) == start.adding(days: weeks * 7)) }
        for weeks in [306_783_379, Int(Int32.max), Int(Int32.min), .max / 7 + 1, .max, .min] {
            #expect(Int32(exactly: start.adding(weeks: weeks).ordinal) != nil, "\(weeks)")
            var block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 4)
            // Past `init`, which allows no fewer than one and none, as decoding does.
            block.loadingWeeks = weeks
            block.deloadWeeks = weeks
            for block in [block, BlockScheduler.aligned(block)] {
                #expect(Int32(exactly: block.end.ordinal) != nil && Int32(exactly: block.weeksTotal * 7) != nil, "\(weeks)")
            }
            let phase = NutritionPhase(kind: .cut, plannedWeeks: weeks, start: start, source: .macroTrack)
            #expect(phase.end.flatMap { Int32(exactly: $0.ordinal) } != nil, "\(weeks)")
        }
    }

    @Test func aCorruptTimestampDoesntTrap() {
        for seconds in [1e300, -1e300, .infinity, .nan] {
            #expect(Day(Date(timeIntervalSince1970: seconds), timeZone: .gmt) == Day(ordinal: 0))
        }
    }
}

@Suite("Units")
struct UnitTests {
    @Test func onlyTheUSDefaultsToPoundsAndInches() {
        #expect(UnitPreference.regional(for: Locale(identifier: "en_US")) == UnitPreference(weight: .lb, length: .inch))
        #expect(UnitPreference.regional(for: Locale(identifier: "en_GB")) == UnitPreference(weight: .kg, length: .cm))
        #expect(UnitPreference.regional(for: Locale(identifier: "fr_FR")) == UnitPreference(weight: .kg, length: .cm))
    }

    @Test func slopes() {
        #expect(leastSquaresSlope(x: [0, 1, 2, 3], y: [1, 3, 5, 7]) == 2)
        #expect(leastSquaresSlope(x: [2, 2, 2], y: [1, 3, 5]) == nil)
        #expect(leastSquaresSlope(x: [1], y: [1]) == nil)
        #expect(leastSquaresSlope(x: [1, 2], y: [1]) == nil)
        #expect([5.0, 4, 3].slope == -1)
        #expect([5.0].slope == nil)
    }
}

@Suite("Strength scoring")
struct StrengthScoringTests {
    /// A ruler marks the level by its place, and the words beside it say its name.
    @Test func theLevelReachedIsTheOneThatsNamed() {
        let levels = ["Beginner", "Novice", "Intermediate", "Advanced", "Elite"]
        for score in stride(from: 0, through: 130, by: 0.5) {
            #expect(StrengthStandards.level(for: score) == StrengthStandards.reached(score).map { levels[$0] } ?? "Untrained", "\(score)")
        }
    }

    @Test func anchorsAtReferenceBodyweight() {
        // A 100 kg bench at 80 kg bodyweight is 1.25 × BW: the intermediate anchor.
        let score = StrengthStandards.score(.horizontalPress, oneRepMaxKg: 100, bodyweightKg: 80, sex: .male)
        #expect(abs(score - 60) < 0.01)
        #expect(StrengthStandards.level(for: score) == "Intermediate")
        let inverse = StrengthStandards.oneRepMax(for: 60, .horizontalPress, bodyweightKg: 80, sex: .male)
        #expect(abs(inverse - 100) < 0.1)
    }

    @Test func heavierLiftersNeedASmallerMultiple() {
        let light = StrengthStandards.score(.squat, oneRepMaxKg: 140, bodyweightKg: 70, sex: .male)
        let heavy = StrengthStandards.score(.squat, oneRepMaxKg: 200, bodyweightKg: 100, sex: .male)
        // Both lift 2× bodyweight. Strength per kg falls as bodyweight rises, so the heavier
        // lifter's 2× is the bigger feat and scores higher.
        #expect(heavy > light)
        #expect(StrengthStandards.score(.squat, oneRepMaxKg: 0, bodyweightKg: 80, sex: .male) == 0)
    }

    @Test func imbalancePriorities() {
        let day = Day(year: 2026, month: 1, day: 1)
        let profile = StrengthProfile(
            categories: [
                CategoryScore(category: .squat, oneRepMaxKg: 160, score: 82, exerciseID: "a", day: day),
                CategoryScore(category: .floorPull, oneRepMaxKg: 190, score: 80, exerciseID: "b", day: day),
                CategoryScore(category: .horizontalPress, oneRepMaxKg: 80, score: 55, exerciseID: "c", day: day),
                CategoryScore(category: .verticalPull, oneRepMaxKg: 95, score: 52, exerciseID: "d", day: day),
                CategoryScore(category: .verticalPress, oneRepMaxKg: 50, score: 50, exerciseID: "e", day: day),
            ], bodyweightKg: 80, sex: .male)
        let priorities = profile.priorities
        #expect(priorities.contains { $0.target == .region(.upperPush) && $0.emphasis > 0 })
        #expect(priorities.contains { $0.target == .region(.lower) && $0.emphasis < 0 })
        #expect(profile.weakest?.category == .verticalPress)
        #expect(abs((profile.overall ?? 0) - 63.8) < 0.01)
    }

    /// A sum of doubles turns on its order in the last bit, and the scores come out of a dictionary.
    @Test func theOverallScoreIsTheSameInAnyOrder() {
        let day = Day(year: 2026, month: 1, day: 1)
        let scores = zip(StrengthCategory.allCases, [10.1, 20.2, 30.3, 40.7, 50.9, 61.3, 72.6]).map { category, score in
            CategoryScore(category: category, oneRepMaxKg: 100, score: score, exerciseID: category.rawValue, day: day)
        }
        let overall = StrengthProfile(categories: scores, bodyweightKg: 80, sex: .male).overall
        for turn in 1..<scores.count {
            let turned = Array(scores[turn...] + scores[..<turn])
            #expect(StrengthProfile(categories: turned, bodyweightKg: 80, sex: .male).overall == overall, "from the \(turn)th")
            #expect(StrengthProfile(categories: turned.reversed(), bodyweightKg: 80, sex: .male).overall == overall, "back from the \(turn)th")
        }
    }

    /// Two lifts that score the same for a category: the row opens the same one each time.
    @Test func liftsThatScoreTheSameAreAlwaysPickedTheSame() throws {
        let day = Day(year: 2026, month: 1, day: 1)
        let noon = day.at(hour: 12, minute: 0, timeZone: .gmt)
        var history: [String: [LoggedSet]] = [:]
        var lifts: [String: any ExerciseTraits] = [:]
        for letter in "hgfedcba" {
            var lift = TestExercise.bench
            lift.id = "bench-\(letter)"
            lifts[lift.id] = lift
            history[lift.id] = [LoggedSet(exerciseID: lift.id, date: noon, kind: .working, loadKg: 100, reps: 1)]
        }
        let profile = StrengthEstimator.profile(
            history: history, exercises: lifts, trust: TrustState(experience: .intermediate), bodyweightKg: 80, sex: .male,
            today: day.adding(days: 1))
        #expect(try #require(profile.categories.first).exerciseID == "bench-a")
    }

    @Test func eachPriorityAppearsOnce() {
        let day = Day(year: 2026, month: 1, day: 1)
        // Legs ahead of upper body and pressing ahead of pulling: both rules ask for more pulling.
        let profile = StrengthProfile(
            categories: [
                CategoryScore(category: .squat, oneRepMaxKg: 160, score: 80, exerciseID: "a", day: day),
                CategoryScore(category: .floorPull, oneRepMaxKg: 190, score: 80, exerciseID: "b", day: day),
                CategoryScore(category: .horizontalPress, oneRepMaxKg: 100, score: 70, exerciseID: "c", day: day),
                CategoryScore(category: .verticalPress, oneRepMaxKg: 60, score: 70, exerciseID: "d", day: day),
                CategoryScore(category: .verticalPull, oneRepMaxKg: 90, score: 55, exerciseID: "e", day: day),
                CategoryScore(category: .horizontalPull, oneRepMaxKg: 70, score: 55, exerciseID: "f", day: day),
            ], bodyweightKg: 80, sex: .male)
        let ids = profile.priorities.map(\.id)
        #expect(Set(ids).count == ids.count, "\(ids)")
        let pull = profile.priorities.first { $0.target == .region(.upperPull) }
        // The emphasis adds up as the generator would add it, and both reasons are kept.
        #expect(abs((pull?.emphasis ?? 0) - 1.7) < 1e-9)
        #expect(pull?.reason.contains("Legs are well ahead") == true && pull?.reason.contains("Pressing is ahead") == true)
    }

    @Test func ratioTablesCoverEveryCategory() {
        for category in StrengthCategory.allCases {
            for sex in [BiologicalSex.male, .female, .unspecified] {
                let table = StrengthStandards.ratios(category, sex)
                #expect(table.count == StrengthStandards.anchors.count && table == table.sorted())
            }
        }
    }

    @Test func estimatesWeighRatingsByTrust() {
        let set = LoggedSet(exerciseID: "x", kind: .working, loadKg: 100, reps: 5, rating: .green)
        let low = StrengthEstimator.estimate(set, basis: .external, trust: TrustState(prior: 0.1))!
        let high = StrengthEstimator.estimate(set, basis: .external, trust: TrustState(prior: 0.9))!
        let floor = OneRepMax.epley(100, reps: 5)
        #expect(low > floor && high > low)
        let repOut = LoggedSet(exerciseID: "x", kind: .repOut, loadKg: 100, reps: 8)
        #expect(StrengthEstimator.estimate(repOut, basis: .external, trust: TrustState(prior: 0.1)) == OneRepMax.epley(100, reps: 8))
        let warmup = LoggedSet(exerciseID: "x", kind: .warmup, loadKg: 60, reps: 5)
        #expect(StrengthEstimator.estimate(warmup, basis: .external, trust: TrustState(prior: 0.5)) == nil)
    }

    @Test func pullUpsCountTheBody() {
        let set = LoggedSet(exerciseID: "pull-up", kind: .repOut, loadKg: 10, reps: 5, bodyweightKg: 80)
        #expect(StrengthEstimator.estimate(set, basis: .bodyweightPlus, trust: TrustState(prior: 0.5)) == OneRepMax.epley(90, reps: 5))
        #expect(OneRepMax.effectiveLoad(20, basis: .assisted, bodyweightKg: 80) == 60)
    }
}

@Suite("Trust calibration")
struct TrustTests {
    @Test func repOutRevealsSandbagging() {
        let date = Date()
        let sets = [
            LoggedSet(exerciseID: "machine-chest-press", date: date, kind: .working, loadKg: 50, reps: 8, rating: .orange),
            LoggedSet(exerciseID: "machine-chest-press", date: date, kind: .repOut, loadKg: 50, reps: 14),
        ]
        let observations = Calibration.observations(sets: sets, exercise: TestExercise.chestPress)
        #expect(observations.count == 1)
        #expect((observations.first?.error ?? 0) > 2)
        #expect(observations.first?.source == .repOut)
    }

    @Test func accurateRatingIsConfirmed() {
        let date = Date()
        let sets = [
            LoggedSet(exerciseID: "machine-chest-press", date: date, kind: .working, loadKg: 50, reps: 10, rating: .orange),
            LoggedSet(exerciseID: "machine-chest-press", date: date, kind: .repOut, loadKg: 50, reps: 11),
        ]
        let observations = Calibration.observations(sets: sets, exercise: TestExercise.chestPress)
        #expect(observations.map(\.error) == [0])
        var trust = TrustState(experience: .novice)
        let before = trust.score
        trust.record(observations)
        #expect(trust.score > before)
    }

    @Test func heavierLaterSetShowsMoreWasLeft() {
        let date = Date()
        let sets = [
            LoggedSet(exerciseID: "machine-chest-press", date: date, kind: .working, loadKg: 40, reps: 10, rating: .orange),
            LoggedSet(exerciseID: "machine-chest-press", date: date, kind: .working, loadKg: 55, reps: 10, rating: .orange),
        ]
        let observations = Calibration.observations(sets: sets, exercise: TestExercise.chestPress)
        #expect(observations.count == 1)
        #expect(observations.first?.source == .verification)
        #expect((observations.first?.error ?? 0) > 1)
    }

    @Test func overconfidenceLowersTrust() {
        var trust = TrustState(experience: .experienced)
        let start = trust.score
        let day = Day(year: 2026, month: 1, day: 1)
        trust.record(
            (0..<8).map { _ in
                CalibrationObservation(day: day, exerciseID: "x", rating: .green, error: -3, source: .repOut, tier: .safeToFail)
            })
        #expect(trust.score < start - 0.2)
        #expect(trust.bias < -1)
        #expect(trust.reserve(for: .green) < SetRating.green.nominalRIR)
    }

    @Test func freeWeightEvidenceCountsLess() {
        let day = Day(year: 2026, month: 1, day: 1)
        var machine = TrustState(prior: 0.5)
        var barbell = TrustState(prior: 0.5)
        machine.record([CalibrationObservation(day: day, exerciseID: "m", rating: .orange, error: 0, source: .repOut, tier: .safeToFail)])
        barbell.record([CalibrationObservation(day: day, exerciseID: "b", rating: .orange, error: 0, source: .repOut, tier: .failWithSetup)])
        #expect(machine.score > barbell.score)
    }
}

@Suite("Autoregulation")
struct AutoregulationTests {
    let context = Autoregulation.Context(
        exercise: TestExercise.chestPress, increments: FixedIncrements(stepKg: 5),
        trust: TrustState(prior: 0.8), repRange: RepRange(8, 12))
    let planned = SetPrescription(kind: .working, loadKg: 50, targetReps: 10, targetRIR: 2)

    @Test func greenBumps() {
        let done = LoggedSet(exerciseID: "machine-chest-press", kind: .working, loadKg: 50, reps: 10, rating: .green)
        let adjustment = Autoregulation.next(after: done, planned: planned, context: context)
        #expect(adjustment.kind == .bump)
        #expect((adjustment.next.loadKg ?? 0) > 50)
        #expect((adjustment.next.loadKg ?? 0) <= 60)
    }

    @Test func orangeHolds() {
        let done = LoggedSet(exerciseID: "machine-chest-press", kind: .working, loadKg: 50, reps: 10, rating: .orange)
        let adjustment = Autoregulation.next(after: done, planned: planned, context: context)
        #expect(adjustment.kind == .hold)
        #expect(adjustment.next.loadKg == 50)
    }

    @Test func orangeIsVerifiedWhenTrustIsLow() {
        var low = context
        low.trust = TrustState(prior: 0.2)
        let done = LoggedSet(exerciseID: "machine-chest-press", kind: .working, loadKg: 50, reps: 10, rating: .orange)
        let adjustment = Autoregulation.next(after: done, planned: planned, context: low)
        #expect(adjustment.kind == .verify)
        #expect(adjustment.next.loadKg == 55)
        low.verifiedAlready = true
        #expect(Autoregulation.next(after: done, planned: planned, context: low).kind == .hold)
        // Racked barbell lifts only with safeties set.
        var bench = low
        bench.exercise = TestExercise.bench
        bench.verifiedAlready = false
        #expect(Autoregulation.next(after: done, planned: planned, context: bench).kind == .hold)
        bench.hasSafeties = true
        #expect(Autoregulation.next(after: done, planned: planned, context: bench).kind == .verify)
    }

    @Test func redDrops() {
        let done = LoggedSet(exerciseID: "machine-chest-press", kind: .working, loadKg: 50, reps: 6, targetReps: 10, rating: .red)
        let adjustment = Autoregulation.next(after: done, planned: planned, context: context)
        #expect(adjustment.kind == .drop)
        #expect((adjustment.next.loadKg ?? 99) < 50)
        #expect(adjustment.message.contains("just data"))
    }

    @Test func findingWeightSettles() {
        let finding = SetPrescription(kind: .findingWeight, loadKg: nil, targetReps: 10, targetRIR: 2)
        let easy = LoggedSet(exerciseID: "machine-chest-press", kind: .findingWeight, loadKg: 30, reps: 10, rating: .green)
        let up = Autoregulation.next(after: easy, planned: finding, context: context)
        #expect(up.next.kind == .findingWeight)
        #expect((up.next.loadKg ?? 0) >= 35)
        let right = LoggedSet(exerciseID: "machine-chest-press", kind: .findingWeight, loadKg: 45, reps: 10, rating: .orange)
        let found = Autoregulation.next(after: right, planned: finding, context: context)
        #expect(found.kind == .found)
        #expect(found.next.kind == .working)
        #expect(found.next.loadKg == 45)
        #expect(found.next.targetReps < 10, "the set after a just-right one expects a rep or so fewer")
    }

    /// 225 lb (102.5 kg) squats in a 5–8 range, with the 150 s the plan gives a heavy compound.
    let squat = Autoregulation.Context(
        exercise: TestExercise.squat, increments: FixedIncrements(stepKg: 2.5), trust: TrustState(prior: 0.8),
        repRange: RepRange(5, 8), restSeconds: 150)
    let squatSet = SetPrescription(kind: .working, loadKg: 102.5, targetReps: 8, targetRIR: 2)

    func squats(_ reps: Int, _ rating: SetRating) -> LoggedSet {
        LoggedSet(exerciseID: "barbell-back-squat", kind: .working, loadKg: 102.5, reps: reps, targetReps: 8, rating: rating)
    }

    @Test("Just right keeps the weight and aims for the reps the rest gives back, not the same again")
    func justRightExpectsRepsToFall() {
        let adjustment = Autoregulation.next(after: squats(8, .orange), planned: squatSet, context: squat)
        #expect(adjustment.kind == .hold)
        #expect(adjustment.next.loadKg == 102.5)
        #expect((6...7).contains(adjustment.next.targetReps), "\(adjustment.next.targetReps)")
        #expect(adjustment.message.contains("aim for \(adjustment.next.targetReps)"))
        #expect(adjustment.fatigue?.reps() == adjustment.next.targetReps)
        // A short rest leaves fewer reps; a long one gives more of them back.
        var short = squat
        short.restSeconds = 45
        #expect(Autoregulation.next(after: squats(8, .orange), planned: squatSet, context: short).next.targetReps < adjustment.next.targetReps)
        var long = squat
        long.restSeconds = 300
        #expect(Autoregulation.next(after: squats(8, .orange), planned: squatSet, context: long).next.targetReps > adjustment.next.targetReps)
    }

    @Test("A miss keeps the weight while the reps stay in the range, and comes down below it")
    func missHoldsInTheRange() {
        let held = Autoregulation.next(after: squats(7, .red), planned: squatSet, context: squat)
        #expect(held.kind == .hold)
        #expect(held.next.loadKg == 102.5)
        #expect(held.next.targetReps == 5)
        #expect(held.message.contains("just data"))
        let dropped = Autoregulation.next(after: squats(5, .red), planned: squatSet, context: squat)
        #expect(dropped.kind == .drop)
        #expect((dropped.next.loadKg ?? 999) < 102.5)
        #expect(dropped.next.targetReps == 5)
        #expect(dropped.fatigue == nil)
    }

    @Test("Just right at the bottom of the range lightens the next set to stay in it")
    func justRightAtTheBottomLightens() {
        let adjustment = Autoregulation.next(after: squats(5, .orange), planned: squatSet, context: squat)
        #expect(adjustment.kind == .drop)
        #expect((adjustment.next.loadKg ?? 999) < 102.5)
        #expect(adjustment.next.targetReps == 5)
        #expect(adjustment.message.contains("5–8"))
    }

    @Test("A check on a just-right set asks for the reps the rest gives back, one step up")
    func verificationAllowsForFatigue() {
        var low = squat
        low.trust = TrustState(prior: 0.2)
        low.hasSafeties = true
        let adjustment = Autoregulation.next(after: squats(8, .orange), planned: squatSet, context: low)
        #expect(adjustment.kind == .verify)
        #expect(adjustment.next.loadKg == 105)
        #expect(adjustment.next.targetReps < 8)
    }

    @Test("A shorter rest than planned works the next set out again")
    func shorterRestLowersTheTarget() throws {
        let basis = try #require(Autoregulation.next(after: squats(8, .orange), planned: squatSet, context: squat).fatigue)
        #expect(basis.reps(restSeconds: 45) < basis.reps())
        #expect(basis.reps(restSeconds: 300) >= basis.reps())
        // The set after carries on as if this one comes out as aimed.
        #expect(basis.following.reps() <= basis.reps())
        #expect(basis.following.capacity == Double(basis.reps()) + basis.aim)
    }

    @Test("A miss falls short when the rest before it should have left more than a rep more")
    func missesFatigueDoesntExplain() {
        func set(_ kg: Double, _ reps: Int, _ rating: SetRating, rest: Int? = nil) -> LoggedSet {
            LoggedSet(
                exerciseID: "barbell-back-squat", loadKg: kg, reps: reps, targetReps: 8, rating: rating,
                restBeforeSeconds: rest.map { $0 + 3 * reps })
        }
        let squat = TestExercise.squat
        let first = set(100, 8, .orange)
        // Two minutes after 8 with one left in hand there are about seven in it: seven is fatigue, five isn't.
        #expect(!SetFatigue.fellShort(set(100, 7, .red, rest: 120), after: first, exercise: squat))
        #expect(SetFatigue.fellShort(set(100, 5, .red, rest: 120), after: first, exercise: squat))
        #expect(!SetFatigue.fellShort(set(100, 5, .orange, rest: 120), after: first, exercise: squat), "only a miss")
        // Straight back to the bar, five is what's left.
        #expect(!SetFatigue.fellShort(set(100, 5, .red, rest: 20), after: first, exercise: squat))
        // Lighter there should be more in it, heavier fewer: the weight's doing, not the rest's.
        #expect(SetFatigue.fellShort(set(90, 6, .red, rest: 120), after: first, exercise: squat))
        #expect(!SetFatigue.fellShort(set(115, 2, .red, rest: 120), after: first, exercise: squat))
    }

    @Test func assistedGetsHarderByRemovingAssistance() {
        var assisted = TestExercise.pullUp
        assisted.loadBasis = .assisted
        let ctx = Autoregulation.Context(
            exercise: assisted, increments: FixedIncrements(stepKg: 5), trust: TrustState(prior: 0.8),
            repRange: RepRange(6, 10))
        let done = LoggedSet(exerciseID: "pull-up", kind: .working, loadKg: 30, reps: 8, rating: .green, bodyweightKg: 80)
        let adjustment = Autoregulation.next(
            after: done, planned: SetPrescription(kind: .working, loadKg: 30, targetReps: 8, targetRIR: 2), context: ctx)
        #expect((adjustment.next.loadKg ?? 99) < 30)
    }
}

@Suite("Progression")
struct ProgressionTests {
    @Test func firstTimeFindsAWeight() {
        let context = ProgressionContext(
            exercise: TestExercise.chestPress, increments: FixedIncrements(stepKg: 5), trust: TrustState(prior: 0.3),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: [])
        let p = Progression.prescribe(SlotTarget(sets: 3, repRange: RepRange(8, 12), targetRIR: 2), context)
        #expect(p.mode == .findingWeight)
        #expect(p.sets.allSatisfy { $0.loadKg == nil && $0.targetReps == 10 })
        // At the middle of the range, where the sessions after aim: not 10 whatever the range.
        for (range, reps) in [(RepRange(3, 6), 5), (RepRange(5, 8), 7), (RepRange(6, 10), 8), (RepRange(10, 15), 13), (RepRange(12, 20), 16)] {
            let finding = Progression.prescribe(SlotTarget(sets: 3, repRange: range, targetRIR: 2), context)
            #expect(finding.sets.allSatisfy { $0.targetReps == reps }, "\(range.label)")
            #expect(finding.reason.contains("for \(reps)"))
        }
    }

    @Test("A block's first week comes down to its target, not within a step of the last block's heaviest")
    func aBlocksFirstWeekStartsLighter() {
        // The end of a strength block: bench 100 × 5, just right.
        let history = (0..<3).map { index in
            LoggedSet(
                exerciseID: "barbell-bench-press", date: Self.night.addingTimeInterval(Double(index) * 180), kind: .working, loadKg: 100,
                reps: 5, rating: .orange, restBeforeSeconds: index == 0 ? nil : 180)
        }
        // A size block's first week: 6–10 reps, aiming for 8 with 3 in reserve, about 88 kg.
        let size = SlotTarget(sets: 3, repRange: RepRange(6, 10), targetRIR: 3, firstWeek: true)
        let first = Progression.prescribe(size, context(.bench, step: 2.5, history: history))
        #expect(first.sets.allSatisfy { $0.targetReps == 8 })
        let load = first.sets.first?.loadKg ?? 0
        #expect(load > 80 && load <= 90, "\(load)")
        // Later in a block the same session is an off day at most, and the weight holds within a step.
        var later = size
        later.firstWeek = false
        #expect(Progression.prescribe(later, context(.bench, step: 2.5, history: history)).sets.allSatisfy { $0.loadKg == 97.5 })
    }

    @Test("A weight done for the reps is never lighter next week, however close to failure it went")
    func theRepsDoneHoldTheWeight() {
        // Week one asked 3 in reserve; the lifter pushed past the plan to 100 × 8, 7, 7, all just right.
        func session(_ reps: [Int]) -> [LoggedSet] {
            reps.enumerated().map { index, done in
                LoggedSet(
                    exerciseID: "barbell-bench-press", date: Self.night.addingTimeInterval(Double(index) * 180), kind: .working, loadKg: 100,
                    reps: done, targetReps: 8, rating: .orange, restBeforeSeconds: index == 0 ? nil : 150)
            }
        }
        // Week two aims for 8 with 2.5 in reserve. Just right at 100 × 8, read by trust, is about half a
        // rep in hand, so the estimate says 95; but 8 was done at 100, so 100 it is.
        let week = SlotTarget(sets: 3, repRange: RepRange(6, 10), targetRIR: 2.5)
        let held = Progression.prescribe(week, context(.bench, step: 2.5, history: session([8, 7, 7])))
        #expect(held.sets.allSatisfy { $0.loadKg == 100 && $0.targetReps == 8 })
        #expect(held.reason.hasPrefix("Same weight"), "\(held.reason)")
        // The assessment's second week asks 3 in reserve again: held all the same.
        var assessment = week
        assessment.targetRIR = 3
        #expect(Progression.prescribe(assessment, context(.bench, step: 2.5, history: session([8, 7, 7]))).sets.allSatisfy { $0.loadKg == 100 })
        // Short of the reps, an off day, it still slides back a step to land them.
        let short = Progression.prescribe(week, context(.bench, step: 2.5, history: session([6, 6, 5])))
        #expect(short.sets.allSatisfy { $0.loadKg == 97.5 })
        // Past the reps and easy, the estimate moves it up as before.
        let easy = session([10, 10, 10]).map { set in
            var set = set
            set.rating = .green
            return set
        }
        #expect(Progression.prescribe(week, context(.bench, step: 2.5, history: easy)).sets.allSatisfy { ($0.loadKg ?? 0) > 100 })
    }

    @Test func deloadHalvesSetsAndLightens() {
        let date = Date()
        let history = (0..<3).map { _ in
            LoggedSet(exerciseID: "barbell-bench-press", date: date, kind: .working, loadKg: 100, reps: 6, rating: .orange)
        }
        let context = ProgressionContext(
            exercise: TestExercise.bench, increments: FixedIncrements(stepKg: 2.5), trust: TrustState(prior: 0.6),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history)
        let p = Progression.prescribe(SlotTarget(sets: 4, repRange: RepRange(5, 8), targetRIR: 1, deload: true), context)
        #expect(p.mode == .deload)
        #expect(p.sets.count == 2)
        #expect(p.sets.allSatisfy { ($0.loadKg ?? 999) < 100 })
    }

    @Test func coarseIncrementsClimbReps() {
        let date = Date()
        let history = (0..<3).map { _ in LoggedSet(exerciseID: "db", date: date, kind: .working, loadKg: 10, reps: 10, rating: .orange) }
        var exercise = TestExercise.chestPress
        exercise.equipment = .dumbbell
        exercise.loadBasis = .perHand
        let context = ProgressionContext(
            exercise: exercise, increments: FixedIncrements(stepKg: 2), trust: TrustState(prior: 0.6),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history)
        let p = Progression.prescribe(SlotTarget(sets: 3, repRange: RepRange(8, 12), targetRIR: 2), context)
        #expect(p.mode == .reps)
        #expect(p.sets.first?.targetReps == 11)
        #expect(p.sets.first?.loadKg == 10)
    }

    @Test("On coarse steps, a miss well under the range steps back; a rep short holds")
    func coarseMissWellShortStepsBack() {
        func next(after sets: [(Double, Int, SetRating)]) -> SetPrescription? {
            let history = sets.enumerated().map { index, set in
                LoggedSet(
                    exerciseID: "leg-curl", date: Self.night.addingTimeInterval(Double(index) * 120), kind: .working, loadKg: set.0, reps: set.1,
                    targetReps: 10, rating: set.2, restBeforeSeconds: index == 0 ? nil : 120)
            }
            let context = ProgressionContext(
                exercise: TestExercise.chestPress, increments: FixedIncrements(stepKg: 5), trust: TrustState(prior: 0.5),
                phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history)
            let p = Progression.prescribe(SlotTarget(sets: 3, repRange: RepRange(10, 15), targetRIR: 2), context)
            #expect(p.mode == .reps)
            return p.sets.first
        }
        // 45 for 11, then a push to 50 that got 6: next time is 45 for 10, not 50 for 10.
        let pushed = next(after: [(45, 11, .green), (50, 6, .red)])
        #expect(pushed?.loadKg == 45)
        #expect(pushed?.targetReps == 10)
        // A rep short of the floor is the same weight again.
        let close = next(after: [(50, 9, .red), (50, 9, .red)])
        #expect(close?.loadKg == 50)
        #expect(close?.targetReps == 10)
    }

    @Test func injuryRampLightensTheLoad() {
        let date = Date()
        let history = (0..<3).map { _ in
            LoggedSet(exerciseID: "barbell-bench-press", date: date, kind: .working, loadKg: 100, reps: 6, rating: .orange)
        }
        let full = ProgressionContext(
            exercise: TestExercise.bench, increments: FixedIncrements(stepKg: 2.5), trust: TrustState(prior: 0.6),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history)
        var ramp = full
        ramp.loadFactor = 0.7
        let target = SlotTarget(sets: 3, repRange: RepRange(5, 8), targetRIR: 2)
        #expect((Progression.prescribe(target, ramp).sets.first?.loadKg ?? 999) < (Progression.prescribe(target, full).sets.first?.loadKg ?? 0))
    }

    @Test("Reps falling set to set as fatigue says aren't misses that hold progression back")
    func fatigueIsNotAMiss() {
        func session(_ sets: [(Int, SetRating)]) -> [LoggedSet] {
            sets.enumerated().map { index, set in
                LoggedSet(
                    exerciseID: "barbell-back-squat", date: Self.night.addingTimeInterval(Double(index) * 180), kind: .working,
                    loadKg: 102.5, reps: set.0, targetReps: 8, rating: set.1, restBeforeSeconds: index == 0 ? nil : 180)
            }
        }
        let trust = TrustState(prior: 0.8)
        let fatigue = session([(8, .orange), (7, .red), (6, .red)])
        #expect(Progression.shortfalls(fatigue, at: 102.5, exercise: TestExercise.squat, trust: trust) == 0)
        let short = session([(8, .orange), (5, .red), (2, .red)])
        #expect(Progression.shortfalls(short, at: 102.5, exercise: TestExercise.squat, trust: trust) == 2)
    }

    @Test func rirFallsAcrossTheBlock() {
        #expect(Progression.targetRIR(week: 0, of: 5) == 3)
        #expect(Progression.targetRIR(week: 4, of: 5) == 0.5)
        #expect(Progression.targetRIR(week: 2, of: 5) > Progression.targetRIR(week: 3, of: 5))
    }

    /// Midnight on a fixed summer day, in this machine's time zone (sets are grouped by its days).
    static let night = Day(year: 2026, month: 6, day: 10).date()

    func context(_ exercise: TestExercise, step: Double, history: [LoggedSet], loadFactor: Double = 1) -> ProgressionContext {
        ProgressionContext(
            exercise: exercise, increments: FixedIncrements(stepKg: step), trust: TrustState(prior: 0.6),
            phase: NutritionPhase.assumedMaintenance.effects, loadFactor: loadFactor, bodyweightKg: 80, history: history)
    }

    @Test(arguments: [0.6, 0.92])
    func aDeloadDuringARampScalesTheEffectiveLoad(_ factor: Double) {
        let deload = SlotTarget(sets: 4, repRange: RepRange(5, 8), targetRIR: 1, deload: true)
        // External: 87.5 kg last time, so at most 87.5 × 0.88 × the factor, on the gym's 2.5 kg steps.
        let bench = (0..<3).map { _ in
            LoggedSet(exerciseID: "barbell-bench-press", date: Self.night, kind: .working, loadKg: 87.5, reps: 6, rating: .orange)
        }
        for set in Progression.prescribe(deload, context(.bench, step: 2.5, history: bench, loadFactor: factor)).sets {
            let load = set.loadKg ?? 0
            #expect(load <= 87.5 * 0.88 * factor && load > 0)
            #expect(abs(load / 2.5 - (load / 2.5).rounded()) < 1e-9, "\(load) kg isn't on 2.5 kg steps")
        }
        // Assisted: 20 kg of help at 80 kg is 60 kg lifted. Easing in means more help, never less.
        var assisted = TestExercise.pullUp
        assisted.loadBasis = .assisted
        let pullUps = (0..<3).map { _ in
            LoggedSet(exerciseID: "pull-up", date: Self.night, kind: .working, loadKg: 20, reps: 8, rating: .orange, bodyweightKg: 80)
        }
        for set in Progression.prescribe(deload, context(assisted, step: 2.5, history: pullUps, loadFactor: factor)).sets {
            let help = set.loadKg ?? 0
            #expect(help > 20)
            #expect(80 - help <= 60 * 0.88 * factor)
        }
    }

    @Test func noRepOutWhileALiftRampsBack() {
        let history = (0..<3).map { _ in
            LoggedSet(exerciseID: "leg-extension", date: Self.night, kind: .working, loadKg: 60, reps: 12, rating: .orange)
        }
        let checkIn = SlotTarget(sets: 3, repRange: RepRange(10, 15), targetRIR: 1, deload: true, repOut: true)
        // Fresh: the check-in's last set goes to failure at the last working weight.
        let fresh = Progression.prescribe(checkIn, context(.legExtension, step: 5, history: history))
        #expect(fresh.sets.last?.kind == .repOut && fresh.sets.last?.loadKg == 60)
        // A knee ramping back at 69%: every set stays light and short of failure.
        let ramping = Progression.prescribe(checkIn, context(.legExtension, step: 5, history: history, loadFactor: 0.69))
        #expect(ramping.sets.allSatisfy { $0.kind == .deload && ($0.loadKg ?? 99) < 60 && $0.targetRIR > 0 })
        #expect(!ramping.reason.contains("Last set"))
        // The same in a loading week on coarse dumbbell steps, where reps are trimmed instead.
        var dumbbell = TestExercise.chestPress
        dumbbell.equipment = .dumbbell
        dumbbell.loadBasis = .perHand
        let db = (0..<3).map { _ in LoggedSet(exerciseID: "db", date: Self.night, kind: .working, loadKg: 10, reps: 10, rating: .orange) }
        let loading = SlotTarget(sets: 3, repRange: RepRange(8, 12), targetRIR: 2, repOut: true)
        #expect(Progression.prescribe(loading, context(dumbbell, step: 2, history: db)).sets.last?.kind == .repOut)
        #expect(!Progression.prescribe(loading, context(dumbbell, step: 2, history: db, loadFactor: 0.7)).sets.contains { $0.kind == .repOut })
    }

    @Test func aWorkoutPastMidnightIsOneSession() {
        // Two sets just before midnight, then a third, fatigued, just after it.
        let history = [
            LoggedSet(
                exerciseID: "barbell-bench-press", date: Self.night.addingTimeInterval(-10 * 60), kind: .working, loadKg: 100, reps: 6,
                rating: .orange),
            LoggedSet(
                exerciseID: "barbell-bench-press", date: Self.night.addingTimeInterval(-4 * 60), kind: .working, loadKg: 100, reps: 6, rating: .orange
            ),
            LoggedSet(
                exerciseID: "barbell-bench-press", date: Self.night.addingTimeInterval(3 * 60), kind: .working, loadKg: 100, reps: 4, targetReps: 6,
                rating: .red),
        ]
        #expect(StrengthEstimator.sessions(history).count == 1)
        #expect(
            StrengthEstimator.sessionBests(history, basis: .external, trust: TrustState(prior: 0.6)).map(\.day) == [Day(year: 2026, month: 6, day: 9)]
        )
        // One red set at the end isn't a miss, so the one-step floor holds: 97.5, not 90.
        let p = Progression.prescribe(SlotTarget(sets: 3, repRange: RepRange(5, 8), targetRIR: 2), context(.bench, step: 2.5, history: history))
        #expect(p.mode == .load)
        #expect(p.sets.allSatisfy { ($0.loadKg ?? 0) >= 97.5 })
        // Sessions further apart than three hours are separate, even on one day.
        let twoADay = [
            history[0],
            LoggedSet(
                exerciseID: "barbell-bench-press", date: Self.night.addingTimeInterval(-6 * 3600), kind: .working, loadKg: 90,
                reps: 6, rating: .orange),
        ]
        #expect(StrengthEstimator.sessions(twoADay).map { $0.map(\.loadKg) } == [[90], [100]])
    }

    @Test func aStallPromptBuildsOnTheLastRealSessionNotTheDeload() {
        // Bench stuck at 100 × 5 for five weeks, then a deload session at 87.5.
        let start = Day(year: 2026, month: 3, day: 2)
        var history = stride(from: 0, through: 32, by: 4).flatMap { offset in
            (0..<3).map { _ in
                LoggedSet(
                    exerciseID: "barbell-bench-press", date: start.adding(days: offset).date().addingTimeInterval(18 * 3600), kind: .working,
                    loadKg: 100, reps: 5, rating: .orange)
            }
        }
        history += (0..<2).map { _ in
            LoggedSet(
                exerciseID: "barbell-bench-press", date: start.adding(days: 35).date().addingTimeInterval(18 * 3600), kind: .deload, loadKg: 87.5,
                reps: 5, rating: .green)
        }
        let report = Stalls.detect(
            context(.bench, step: 2.5, history: history), sets: 3, repRange: RepRange(5, 8), today: start.adding(days: 36),
            phase: NutritionPhase.assumedMaintenance.effects, beatUp: false)
        #expect(report?.reading == .programming)
        #expect(report?.suggestion?.loadKg == 102.5)
    }
}

@Suite("Blocks and life modes")
struct ScheduleTests {
    let start = Day(year: 2026, month: 3, day: 2)

    @Test func blockLengthByContext() {
        #expect(BlockScheduler.loadingWeeks(phase: NutritionPhase.assumedMaintenance.effects, experience: .intermediate) == 5)
        #expect(BlockScheduler.loadingWeeks(phase: NutritionPhase(kind: .cut, source: .macroTrack).effects, experience: .intermediate) == 4)
        #expect(BlockScheduler.loadingWeeks(phase: NutritionPhase(kind: .miniCut, source: .macroTrack).effects, experience: .intermediate) == 3)
        #expect(BlockScheduler.loadingWeeks(phase: NutritionPhase(kind: .leanBulk, source: .macroTrack).effects, experience: .novice) == 7)
    }

    private func macro(_ kind: PhaseKind, weeks: Int, from start: Day) -> NutritionPhase {
        NutritionPhase(kind: kind, plannedWeeks: weeks, start: start, source: .macroTrack)
    }

    @Test("With two weeks left of a lone phase, Stadig Lift chooses; with a cut after it, the block is planned for the cut")
    func aBlockEndsWithMacrosPhase() throws {
        let bulk = macro(.leanBulk, weeks: 6, from: start.adding(weeks: -4))
        // On its own, a lean bulk's block is six weeks of loading.
        #expect(BlockScheduler.loadingWeeks(phase: bulk.effects, experience: .intermediate) == 6)
        // Two weeks, or ten days, is under four: no block of its own and no phase after it.
        #expect(BlockScheduler.fit(start: start, phases: [bulk], experience: .intermediate) == nil)
        #expect(BlockScheduler.fit(start: start.adding(days: 4), phases: [bulk], experience: .intermediate) == nil)
        let cut = macro(.cut, weeks: 8, from: start.adding(weeks: 2))
        let joined = try #require(BlockScheduler.fit(start: start, phases: [bulk, cut], experience: .intermediate))
        #expect(joined.phase == cut)
        // From the phase's start, the whole six weeks.
        #expect(BlockScheduler.fit(start: start.adding(weeks: -4), phases: [bulk], experience: .intermediate)?.loadingWeeks == 5)
        // Exactly four weeks left is a block of its own.
        let four = try #require(BlockScheduler.fit(start: start.adding(weeks: -2), phases: [bulk], experience: .intermediate))
        #expect(four.loadingWeeks == 3 && four.blocks == 1 && four.phase == bulk)
    }

    @Test("Blocks are 4 to 8 weeks from every path")
    func blocksAreFourToEightWeeks() {
        for kind in PhaseKind.allCases {
            for experience in TrainingExperience.allCases {
                let weeks = BlockScheduler.loadingWeeks(phase: NutritionPhase(kind: kind, source: .macroTrack).effects, experience: experience)
                #expect((3...7).contains(weeks), "\(kind) \(experience)")
            }
        }
        for length in 4...20 {
            for kind in [PhaseKind.cut, .miniCut, .leanBulk, .maintenance] {
                let fit = BlockScheduler.fit(start: start, phases: [macro(kind, weeks: length, from: start)], experience: .intermediate)
                #expect(fit.map { (3...7).contains($0.loadingWeeks) } == true, "\(kind) \(length) weeks")
            }
        }
    }

    @Test("A phase with under four weeks left is planned with the phase after it, or left to Stadig Lift")
    func underFourWeeksJoinsTheNext() throws {
        let bulk = macro(.leanBulk, weeks: 6, from: start.adding(weeks: -4))
        let cut = macro(.cut, weeks: 8, from: start.adding(weeks: 2))
        let fit = try #require(BlockScheduler.fit(start: start, phases: [bulk, cut], experience: .intermediate))
        #expect(fit.phase == cut && fit.blocks == 2 && fit.loadingWeeks == 4)
        #expect(fit.reason.hasPrefix("Stadig Macro's lean bulk ends 14 days after this block starts, so it's planned for the cut after it."))
        #expect(BlockScheduler.fit(start: start, phases: [bulk], experience: .intermediate) == nil)
    }

    @Test("A short mini-cut inside a block isn't a phase change; a long phase starting there is")
    func shortPhasesAreNoChange() throws {
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 7)
        let bulk = macro(.leanBulk, weeks: 16, from: start.adding(weeks: -2))  // ended by the mini-cut
        let miniCut = macro(.miniCut, weeks: 3, from: start.adding(days: 28))
        let after = macro(.maintenance, weeks: 8, from: start.adding(days: 49))
        #expect(BlockScheduler.phaseChange(in: block, phases: [bulk, miniCut, after]) == nil)
        let cut = macro(.cut, weeks: 8, from: start.adding(days: 28))
        #expect(BlockScheduler.phaseChange(in: block, phases: [bulk, cut])?.end == start.adding(days: 27))
    }

    @Test("The owner's run fits as planned: a 10-week cut, a 5-week gain and an 8-week cut")
    func theOwnersRun() {
        let phases = [
            macro(.cut, weeks: 10, from: start), macro(.leanBulk, weeks: 5, from: start.adding(weeks: 10)),
            macro(.cut, weeks: 8, from: start.adding(weeks: 15)),
        ]
        var block = start
        var lengths: [Int] = []
        while let fit = BlockScheduler.fit(start: block, phases: phases, experience: .intermediate) {
            let length = TrainingBlock(kind: .standard, start: block, loadingWeeks: fit.loadingWeeks)
            lengths.append(length.weeksTotal)
            block = length.end.adding(days: 1)
        }
        #expect(lengths == [5, 5, 5, 4, 4])
        #expect(block == start.adding(weeks: 23))
    }

    @Test("A long phase is split into even blocks near its usual length, the last ending with it")
    func aLongPhaseIsSplit() throws {
        let bulk = macro(.leanBulk, weeks: 16, from: start)
        let first = try #require(BlockScheduler.fit(start: start, phases: [bulk], experience: .intermediate))
        #expect(first.blocks == 2 && first.loadingWeeks == 7)
        #expect(first.reason.contains("split into 2 blocks of about 8 weeks"))
        let second = try #require(BlockScheduler.fit(start: start.adding(weeks: 8), phases: [bulk], experience: .intermediate))
        #expect(second.blocks == 1 && second.loadingWeeks == 7)
        // Never more than eight weeks of loading, however long the phase.
        let year = macro(.maintenance, weeks: 52, from: start)
        let long = try #require(BlockScheduler.fit(start: start, phases: [year], experience: .novice))
        #expect(long.loadingWeeks <= BlockScheduler.loadingRange.upperBound)
    }

    @Test("Days left of a phase are planned with the next one, and a plan running out leaves it to Stadig Lift")
    func aShortRemainderJoinsTheNextPhase() throws {
        let bulk = macro(.leanBulk, weeks: 6, from: start.adding(days: -38))
        let cut = macro(.cut, weeks: 8, from: start.adding(days: 4))
        let fit = try #require(BlockScheduler.fit(start: start, phases: [bulk, cut], experience: .intermediate))
        #expect(fit.phase == cut)
        // 60 days to the cut's end, about 9 weeks, as two blocks of a cut's usual length or so.
        #expect(fit.blocks == 2 && fit.loadingWeeks == 4)
        #expect(fit.reason.hasPrefix("Stadig Macro's lean bulk ends 4 days after this block starts, so it's planned for the cut after it."))
        #expect(BlockScheduler.fit(start: start, phases: [bulk], experience: .intermediate) == nil)
    }

    @Test("Only Stadig Macro's own plan is followed: no phase that day, an answer or an assumption leaves it to Stadig Lift")
    func noPlanNoFit() {
        #expect(BlockScheduler.fit(start: start, phases: [], experience: .intermediate) == nil)
        #expect(BlockScheduler.fit(start: start, phases: [macro(.cut, weeks: 4, from: start.adding(days: 1))], experience: .intermediate) == nil)
        #expect(BlockScheduler.fit(start: start, phases: [macro(.cut, weeks: 4, from: start.adding(weeks: -4))], experience: .intermediate) == nil)
        let answered = NutritionPhase(kind: .cut, plannedWeeks: 8, start: start, source: .selfReported)
        #expect(BlockScheduler.fit(start: start, phases: [answered, .assumedMaintenance], experience: .intermediate) == nil)
        #expect(
            BlockScheduler.fit(start: start, phases: [NutritionPhase(kind: .cut, start: start, source: .macroTrack)], experience: .intermediate)
                == nil)
    }

    @Test("A phase a review ended early ends where the next begins")
    func aPhaseEndedEarlyEndsAtTheNext() throws {
        let cut = macro(.cut, weeks: 12, from: start.adding(weeks: -2))
        let dietBreak = macro(.dietBreak, weeks: 2, from: start.adding(weeks: 2))
        let fit = try #require(BlockScheduler.fit(start: start, phases: [dietBreak, cut], experience: .intermediate))
        // Two weeks of cut are left, under four: the block is planned for the diet break after it.
        #expect(fit.phase == dietBreak && fit.loadingWeeks == 3)
    }

    @Test("Over a year of Stadig Macro's phases, blocks back to back end with each phase")
    func blocksFollowAYearOfPhases() throws {
        let lengths: [(PhaseKind, Int)] = [(.cut, 12), (.dietBreak, 2), (.cut, 8), (.maintenance, 4), (.leanBulk, 20), (.miniCut, 4), (.leanBulk, 6)]
        var phases: [NutritionPhase] = []
        var day = start
        for (kind, weeks) in lengths {
            phases.append(macro(kind, weeks: weeks, from: day))
            day = day.adding(weeks: weeks)
        }
        let phaseEnds = Set(phases.compactMap(\.end))
        var block = start
        var blocks = 0
        while let fit = BlockScheduler.fit(start: block, phases: phases, experience: .intermediate) {
            let length = TrainingBlock(kind: .standard, start: block, loadingWeeks: fit.loadingWeeks)
            #expect((4...8).contains(length.weeksTotal))
            #expect(fit.phase.start.map { $0 <= length.end } == true)
            // A block that's the last of its phase ends with it, unless the phase is under four weeks.
            if fit.blocks == 1, fit.phase.plannedWeeks.map({ $0 >= 4 }) == true {
                #expect(phaseEnds.contains(length.end), "block from \(block) ends \(length.end)")
            }
            // And none is ever called out of step with the plan it was fitted to.
            #expect(BlockScheduler.phaseChange(in: length, phases: phases) == nil, "block from \(block)")
            block = length.end.adding(days: 1)
            blocks += 1
        }
        #expect(block == day)
        #expect(blocks == 10)
    }

    @Test("A block planned before Stadig Macro's phase was known to end runs through the change; one fitted to it doesn't")
    func aPhaseEndingPartwayThroughABlock() throws {
        // Six weeks of loading, planned on the day the lean bulk had four weeks left.
        let bulk = macro(.leanBulk, weeks: 8, from: start.adding(weeks: -4))
        let long = TrainingBlock(kind: .standard, start: start, loadingWeeks: 6)
        let change = try #require(BlockScheduler.phaseChange(in: long, phases: [bulk]))
        #expect(change.phase == bulk && change.end == bulk.end)
        // The block the fit gives from that day ends with it.
        let fit = try #require(BlockScheduler.fit(start: start, phases: [bulk], experience: .intermediate))
        #expect(BlockScheduler.phaseChange(in: TrainingBlock(kind: .standard, start: start, loadingWeeks: fit.loadingWeeks), phases: [bulk]) == nil)
        // A phase ending in the block's first four weeks was joined on purpose.
        #expect(BlockScheduler.phaseChange(in: long, phases: [macro(.leanBulk, weeks: 1, from: start.adding(days: -2))]) == nil)
        // A week of loading left after it is enough to rebuild for; less isn't.
        #expect(BlockScheduler.phaseChange(in: long, phases: [macro(.cut, weeks: 5, from: start)])?.end == start.adding(days: 34))
        #expect(BlockScheduler.phaseChange(in: long, phases: [macro(.cut, weeks: 5, from: start.adding(days: 1))]) == nil)
        // Only Stadig Macro's own plan counts.
        #expect(
            BlockScheduler.phaseChange(in: long, phases: [NutritionPhase(kind: .cut, plannedWeeks: 2, start: start, source: .selfReported)]) == nil)
    }

    @Test("Stadig Macro's phase on a day is the one its plan has running then, a review's change included")
    func plannedPhaseOnADay() {
        let cut = macro(.cut, weeks: 12, from: start)
        let dietBreak = macro(.dietBreak, weeks: 2, from: start.adding(weeks: 4))
        #expect(BlockScheduler.plannedPhase(on: start, phases: [cut, dietBreak]) == cut)
        #expect(BlockScheduler.plannedPhase(on: start.adding(weeks: 4), phases: [cut, dietBreak]) == dietBreak)
        #expect(BlockScheduler.plannedPhase(on: start.adding(days: -1), phases: [cut, dietBreak]) == nil)
        #expect(BlockScheduler.plannedPhase(on: start.adding(weeks: 7), phases: [cut, dietBreak]) == nil)
    }

    @Test func vacationNearTheDeloadBecomesIt() {
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5)
        let vacation = DayRange(start.adding(days: 30), start.adding(days: 38))
        let reflowed = BlockScheduler.reflow(block, vacations: [vacation])
        #expect(reflowed.effectiveDeloadStart == vacation.start)
        // The trip ends on a Thursday; the block runs on to that week's Sunday so the next starts on a Monday.
        #expect(reflowed.end == vacation.end.endOfWeek)
        #expect(reflowed.deloadReason?.contains("becomes the deload") == true)
        #expect(reflowed.week(of: start.adding(days: 31)) == .deload)
    }

    @Test func earlyVacationCutsTheBlockShort() {
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5)
        let vacation = DayRange(start.adding(days: 10), start.adding(days: 16))
        let reflowed = BlockScheduler.reflow(block, vacations: [vacation])
        // The trip ends on a Wednesday; the block ends that week's Sunday, so the fresh one starts on a Monday.
        #expect(reflowed.end == vacation.end.endOfWeek)
        #expect(reflowed.deloadReason?.contains("fresh block") == true)
    }

    @Test func vacationInTheFirstDaysMovesTheStart() {
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5)
        let vacation = DayRange(start.adding(days: 1), start.adding(days: 7))
        let reflowed = BlockScheduler.reflow(block, vacations: [vacation])
        #expect(reflowed.start == start.adding(days: 8))
        #expect(reflowed.loadingWeeks == 5)
    }

    @Test(arguments: [(2, 4), (5, 6), (0, 8)])
    func aVacationThatStartsInTheDeloadKeepsIt(_ startsAfter: Int, _ lasts: Int) {
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5)
        let vacation = DayRange(block.plannedDeloadStart.adding(days: startsAfter), block.plannedDeloadStart.adding(days: startsAfter + lasts))
        let reflowed = BlockScheduler.reflow(block, vacations: [vacation])
        // The deload days stay deload days; they don't turn back into the last, hardest loading week.
        #expect(reflowed.effectiveDeloadStart == block.plannedDeloadStart)
        #expect(reflowed.week(of: block.plannedDeloadStart) == .deload)
        #expect(reflowed.week(of: block.plannedDeloadStart.adding(days: -1)) == .loading(4))
        #expect(reflowed.end == max(block.end, vacation.end.endOfWeek))  // a trip's last week runs to its Sunday
        #expect(BlockScheduler.calendar(blocks: [reflowed], today: start).deloads.first == DayRange(block.plannedDeloadStart, reflowed.end))
        #expect((reflowed.end > block.end) == (reflowed.deloadReason?.contains("runs through the trip") == true))
    }

    @Test func aTripDuringAnEarlyDeloadStretchesIt() {
        let fatigue = FatigueAssessment(
            status: .overreached, loadRatio: 1.6, acute: 10, chronic: 6, signals: ["Sleep is short."],
            action: .deloadEarly, budgetFactor: 0.7)
        let early = BlockScheduler.deloadEarly(
            TrainingBlock(kind: .standard, start: start, loadingWeeks: 5), today: start.adding(days: 17),
            fatigue: fatigue)!
        let reflowed = BlockScheduler.reflow(early, vacations: [DayRange(start.adding(days: 20), start.adding(days: 30))])
        #expect(reflowed.effectiveDeloadStart == start.adding(days: 17))
        #expect(reflowed.end == start.adding(days: 30).endOfWeek)  // the trip's last day is a Wednesday; the deload runs to the Sunday
        // Two overlapping trips near the deload: the first becomes it, the second stretches it.
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5)
        let both = BlockScheduler.reflow(
            block,
            vacations: [
                DayRange(start.adding(days: 36), start.adding(days: 45)),
                DayRange(start.adding(days: 30), start.adding(days: 38)),
            ])
        #expect(both.effectiveDeloadStart == start.adding(days: 30))
        #expect(both.end == start.adding(days: 45).endOfWeek)  // likewise: the Sunday after the second trip's last day
    }

    @Test func shortTripsDontReshape() {
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5)
        let reflowed = BlockScheduler.reflow(block, vacations: [DayRange(start.adding(days: 12), start.adding(days: 13))])
        #expect(reflowed == block)
    }

    @Test func earlyDeloadFromFatigue() {
        let block = TrainingBlock(kind: .standard, start: start, loadingWeeks: 5)
        let fatigue = FatigueAssessment(
            status: .overreached, loadRatio: 1.6, acute: 10, chronic: 6, signals: ["Sleep is short."],
            action: .deloadEarly, budgetFactor: 0.7)
        #expect(BlockScheduler.deloadEarly(block, today: start.adding(days: 8), fatigue: fatigue) == nil)
        let moved = BlockScheduler.deloadEarly(block, today: start.adding(days: 17), fatigue: fatigue)
        #expect(moved?.effectiveDeloadStart == start.adding(days: 17))
        // Thursday's deload runs to the Sunday nearest a week on, four days, so the next block starts on a Monday.
        #expect(moved?.checkInDay == start.adding(days: 20))
    }

    @Test("a block from midweek ends on the nearest Sunday, its deload the last Monday-to-Sunday week")
    func alignedBlock() {
        let wednesday = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 12, day: 9), loadingWeeks: 4))
        #expect(wednesday.end == Day(year: 2027, month: 1, day: 10))  // Tuesday the 12th, two days early
        #expect(wednesday.deloadRange == DayRange(Day(year: 2027, month: 1, day: 4), Day(year: 2027, month: 1, day: 10)))
        #expect(wednesday.week(of: Day(year: 2027, month: 1, day: 3)) == .loading(3))
        #expect(wednesday.deloadReason?.contains("starts on a Monday") == true)
        let friday = BlockScheduler.aligned(TrainingBlock(kind: .standard, start: Day(year: 2026, month: 12, day: 11), loadingWeeks: 4))
        #expect(friday.end == Day(year: 2027, month: 1, day: 17))  // Thursday the 14th, three days late
        #expect(friday.week(of: Day(year: 2027, month: 1, day: 10)) == .loading(3))
        let monday = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 12, day: 14), loadingWeeks: 4)
        #expect(BlockScheduler.aligned(monday) == monday)
    }

    @Test("an assessment ends on the nearest Sunday, and its extra days aren't a deload")
    func alignedAssessment() {
        let block = BlockScheduler.aligned(
            TrainingBlock(kind: .assessment, start: Day(year: 2026, month: 12, day: 11), loadingWeeks: 3, deloadWeeks: 0))
        #expect(block.end == Day(year: 2027, month: 1, day: 3) && block.deloadRange == nil)
        #expect(block.week(of: Day(year: 2027, month: 1, day: 2)) == .loading(2) && block.week(of: block.end) == .loading(2))
    }

    @Test("an early deload runs from today to the Sunday nearest a week on: four to ten days")
    func earlyDeloadOnTheWeeks() throws {
        let block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 2), loadingWeeks: 5)
        let fatigue = FatigueAssessment(
            status: .overreached, loadRatio: 1.6, acute: 10, chronic: 6, signals: ["Sleep is short."],
            action: .deloadEarly, budgetFactor: 0.7)
        for (today, end) in [
            (25, Day(year: 2026, month: 11, day: 29)), (26, Day(year: 2026, month: 11, day: 29)), (27, Day(year: 2026, month: 12, day: 6)),
        ] {
            let moved = try #require(BlockScheduler.deloadEarly(block, today: Day(year: 2026, month: 11, day: today), fatigue: fatigue))
            #expect(moved.deloadRange == DayRange(Day(year: 2026, month: 11, day: today), end))
        }
    }

    @Test("a vacation runs the block or its deload on to the first Sunday on or after the trip")
    func vacationsOnTheWeeks() {
        let block = TrainingBlock(kind: .standard, start: Day(year: 2026, month: 11, day: 2), loadingWeeks: 5)  // deload Dec 7–13
        func trip(_ m1: Int, _ d1: Int, _ m2: Int, _ d2: Int) -> [DayRange] {
            [DayRange(Day(year: 2026, month: m1, day: d1), Day(year: 2026, month: m2, day: d2))]
        }
        let early = BlockScheduler.reflow(block, vacations: trip(11, 18, 11, 24))
        #expect(early.deloadRange == DayRange(Day(year: 2026, month: 11, day: 18), Day(year: 2026, month: 11, day: 29)))
        let near = BlockScheduler.reflow(block, vacations: trip(12, 3, 12, 9))
        #expect(near.deloadRange == DayRange(Day(year: 2026, month: 12, day: 3), Day(year: 2026, month: 12, day: 13)))
        let during = BlockScheduler.reflow(block, vacations: trip(12, 10, 12, 17))
        #expect(during.end == Day(year: 2026, month: 12, day: 20))
        let firstDays = BlockScheduler.reflow(block, vacations: trip(11, 2, 11, 5))
        #expect(firstDays.start == Day(year: 2026, month: 11, day: 6) && firstDays.end == Day(year: 2026, month: 12, day: 20))
        #expect(firstDays.deloadRange == DayRange(Day(year: 2026, month: 12, day: 14), Day(year: 2026, month: 12, day: 20)))
    }

    @Test func lifeModeEffects() {
        let vacation = LifeModePeriod(kind: .vacation, start: start, end: start.adding(days: 6), createdBy: .liftTrack)
        let during = LifeModes.effects(on: start.adding(days: 2), periods: [vacation])
        #expect(!during.trainingExpected && during.disciplineExempt)
        let after = LifeModes.effects(on: start.adding(days: 9), periods: [vacation])
        #expect(after.reentry && after.trainingExpected && !after.disciplineExempt)

        let crunch = LifeModePeriod(
            kind: .crunch(CrunchDials(minutesAvailable: 20, equipment: .hotelGym)), start: start,
            end: start.adding(days: 10), createdBy: .macroTrack)
        let c = LifeModes.effects(on: start.adding(days: 1), periods: [crunch])
        #expect(c.minimumEffectiveDose && c.maxMinutes == 20 && c.equipment == .hotelGym && !c.disciplineExempt && c.lifeStress > 0)

        let cold = LifeModePeriod(kind: .illness(.aboveNeck), start: start, createdBy: .liftTrack)
        let i = LifeModes.effects(on: start.adding(days: 3), periods: [cold])
        #expect(i.lightOnly && i.trainingExpected && i.disciplineExempt)
        let flu = LifeModePeriod(kind: .illness(.systemic), start: start, createdBy: .liftTrack)
        #expect(!LifeModes.effects(on: start, periods: [flu]).trainingExpected)
    }

    @Test func injuryFiltersAndRamps() {
        let injury = Injury(parts: [InjuredPart(.shoulder, side: .right)], severity: .moderate)
        #expect(injury.excludes(TestExercise.bench))
        #expect(injury.excludes(TestExercise.chestPress))
        #expect(!injury.excludes(TestExercise.legExtension))
        var allowed = injury
        allowed.allowed = [TestExercise.chestPress.id]
        #expect(!allowed.excludes(TestExercise.chestPress))
        #expect(!Injury(parts: [InjuredPart(.shoulder)], severity: .mild).excludes(TestExercise.chestPress))

        let period = LifeModePeriod(kind: .injury(injury), start: start, end: start.adding(days: 20), createdBy: .liftTrack)
        #expect(LifeModes.effects(on: start.adding(days: 5), periods: [period]).excludes(TestExercise.bench))
        let ramp = LifeModes.effects(on: start.adding(days: 25), periods: [period])
        #expect(!ramp.excludes(TestExercise.bench))
        let factor = ramp.loadFactor(for: TestExercise.bench)
        #expect(factor > 0.6 && factor < 1)
        #expect(ramp.loadFactor(for: TestExercise.legExtension) == 1)
    }

    @Test func overridesToggleBetweenAllowedAndSetAside() {
        var injury = Injury(parts: [InjuredPart(.shoulder, side: .right)], severity: .moderate)
        let press = TestExercise.chestPress
        // Set aside by the filter: a tap allows it, the next sets it aside by hand.
        injury.toggleOverride(for: press)
        #expect(!injury.excludes(press) && injury.allowed == [press.id] && injury.removed.isEmpty)
        injury.toggleOverride(for: press)
        #expect(injury.excludes(press) && injury.allowed.isEmpty && injury.removed == [press.id])
        // Allowed by the filter: set aside, allowed, set aside again.
        let extensions = TestExercise.legExtension
        injury.toggleOverride(for: extensions.id, currentlyExcluded: injury.excludes(extensions))
        #expect(injury.excludes(extensions) && injury.removed == [press.id, extensions.id])
        injury.toggleOverride(for: extensions.id, currentlyExcluded: injury.excludes(extensions))
        #expect(!injury.excludes(extensions) && injury.allowed == [extensions.id] && injury.removed == [press.id])
        injury.toggleOverride(for: extensions.id, currentlyExcluded: injury.excludes(extensions))
        #expect(injury.excludes(extensions) && injury.allowed.isEmpty && injury.removed == [press.id, extensions.id])
        // However many taps, each exercise is in one list, once.
        for _ in 0..<5 { injury.toggleOverride(for: press) }
        let all = injury.allowed + injury.removed
        #expect(all.count == Set(all).count && all.count == 2)
        // Lists that have it twice, or in both, come out with it in one.
        injury.allowed = [press.id, press.id]
        injury.removed.append(press.id)
        injury.toggleOverride(for: press.id, currentlyExcluded: false)
        #expect(injury.allowed.isEmpty && injury.removed == [extensions.id, press.id])
    }
}

@Suite("Discipline")
struct DisciplineTests {
    let today = Day(year: 2026, month: 5, day: 31)

    @Test func oneMissInFourWeeksIsInTheZone() {
        let window = Discipline.window(ending: today)
        var items = (0..<12).map { i in AdherenceItem(day: window.start.adding(days: i * 2), kind: .session, label: "Session", done: true) }
        items[3].done = false
        let score = Discipline.score(items, exempt: [], window: window)
        #expect(abs((score.rate ?? 0) - 11.0 / 12.0) < 0.001)
        #expect(score.band == .above)
        #expect(score.credit == 1)
        items[5].done = false
        items[7].done = false
        let lower = Discipline.score(items, exempt: [], window: window)
        #expect(lower.band == .below)
        #expect((lower.credit ?? 1) < 1)
    }

    /// Every day done is worth what nine in ten are, and says to rest rather than to go on.
    @Test func pastTheZoneTheresNoExtraCredit() {
        let window = Discipline.window(ending: today)
        let all = window.days.map { AdherenceItem(day: $0, kind: .mealLog, label: "Targets", done: true) }
        let score = Discipline.score(all, exempt: [], window: window)
        #expect(score.rate == 1 && score.credit == 1 && score.band?.label == "In the zone")
        #expect(score.note == "Steady. There's no extra credit past 90%; rest when the plan says rest.")
    }

    @Test func exemptAndUnknownDaysDontCount() {
        let window = Discipline.window(ending: today)
        let items = [
            AdherenceItem(day: window.start, kind: .session, label: "S", done: false),
            AdherenceItem(day: window.start.adding(days: 1), kind: .mealLog, label: "M", done: nil),
            AdherenceItem(day: window.start.adding(days: 2), kind: .session, label: "S", done: true),
        ]
        let score = Discipline.score(items, exempt: [window.start], window: window)
        #expect(score.planned == 1 && score.completed == 1 && score.unknown == 1 && score.exemptDays == 1)
        #expect(score.rate == 1)
    }
}

@Suite("Fatigue Budget")
struct FatigueTests {
    let today = Day(year: 2026, month: 6, day: 30)

    func steadyEvents(days: Int = 28, systemic: Double = 4) -> [FatigueEvent] {
        stride(from: 0, to: days, by: 2).map { FatigueEvent(day: today.adding(days: -$0), load: FatigueLoad(systemic: systemic)) }
    }

    @Test func steadyTrainingIsProductive() {
        let assessment = FatigueBudget.assess(events: steadyEvents(), recovery: [], lifeStress: [:], performanceTrend: 0.01, today: today)
        #expect(assessment.status == .productive || assessment.status == .fresh)
        #expect(assessment.action == .none)
    }

    @Test func beatUpAndStalledReducesSystemicCost() {
        var events = steadyEvents()
        for i in events.indices where events[i].day > today.adding(days: -14) {
            events[i].feedback = SessionFeedback(soreness: 3, jointPain: [], energy: 2)
        }
        let recovery = (0..<7).map { RecoveryDay(day: today.adding(days: -$0), sleepHours: 7.5) }
        let assessment = FatigueBudget.assess(events: events, recovery: recovery, lifeStress: [:], performanceTrend: 0, today: today)
        #expect(assessment.status == .strained)
        #expect(assessment.action == .reduceSystemic)
    }

    @Test func stackedSignalsCallForAnEarlyDeload() {
        var events = steadyEvents()
        for i in events.indices where events[i].day > today.adding(days: -14) {
            events[i].feedback = SessionFeedback(soreness: 3, jointPain: [.knee], energy: 1)
        }
        let recovery = (0..<35).map { i in
            RecoveryDay(day: today.adding(days: -i), sleepHours: i < 7 ? 5.2 : 7.5, hrv: i < 7 ? 35 : 55, restingHeartRate: i < 7 ? 64 : 56)
        }
        let assessment = FatigueBudget.assess(events: events, recovery: recovery, lifeStress: [:], performanceTrend: -0.02, today: today)
        #expect(assessment.status == .overreached)
        #expect(assessment.action == .deloadEarly)
        #expect(assessment.budgetFactor < 1)
    }

    /// A sum of doubles turns on its order in the last bit, and the lifts come out of a dictionary: at a limit, an early deload would too.
    @Test func theTrendIsTheSameInAnyOrderOfLifts() {
        let series = [0.31, -0.72, 1.13, -1.94, 2.35, 0.96, -3.17].map { gain in
            (0..<4).map { week in (day: today.adding(days: 7 * (week - 3)), e1rm: 100 + gain * Double(week)) }
        }
        let trend = FatigueBudget.performanceTrend(series, today: today)
        for turn in 1..<series.count {
            let turned = Array(series[turn...] + series[..<turn])
            #expect(FatigueBudget.performanceTrend(turned, today: today) == trend, "from the \(turn)th")
            #expect(FatigueBudget.performanceTrend(turned.reversed(), today: today) == trend, "back from the \(turn)th")
        }
    }

    @Test func aLoadsRegionsAddUpInTheirOwnOrder() {
        for n in 1...40 {
            let loads = (1...4).map { Double((n * 37 + $0 * 61) % 211) / 7 }
            // Room for more puts a dictionary's keys in another order.
            var local = [Muscle.Region: Double](minimumCapacity: n * 8)
            for (region, load) in zip(Muscle.Region.allCases, loads).reversed() { local[region] = load }
            #expect(FatigueLoad(local: local).totalLocal == loads.reduce(0, +))
        }
        #expect(FatigueLoad(local: [.legs: 2.5]).totalLocal == 2.5 && FatigueLoad.zero.totalLocal == 0)
    }

    @Test func failureSetsCostMoreOnDeadlifts() {
        let normal = FatigueBudget.cost(
            of: LoggedSet(exerciseID: "d", kind: .working, loadKg: 150, reps: 5, rating: .orange), exercise: TestExercise.deadlift)
        let failed = FatigueBudget.cost(of: LoggedSet(exerciseID: "d", kind: .repOut, loadKg: 150, reps: 8), exercise: TestExercise.deadlift)
        #expect(failed.systemic > normal.systemic * 1.8)
    }

    @Test func outsideTrainingSpendsTheSameBudget() {
        let phase = NutritionPhase.assumedMaintenance.effects
        let none = FatigueBudget.weeklySystemicBudget(experience: .intermediate, daysPerWeek: 4, phase: phase, assessment: nil, outside: .zero)
        let bjj = ActivityLog(type: .bjj, start: Date(), minutes: 90, martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 6))
        let withBJJ = FatigueBudget.weeklySystemicBudget(
            experience: .intermediate, daysPerWeek: 4, phase: phase, assessment: nil,
            outside: bjj.fatigue + bjj.fatigue)
        #expect(withBJJ < none)
        #expect(withBJJ >= none * 0.45)
        let cut = FatigueBudget.weeklySystemicBudget(
            experience: .intermediate, daysPerWeek: 4,
            phase: NutritionPhase(kind: .cut, source: .selfReported).effects, assessment: nil, outside: .zero)
        #expect(cut < none)
    }

    /// No control sets an effort under 1, but a damaged backup can hold one, and its load was no number: nor was any day's after it.
    @Test func anEffortUnderNoneTiresNobody() {
        var log = ActivityLog(type: .running, start: Date(timeIntervalSince1970: 0), minutes: 60, intensity: 1)
        let loads = (0...10).map { effort in
            log.intensity = effort
            return log.fatigue.systemic
        }
        #expect(loads == loads.sorted() && loads[0] == 0 && loads[1] > 0)
        log.intensity = 0
        let none = log.fatigue
        for effort in [-1, -2_000_000_000, .min] {
            log.intensity = effort
            #expect(log.fatigue == none, "\(effort)")
        }
    }
}

@Suite("Agility, physique, endurance")
struct StatsTests {
    /// Save stays off on an empty entry: the day alone isn't a measurement.
    @Test("measurements are empty until a field is filled")
    func emptyMeasurements() {
        let day = Day(year: 2026, month: 1, day: 1)
        #expect(BodyMeasurements(day: day).isEmpty)
        #expect(!BodyMeasurements(day: day, waistCm: 84).isEmpty)
    }

    @Test func weakestMobilityTestBecomesTheLimiter() {
        let day = Day(year: 2026, month: 1, day: 1)
        let analysis = Agility.analyse(
            [
                MobilityResult(test: .kneeToWall, day: day, value: 11),
                MobilityResult(test: .hip9090, day: day, value: 1),
                MobilityResult(test: .sitAndReach, day: day, value: 2),
            ], today: day)
        #expect(analysis.limiter == .hips)
        #expect(analysis.limiterTest == .hip9090)
        let painful = Agility.analyse([MobilityResult(test: .overheadReach, day: day, value: 1, painful: true)], today: day)
        #expect(painful.seePhysio == [.overheadReach])
    }

    @Test func aTieGoesToTheFirstTestEveryTime() {
        let day = Day(year: 2026, month: 1, day: 1)
        // "Mostly clean" twice and a 40-second squat hold all score exactly two thirds.
        let results = [
            MobilityResult(test: .overheadReach, day: day, value: 2),
            MobilityResult(test: .deepSquatHold, day: day, value: 40),
            MobilityResult(test: .hip9090, day: day, value: 2),
            MobilityResult(test: .kneeToWall, day: day, value: 12),
        ]
        // Every order, each a fresh dictionary with its own iteration order: a pick that followed the
        // dictionary would land on another test in some of them.
        func permutations(_ list: [MobilityResult]) -> [[MobilityResult]] {
            list.count <= 1
                ? [list]
                : list.indices.flatMap { i in
                    var rest = list
                    let first = rest.remove(at: i)
                    return permutations(rest).map { [first] + $0 }
                }
        }
        for order in permutations(results) {
            let analysis = Agility.analyse(order, today: day)
            #expect(analysis.limiter == .hips)
            #expect(analysis.limiterTest == .hip9090)
        }
    }

    @Test func ffmiUsesTheCurrentWeightOverOneTypedLongAgo() {
        // 90 kg typed at onboarding, then tape only; Health says 80 kg now.
        let onboarding = BodyMeasurements(day: Day(year: 2026, month: 1, day: 1), weightKg: 90, neckCm: 39, waistCm: 88)
        let lately = BodyMeasurements(day: Day(year: 2026, month: 9, day: 1), neckCm: 39, waistCm: 84)
        let analysis = Physique.analyse([lately, onboarding], sex: .male, heightCm: 180, weightKg: 80)
        let bodyFat = Physique.tapeBodyFat(lately, sex: .male, heightCm: 180)!
        #expect(analysis.latest?.weightKg == 80)
        #expect(analysis.bodyFatSource == .tape && analysis.bodyFatPercent == bodyFat)
        #expect(analysis.ffmi == Physique.ffmi(weightKg: 80, bodyFatPercent: bodyFat, heightCm: 180)?.ffmi)
        #expect(analysis.direction.normalizedFFMI == analysis.normalizedFFMI)
        // With no current weight, the typed one still counts.
        #expect(Physique.analyse([lately, onboarding], sex: .male, heightCm: 180).latest?.weightKg == 90)
    }

    @Test func physiqueGapsSpeakInProportions() {
        let day = Day(year: 2026, month: 1, day: 1)
        let analysis = Physique.analyse(
            [BodyMeasurements(day: day, neckCm: 39, shouldersCm: 112, waistCm: 86, armCm: 36)],
            sex: .male, heightCm: 180)
        #expect(analysis.gaps.first?.region == .shoulders)
        #expect(analysis.bodyFatEstimated)
        #expect((analysis.bodyFatPercent ?? 0) > 10 && (analysis.bodyFatPercent ?? 100) < 25)
        #expect(analysis.gaps.allSatisfy { !$0.finding.lowercased().contains("fat") })
    }

    @Test func tapeBodyFatUsesEachSexsSites() {
        let day = Day(year: 2026, month: 1, day: 1)
        let m = BodyMeasurements(day: day, neckCm: 33, waistCm: 84, naturalWaistCm: 72, glutesCm: 100)
        #expect(
            Physique.tapeBodyFat(m, sex: .female, heightCm: 165)
                == Physique.navyBodyFat(sex: .female, heightCm: 165, neckCm: 33, waistCm: 72, hipsCm: 100))
        #expect(
            Physique.tapeBodyFat(m, sex: .male, heightCm: 180)
                == Physique.navyBodyFat(sex: .male, heightCm: 180, neckCm: 33, waistCm: 84, hipsCm: nil))
        // Women's estimate needs the glutes; men's doesn't.
        #expect(Physique.tapeBodyFat(BodyMeasurements(day: day, neckCm: 33, waistCm: 84), sex: .female, heightCm: 165) == nil)
    }

    @Test func ffmiComesFromTheBestBodyFatReading() {
        let m = BodyMeasurements(day: Day(year: 2026, month: 1, day: 1), weightKg: 80, bodyFatPercent: 15, neckCm: 39, waistCm: 84)
        // 80 kg at 15% and 1.80 m: 68 kg lean, an FFMI of 20.99, already at the reference height.
        let entered = Physique.analyse([m], sex: .male, heightCm: 180)
        #expect(entered.bodyFatSource == .entered)
        #expect(abs((entered.ffmi ?? 0) - 20.99) < 0.01)
        #expect(abs((entered.normalizedFFMI ?? 0) - (entered.ffmi ?? 1)) < 0.001)
        #expect(entered.ffmiBand == .lotsOfRoom)
        // A recent Health reading beats a typed one: 72 kg lean is 22.2.
        let health = Physique.analyse([m], sex: .male, heightCm: 180, measuredBodyFat: 10)
        #expect(health.bodyFatSource == .health && health.bodyFatPercent == 10)
        #expect(health.ffmiBand == .someRoom)
        var untyped = m
        untyped.bodyFatPercent = nil
        #expect(Physique.analyse([untyped], sex: .male, heightCm: 180).bodyFatSource == .tape)
        // Shorter people are adjusted up to the reference height.
        let short = Physique.analyse([m], sex: .male, heightCm: 170)
        #expect((short.normalizedFFMI ?? 0) > (short.ffmi ?? 0))
    }

    @Test func limbSizesUseTheBiggerSide() {
        let day = Day(year: 2026, month: 1, day: 1)
        let m = BodyMeasurements(day: day, armCm: 30, armLeftCm: 35, armRightCm: 37)
        #expect(m.size(.arm) == 37)
        #expect(BodyMeasurements(day: day, armCm: 30).size(.arm) == 30)
        #expect(m.sides(.thigh) == nil)
    }

    @Test func aWaistDrivenRatioAsksForFatLossNotVolume() {
        let day = Day(year: 2026, month: 1, day: 1)
        // Shoulders 124 over a waist of 88 is 1.41; at a lean 82.8 cm waist it's about 1.48, on target.
        let soft = Physique.analyse([BodyMeasurements(day: day, neckCm: 39, shouldersCm: 124, waistCm: 88)], sex: .male, heightCm: 180)
        let reading = soft.proportions.first { $0.rule == .shoulderToWaist }
        #expect(reading?.flagged == true && reading?.cause == .fat)
        #expect(soft.gaps.isEmpty)
        #expect(soft.direction.fatLoss > 0 && soft.direction.build == 0)
        // Already lean with the same ratio: training closes it.
        let lean = Physique.analyse([BodyMeasurements(day: day, neckCm: 39, shouldersCm: 112, waistCm: 80)], sex: .male, heightCm: 180)
        #expect(lean.proportions.first { $0.rule == .shoulderToWaist }?.cause == .build)
        #expect(lean.gaps.first?.region == .shoulders)
        #expect(lean.direction.build > 0 && lean.direction.buildRegions == [.shoulders] && lean.direction.fatLoss == 0)
    }

    @Test func nothingAsksForFatLossAtTheFloor() {
        let day = Day(year: 2026, month: 1, day: 1)
        // The waist-driven body from above, but measured at 9% body fat: the waist isn't fat.
        let m = BodyMeasurements(day: day, bodyFatPercent: 9, neckCm: 39, shouldersCm: 124, waistCm: 88)
        let analysis = Physique.analyse([m], sex: .male, heightCm: 180)
        #expect(analysis.direction.atLeanFloor)
        #expect(analysis.direction.fatLoss == 0)
        #expect(analysis.proportions.first { $0.rule == .shoulderToWaist }?.cause == .build)
        #expect(Proportions.atLeanFloor(bodyFatPercent: 20, waistToHeight: nil, sex: .female))
        #expect(!Proportions.atLeanFloor(bodyFatPercent: 21, waistToHeight: nil, sex: .female))
        #expect(Proportions.atLeanFloor(bodyFatPercent: nil, waistToHeight: 0.42, sex: .male))
    }

    @Test func hourglassTellsWaistFromGlutes() {
        let day = Day(year: 2026, month: 1, day: 1)
        // Waist 76 over glutes 98 is 0.78; at a lean waist the glutes shrink half as fast and it's about 0.75.
        let soft = Physique.analyse(
            [BodyMeasurements(day: day, shouldersCm: 100, waistCm: 82, naturalWaistCm: 76, glutesCm: 98)],
            sex: .female, heightCm: 165)
        #expect(soft.targets == .hourglass)
        #expect(soft.proportions.first { $0.rule == .waistToGlutes }?.cause == .fat)
        // Lean, with the glutes behind: build them.
        let lean = Physique.analyse(
            [BodyMeasurements(day: day, shouldersCm: 94, waistCm: 74, naturalWaistCm: 70, glutesCm: 88)],
            sex: .female, heightCm: 165)
        #expect(lean.proportions.first { $0.rule == .waistToGlutes }?.cause == .build)
        #expect(lean.gaps.contains { $0.region == .glutes })
    }

    @Test func eachTargetSetChecksItsOwnRules() {
        #expect(ProportionTargets.standard(for: .male) == .vTaper)
        #expect(ProportionTargets.standard(for: .female) == .hourglass)
        #expect(ProportionTargets.standard(for: .unspecified) == .leannessOnly)
        #expect(ProportionTargets.vTaper.rules(sex: .male).contains(.chestToWaist))
        #expect(!ProportionTargets.vTaper.rules(sex: .female).contains(.chestToWaist))
        #expect(ProportionTargets.leannessOnly.rules(sex: .male) == [.thighToCalf])
        #expect(ProportionTargets.off.rules(sex: .female).isEmpty)
        let m = BodyMeasurements(day: Day(year: 2026, month: 1, day: 1), neckCm: 39, shouldersCm: 112, waistCm: 80)
        #expect(Physique.analyse([m], sex: .male, heightCm: 180, targets: .off).gaps.isEmpty)
        // A health ratio only ever asks for fat loss.
        let wide = Physique.analyse(
            [BodyMeasurements(day: Day(year: 2026, month: 1, day: 1), waistCm: 100, glutesCm: 105)],
            sex: .male, heightCm: 180)
        let health = wide.proportions.first { $0.rule == .waistToHips }
        #expect(health?.cause == .fat && health?.region == nil)
    }

    @Test func aSideCountsAsLaggingOnlyWhenItLasts() {
        let start = Day(year: 2026, month: 1, day: 1)
        func check(_ offset: Int, _ left: Double, _ right: Double) -> BodyMeasurements {
            BodyMeasurements(day: start.adding(days: offset), armLeftCm: left, armRightCm: right)
        }
        // One reading apart is noise, and so are two within a fortnight.
        #expect(Physique.asymmetries([check(0, 35, 37)]).isEmpty)
        #expect(Physique.asymmetries([check(0, 35, 37), check(7, 35.1, 37)]).isEmpty)
        // Apart at two check-ins two weeks apart: the left arm lags.
        let lagging = Physique.asymmetries([check(0, 35, 37), check(14, 35.2, 37.1)])
        #expect(lagging.first?.limb == .arm && lagging.first?.smaller == .left)
        #expect(lagging.first.map { $0.magnitude > 0 && $0.magnitude < 1 } == true)
        // Once flagged it holds while the sides are more than a centimetre apart, and clears inside one.
        #expect(Physique.asymmetries([check(0, 35, 37), check(14, 35.2, 37.1), check(28, 35.9, 37.1)]).count == 1)
        #expect(Physique.asymmetries([check(0, 35, 37), check(14, 35.2, 37.1), check(42, 36.6, 37.1)]).isEmpty)
        // A centimetre either way is normal.
        #expect(Physique.asymmetries([check(0, 36, 37), check(14, 36, 37)]).isEmpty)
        // Readings with no side never count.
        #expect(Physique.asymmetries([BodyMeasurements(day: start, armCm: 35), BodyMeasurements(day: start.adding(days: 20), armCm: 35)]).isEmpty)
    }

    /// Where each kind of lift may rest, and what heart rate may end early.
    @Test func restsStayInTheirRoleRange() {
        #expect(RestRole.deadlift.range(start: 180) == 120...240)
        #expect(RestRole.heavyCompound.range(start: 120) == 90...180)
        #expect(RestRole.compound.range(start: 120) == 75...180)
        // Isolation work never goes past the rest it starts at.
        #expect(RestRole.accessory.range(start: 75) == 45...75)
        let heavy = Rest.plan(role: .heavyCompound, reps: 5, seconds: 120, hrGuidance: true)
        #expect(heavy == RestPlan(target: 120, minimum: 90, heartRateGuided: false))
        // A rest outside the range is held at its end; the deadlift keeps two minutes at least.
        #expect(Rest.plan(role: .heavyCompound, reps: 5, seconds: 240, hrGuidance: true).target == 180)
        #expect(Rest.plan(role: .deadlift, reps: 5, seconds: 90, hrGuidance: true) == RestPlan(target: 120, minimum: 120, heartRateGuided: false))
        let press = Rest.plan(role: .compound, reps: 10, seconds: 120, hrGuidance: true)
        #expect(press == RestPlan(target: 120, minimum: 75, heartRateGuided: true))
        #expect(!Rest.plan(role: .compound, reps: 6, seconds: 120, hrGuidance: true).heartRateGuided)
        let accessory = Rest.plan(role: .accessory, reps: 12, seconds: 75, hrGuidance: true)
        #expect(accessory == RestPlan(target: 75, minimum: 45, heartRateGuided: true))
        let zones = HeartRateZones(resting: 60, maximum: 190)
        #expect(!Rest.recovered(heartRate: 100, preSet: 95, zones: zones, elapsed: 30, plan: accessory))
        #expect(Rest.recovered(heartRate: 105, preSet: 95, zones: zones, elapsed: 50, plan: accessory))
        #expect(!Rest.recovered(heartRate: 150, preSet: 95, zones: zones, elapsed: 80, plan: accessory))
    }

    @Test func heartRateRecoveryDrop() {
        let end = Date()
        let samples: [(date: Date, bpm: Double)] = [(end, 150), (end.addingTimeInterval(30), 130), (end.addingTimeInterval(60), 112)]
        let result = HeartRateRecovery.drop(samples: samples, setEnd: end)
        #expect(result?.peak == 150 && result?.drop == 38)
    }

    @Test func benchmarkImprovementDirection() {
        #expect(EnduranceBenchmark.row2k.improvement(from: 480, to: 470) > 0)
        #expect(EnduranceBenchmark.bike12min.improvement(from: 6000, to: 6200) > 0)
    }
}

@Suite("Quests and trends")
struct QuestAndTrendTests {
    @Test func questsAreCappedAndSpread() {
        let day = Day(year: 2026, month: 1, day: 1)
        let quests = [
            Quest(id: "a", title: "A", stat: .agility, source: .liftTrack, day: day, priority: 5),
            Quest(id: "b", title: "B", stat: .agility, source: .liftTrack, day: day, priority: 4),
            Quest(id: "c", title: "C", stat: .endurance, source: .liftTrack, day: day, priority: 3),
            Quest(id: "d", title: "D", stat: .vitality, source: .macroTrack, day: day, priority: 2),
            Quest(id: "e", title: "E", stat: .strength, source: .liftTrack, day: day, priority: 1),
        ]
        #expect(Quests.forDay(day, from: quests).map(\.id) == ["a", "c", "d"])
    }

    @Test func heartRateRecoveryTrendsPerWeek() {
        let start = Day(year: 2026, month: 1, day: 1)
        let improving = (0..<4).map { (day: start.adding(days: $0 * 7), drop: 20 + 2 * Double($0)) }
        #expect(abs((HeartRateRecovery.trend(improving) ?? 0) - 2) < 1e-9)
        #expect(HeartRateRecovery.trend(Array(improving.prefix(3))) == nil)
        #expect(HeartRateRecovery.trend((0..<4).map { (day: start, drop: 20 + Double($0)) }) == nil)
    }
}
