import SystemCore
import Testing

@testable import LiftEngine

/// What Body decides before any words.
@Suite("Body's facts")
struct BodyFactsTests {
    /// A Wednesday.
    let today = Day(year: 2026, month: 12, day: 16)

    private func ago(_ days: Int) -> Day { today.adding(days: -days) }

    /// A waist each so many days ago.
    private func waists(_ readings: [(ago: Int, cm: Double)]) -> [BodyMeasurements] {
        readings.map { BodyMeasurements(day: ago($0.ago), waistCm: $0.cm) }
    }

    // MARK: When

    @Test func theLastCheckInIsNamedByHowLongAgo() {
        func last(_ days: Int...) -> BodyFacts.LastCheckIn? {
            BodyFacts.lastCheckIn(days.map { BodyMeasurements(day: ago($0), waistCm: 85) }, today: today)
        }
        #expect(last() == nil)
        #expect(last(0) == .today)
        #expect(last(1) == .thisWeek(ago(1)))
        #expect(last(6) == .thisWeek(ago(6)))
        #expect(last(7) == .earlier(ago(7)), "a week ago has today's weekday")
        #expect(last(3, 20, 9) == .thisWeek(ago(3)), "the latest, in whatever order")
    }

    @Test func aTapeSixDaysOldCountsThisWeek() {
        #expect(BodyFacts.measuredThisWeek(waists([(30, 86), (6, 85)]), today: today) == ago(6))
        #expect(BodyFacts.measuredThisWeek(waists([(7, 85)]), today: today) == ago(7))
        #expect(BodyFacts.measuredThisWeek(waists([(0, 85)]), today: today) == today)
    }

    @Test func oneEightDaysOldDoesNot() {
        #expect(BodyFacts.measuredThisWeek(waists([(8, 85)]), today: today) == nil)
        #expect(BodyFacts.measuredThisWeek([], today: today) == nil)
    }

    // MARK: The tape

    @Test func theTapeShowsChangeSinceTheFirst() {
        // Out of order, and the last check-in took the waist alone: each size is its own last reading.
        let measurements = [
            BodyMeasurements(day: ago(2), waistCm: 84),
            BodyMeasurements(day: ago(40), chestCm: 104, waistCm: 86.5, hipsCm: 94),
            BodyMeasurements(day: ago(20), chestCm: 104.5, waistCm: 85.5),
        ]
        #expect(
            BodyFacts.latestTape(measurements) == [
                BodyFacts.TapeReading(field: .chest, cm: 104.5, changeCm: 0.5),
                BodyFacts.TapeReading(field: .waist, cm: 84, changeCm: -2.5),
                BodyFacts.TapeReading(field: .hips, cm: 94, changeCm: nil),
            ], "in the row's order; one reading has nothing to change from, and one never taken is left out")
        #expect(BodyFacts.latestTape([]).isEmpty)
        #expect(BodyFacts.latestTape([BodyMeasurements(day: today, weightKg: 82)]).isEmpty)
    }

    @Test func anArmReadsFromItsSides() {
        let measurements = [
            BodyMeasurements(day: ago(20), armCm: 35, thighLeftCm: 58), BodyMeasurements(day: today, armLeftCm: 35.6, armRightCm: 37.5),
        ]
        #expect(
            BodyFacts.latestTape(measurements) == [
                BodyFacts.TapeReading(field: .arm, cm: 37.5, changeCm: 2.5), BodyFacts.TapeReading(field: .thigh, cm: 58, changeCm: nil),
            ], "the bigger side, from a first reading with no side")
    }

    // MARK: Waist to height

    @Test func underHalfTheHeightIsHealthy() throws {
        func reading(_ waistCm: Double) throws -> BodyFacts.WaistToHeight {
            try #require(
                BodyFacts.waistToHeight(Physique.analyse([BodyMeasurements(day: today, waistCm: waistCm)], sex: .male, heightCm: 200)))
        }
        #expect(try reading(90) == BodyFacts.WaistToHeight(ratio: 0.45, healthy: true, fraction: (0.45 - 0.4) / 0.2))
        #expect(try !reading(100).healthy && abs(reading(100).fraction - 0.5) < 1e-9, "half isn't under half")
        #expect(try reading(99).healthy)
        // The ruler's ends hold it. Under 0.40 still reads as healthy, as it does on iOS.
        #expect(try reading(70) == BodyFacts.WaistToHeight(ratio: 0.35, healthy: true, fraction: 0))
        #expect(try reading(130) == BodyFacts.WaistToHeight(ratio: 0.65, healthy: false, fraction: 1))
        #expect(BodyFacts.waistToHeight(Physique.analyse([], sex: .male, heightCm: 200)) == nil)
    }

    // MARK: The waist over the weeks

    @Test func twoPointsMakeATrendOneDoesNot() throws {
        #expect(BodyFacts.waistTrend([], unit: .cm) == nil)
        #expect(BodyFacts.waistTrend(waists([(20, 86)]), unit: .cm) == nil)
        let chest = BodyMeasurements(day: ago(5), chestCm: 104)
        #expect(BodyFacts.waistTrend(waists([(20, 86)]) + [chest], unit: .cm) == nil, "a check-in without a waist isn't a point")

        let trend = try #require(BodyFacts.waistTrend(waists([(0, 82.5), (84, 86), (42, 84)]) + [chest], unit: .cm))
        #expect(trend.points == [(84, 86), (42, 84), (0, 82.5)].map { BodyFacts.WaistPoint(day: ago($0.0), value: $0.1) }, "oldest first")
        #expect(trend.weeks == 12 && trend.change == -3.5 && trend.perWeek == 3.5 / 12, "a week's is never negative")

        let inches = try #require(BodyFacts.waistTrend(waists([(14, 25.4 * 3), (0, 25.4 * 3.5)]), unit: .inch))
        #expect(inches.points.map { ($0.value * 1000).rounded() } == [30_000, 35_000])
        #expect(abs(inches.change - 5) < 1e-9 && abs(inches.perWeek - 2.5) < 1e-9)
    }

    @Test func weeksRoundAndAreAtLeastOne() {
        func weeks(_ days: Int) -> Int? { BodyFacts.waistTrend(waists([(days, 86), (0, 85)]), unit: .cm)?.weeks }
        #expect([0, 1, 3, 7, 10, 11, 17, 18, 84].map(weeks) == [1, 1, 1, 1, 1, 2, 2, 3, 12])
    }

    /// A waist's scale, with what's true of every one checked: two to four marks, lowest first, every point between
    /// the first and the last (to a rounding error), and for a waist someone could have, 50 cm and up, never one from zero.
    private func marks(_ values: Double..., unit: LengthUnit = .cm) throws -> [Double] {
        let trend = try #require(BodyFacts.waistTrend(waists(values.enumerated().map { (100 - $0, $1) }), unit: unit))
        let scale = "\(values) \(unit): \(trend.marks)"
        #expect((2...4).contains(trend.marks.count) && trend.marks == trend.marks.sorted(), "\(scale)")
        #expect(trend.domain == (trend.marks.first ?? 0)...(trend.marks.last ?? 0), "\(scale)")
        #expect(trend.points.allSatisfy { ((trend.domain.lowerBound - 1e-6)...(trend.domain.upperBound + 1e-6)).contains($0.value) }, "\(scale)")
        if values.allSatisfy({ $0 >= 50 }) { #expect(trend.domain.lowerBound > 0, "\(scale)") }
        return trend.marks
    }

    @Test func theScaleHoldsTheLine() throws {
        #expect(try marks(86, 85) == [85, 85.5, 86])
        #expect(try marks(86, 84.2, 82.5) == [82, 84, 86])
        #expect(try marks(110, 104, 85.5) == [80, 90, 100, 110])
        // A waist that hasn't moved still has a scale.
        #expect(try marks(86, 86) == [85.5, 86, 86.5])
        #expect(try marks(86.2, 86.2) == [86, 86.5])
        // Every waist a tape gives, in both units, and the most and least a check-in keeps.
        for tenths in stride(from: 500, through: 1500, by: 37) {
            for change in [0, 1, 4, 9, 23, 58, 140, 333] {
                _ = try marks(Double(tenths) / 10, Double(tenths - change) / 10)
                _ = try marks(Double(tenths) / 10, Double(tenths - change) / 10, unit: .inch)
            }
        }
        _ = try marks(1.8, 1000)
    }

    /// 26 in is kept as 66.04 cm, which comes back as 26.000000000000004: that's 26, not a hair past the mark.
    @Test func inchesKeptAsCentimetresStillSitOnTheirMark() throws {
        func inches(_ first: Double, _ last: Double) throws -> [Double] {
            try marks(LengthUnit.inch.toCentimetres(first), LengthUnit.inch.toCentimetres(last), unit: .inch)
        }
        #expect(try inches(26, 26) == [25.5, 26, 26.5])
        for half in 40...120 {
            let waist = Double(half) / 2
            #expect(try inches(waist, waist) == [waist - 0.5, waist, waist + 0.5], "flat at \(waist) in")
        }
        // 31 comes back a hair under itself: no mark is spent below it.
        #expect(try inches(32.5, 31) == [31, 31.5, 32, 32.5])
        #expect(try inches(26, 24.5) == [24.5, 25, 25.5, 26])
    }

    @Test func onlyASlipOfTheTapeStartsTheScaleAtZero() throws {
        #expect(try marks(86, 1.8) == [0, 50, 100])
        #expect(try marks(101, 49) == [0, 50, 100, 150])
        // The highest has to be over twice the lowest.
        for lowest in 1...150 {
            for highest in lowest...(2 * lowest) {
                let first = try #require(try marks(Double(lowest), Double(highest)).first)
                #expect(first > 0, "\(lowest) to \(highest)")
            }
        }
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity]) func aWaistThatIsNoNumberIsNotAPoint(waist: Double) throws {
        #expect(BodyFacts.waistTrend(waists([(20, 86), (0, waist)]), unit: .cm) == nil)
        #expect(BodyFacts.waistTrend(waists([(20, waist), (0, 86)]), unit: .inch) == nil)
        let trend = try #require(BodyFacts.waistTrend(waists([(20, 86), (10, waist), (0, 85)]), unit: .cm))
        #expect(trend.points.map(\.value) == [86, 85] && trend.marks == [85, 85.5, 86])
    }

    // MARK: Proportions

    /// SystemCore makes the readings: one of its own, made to say what a test asks about.
    private func caption(
        _ rule: ProportionRule, _ cause: ProportionReading.Cause?, _ magnitude: Double, sex: BiologicalSex = .male
    ) throws -> BodyFacts.RatioCaption {
        let measured = Physique.analyse([BodyMeasurements(day: today, shouldersCm: 120, waistCm: 80, glutesCm: 100)], sex: sex, heightCm: 180)
        var reading = try #require(measured.proportions.first)
        (reading.rule, reading.cause, reading.magnitude) = (rule, cause, magnitude)
        return BodyFacts.caption(reading, sex: sex)
    }

    @Test func aRatioIsOnTargetOnlyWithNothingLeft() throws {
        #expect(try caption(.waistToGlutes, nil, 0) == .onTarget)
        #expect(try caption(.waistToGlutes, nil, 0.2) == .target("0.72 or under"), "off, but not far enough to act on")
        #expect(try caption(.waistToGlutes, .build, 0) == .target("0.72 or under"))
        #expect(try caption(.waistToGlutes, .build, 0.5) == .target("0.72 or under"))
        #expect(try caption(.waistToGlutes, .fat, 0) == .fatLoss)
        #expect(try caption(.waistToGlutes, .fat, 0.5) == .fatLoss)
    }

    @Test func aTargetIsForTheirSex() throws {
        #expect(try caption(.shoulderToWaist, .build, 1, sex: .male) == .target("1.50 or more"))
        #expect(try caption(.shoulderToWaist, .build, 1, sex: .female) == .target("1.35 or more"))
    }

    @Test func theLaggingSideIsMarked() {
        // The left arm and the right calf behind at both check-ins, the thighs even.
        func tape(_ day: Day) -> BodyMeasurements {
            BodyMeasurements(day: day, armLeftCm: 35, armRightCm: 37, thighLeftCm: 58, thighRightCm: 58.4, calfLeftCm: 38, calfRightCm: 36)
        }
        let apart = Physique.analyse([tape(ago(20)), tape(today)], sex: .male, heightCm: 180)
        #expect(
            BodyFacts.sides(apart) == [
                BodyFacts.Sides(limb: .arm, leftCm: 35, rightCm: 37, laggingLeft: true, laggingRight: false),
                BodyFacts.Sides(limb: .thigh, leftCm: 58, rightCm: 58.4, laggingLeft: false, laggingRight: false),
                BodyFacts.Sides(limb: .calf, leftCm: 38, rightCm: 36, laggingLeft: false, laggingRight: true),
            ])
        // Once isn't lagging, and a limb without both sides isn't there.
        let once = Physique.analyse([BodyMeasurements(day: today, armLeftCm: 35, armRightCm: 37, thighCm: 58)], sex: .male, heightCm: 180)
        #expect(BodyFacts.sides(once) == [BodyFacts.Sides(limb: .arm, leftCm: 35, rightCm: 37, laggingLeft: false, laggingRight: false)])
        #expect(BodyFacts.sides(Physique.analyse([], sex: .male, heightCm: 180)).isEmpty)
    }

    // MARK: Photos

    @Test func photoSizes() {
        func stored(_ width: Int, _ height: Int) -> [Int] {
            let size = PhotoRule.storedSize(width: width, height: height)
            return [size.width, size.height]
        }
        #expect(stored(4000, 3000) == [1400, 1050])
        #expect(stored(3000, 4000) == [1050, 1400])
        #expect(stored(800, 600) == [800, 600])
        #expect(stored(1400, 1400) == [1400, 1400])
        #expect(stored(5000, 1) == [1400, 1])
        // A side no picture has, as a file that can't be read may give.
        #expect(stored(0, 600) == [1, 600])
        #expect(stored(-1, -1) == [1, 1])
        #expect(stored(5000, 0) == [1400, 1])
    }
}
