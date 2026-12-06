import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The finish line a managed cut heads for, and the pace it sets by the distance to it.
@Suite("Finish line and the cut's pace")
struct FinishLineTests {
    let today = Day(year: 2026, month: 12, day: 7)

    func input(
        waist: Double? = nil, bodyFat: Double? = nil, height: Double? = 180, sex: BiologicalSex = .male, finish: Double? = nil,
        waistDay: Day? = nil, checkIns: [CheckIn] = []
    ) -> ManagedInput {
        let profile = SharedProfile(sex: sex, heightCm: height, createdBy: .macroTrack)
        let planner = PlannerInput(
            profile: profile, history: .none, today: today, weightKg: 85, weeklyChange: nil,
            maintenance: MaintenanceEstimate(kcal: 2600, low: 2450, high: 2750, basis: .data, days: 21, formula: 2600),
            waistCm: waist, bodyFatPercent: bodyFat)
        return ManagedInput(planner: planner, checkIns: checkIns, finishWaistCm: finish, waistDay: waistDay ?? today, restingKcal: 1800)
    }

    func rate(_ input: ManagedInput, previous: Double? = nil) -> Double {
        let profile = input.planner.profile
        return ManagedPlan.cutRate(FinishLine.make(input), heightCm: profile.heightCm, sex: profile.sex, previous: previous)
    }

    func checkIn(day: Day, waist: TapeReading?) -> CheckIn {
        CheckIn(day: day, expenditure: 2600, kcal: 2100, protein: 180, carbs: 200, fat: 70, status: .updated, reason: "", waist: waist)
    }

    @Test("The default finish line is 0.46 of height, to half a centimetre")
    func defaultFinish() {
        #expect(FinishLine.defaultWaist(heightCm: 180) == 83)
        #expect(FinishLine.defaultWaist(heightCm: 177) == 81.5)
    }

    @Test("The pace runs from 1% far from the line to 0.5% at it")
    func paceCurve() {
        for (waist, expected) in [(101.0, -0.01), (110, -0.01), (92, -0.0075), (92.5, -0.0075), (83, -0.005), (80, -0.005)] {
            #expect(rate(input(waist: waist)) == expected, "waist \(waist)")
        }
    }

    @Test("Body fat stands in for a missing tape, and with neither the cut runs at 0.5%")
    func paceFallbacks() {
        #expect(rate(input(bodyFat: 24)) == -0.01)
        #expect(rate(input(bodyFat: 19)) == -0.0075)
        #expect(rate(input(bodyFat: 14)) == -0.005)
        let nothing = input()
        #expect(rate(nothing) == -0.005)
        #expect(FinishLine.make(nothing).toGo == nil)
        #expect(FinishLine.make(input(bodyFat: 20, sex: .female)).measure == .bodyFat(percent: 22))
        #expect(FinishLine.make(input(bodyFat: 20, sex: .unspecified)).measure == .bodyFat(percent: 18))
    }

    @Test("A tape over eight weeks old keeps the last rate")
    func staleTape() {
        let old = input(waist: 95, waistDay: today.adding(days: -57))
        #expect(FinishLine.make(old).stale)
        #expect(rate(old, previous: -0.0085) == -0.0085)
        let edge = input(waist: 92, waistDay: today.adding(days: -56))
        #expect(!FinishLine.make(edge).stale)
        #expect(rate(edge, previous: -0.0085) == -0.0075)
    }

    @Test("No height, no tape, no body fat: 0.5% and the default height's line")
    func nothingKnown() {
        let none = input(height: nil)
        #expect(FinishLine.make(none).measure == .waist(cm: FinishLine.defaultWaist(heightCm: 177)))
        #expect(rate(none) == -0.005)
        let woman = input(height: nil, sex: .female)
        #expect(FinishLine.make(woman).measure == .waist(cm: FinishLine.defaultWaist(heightCm: 165)))
        // A tape without a height still gets a pace, from the fallback height.
        #expect(rate(input(waist: 120, height: nil)) == -0.01)
    }

    @Test("The finish line is reached on two tapes on different days")
    func reachedOnTwoTapes() {
        let a = today.adding(days: -14)
        let b = today.adding(days: -7)
        let two = [checkIn(day: a, waist: TapeReading(cm: 82.5, day: a)), checkIn(day: b, waist: TapeReading(cm: 82.8, day: b))]
        // Stadig Lift's latest is the second.
        #expect(FinishLine.reached(input(waist: 82.8, waistDay: b, checkIns: two)))
        // Back over the line today: not reached, however many were under it before.
        #expect(!FinishLine.reached(input(waist: 90, checkIns: two)))
        let same = [checkIn(day: a, waist: TapeReading(cm: 82.5, day: a)), checkIn(day: b, waist: TapeReading(cm: 82.5, day: a))]
        #expect(!FinishLine.reached(input(waist: 82.5, waistDay: a, checkIns: same)))
        // Today's tape is the second one.
        let one = [checkIn(day: a, waist: TapeReading(cm: 82.5, day: a))]
        #expect(FinishLine.reached(input(waist: 82.9, checkIns: one)))
        #expect(!FinishLine.reached(input(waist: 83.5, checkIns: one)))
        // The same tape seen by a check-in and as the current one is one reading.
        #expect(!FinishLine.reached(input(waist: 82.5, waistDay: a, checkIns: one)))
    }

    @Test("Only the latest run of tapes counts: tapes under the line before a bulk, or before one over it, don't")
    func reachedOnTheLatestRun() {
        func tape(_ back: Int, _ cm: Double) -> CheckIn {
            let day = today.adding(days: -back)
            return checkIn(day: day, waist: TapeReading(cm: cm, day: day))
        }
        // Two under the line 200 days ago, before a bulk, and 92 cm today.
        let beforeABulk = [tape(207, 82.5), tape(200, 82.8)]
        #expect(!FinishLine.reached(input(waist: 92, checkIns: beforeABulk)))
        // Under, under, then over: the latest reading is over the line.
        let backOver = [tape(21, 82.5), tape(14, 82.8)]
        #expect(!FinishLine.reached(input(waist: 86, waistDay: today.adding(days: -7), checkIns: backOver)))
        // Over, then two running under it.
        let twoUnder = [tape(21, 84), tape(14, 82.9), tape(7, 82.6)]
        #expect(FinishLine.reached(input(waist: 82.6, waistDay: today.adding(days: -7), checkIns: twoUnder)))
        // Under, over, under: the run is one tape long.
        let broken = [tape(21, 82.5), tape(14, 83.5), tape(7, 82.6)]
        #expect(!FinishLine.reached(input(waist: 82.6, waistDay: today.adding(days: -7), checkIns: broken)))
    }

    @Test("Stadig Lift's tape wins over a check-in's on the same day, for reaching the line too")
    func liftWinsItsDay() {
        let a = today.adding(days: -14)
        let b = today.adding(days: -7)
        // A check-in saw 82.6 on day b; Stadig Lift's own reading that day is 84.
        let checkIns = [checkIn(day: a, waist: TapeReading(cm: 82.5, day: a)), checkIn(day: b, waist: TapeReading(cm: 82.6, day: b))]
        #expect(!FinishLine.reached(input(waist: 84, waistDay: b, checkIns: checkIns)))
        #expect(FinishLine.latestTape(input(waist: 84, waistDay: b, checkIns: checkIns)) == TapeReading(cm: 84, day: b))
    }

    @Test("A run whose newest tape is over eight weeks old isn't reached")
    func reachedGoesStale() {
        func tapes(newest back: Int) -> ManagedInput {
            let older = today.adding(days: -back - 7)
            let newest = today.adding(days: -back)
            let checkIns = [checkIn(day: older, waist: TapeReading(cm: 82.5, day: older))]
            return input(waist: 82.8, waistDay: newest, checkIns: checkIns)
        }
        #expect(FinishLine.reached(tapes(newest: 56)))
        #expect(!FinishLine.reached(tapes(newest: 57)))
    }

    @Test("The person's own finish line wins over the default")
    func ownLine() {
        let line = FinishLine.make(input(waist: 92, finish: 86))
        #expect(!line.isDefault)
        #expect(line.measure == .waist(cm: 86))
        #expect(line.toGo == 6)
        #expect(FinishLine.make(input(waist: 92)).isDefault)
        #expect(FinishLine.make(input(waist: 80)).toGo == 0)
    }

    @Test("The waist line for a profile: the person's own, or the default from height, whatever's measured")
    func waistLine() {
        let man = SharedProfile(sex: .male, heightCm: 180, createdBy: .macroTrack)
        #expect(FinishLine.waistCm(own: nil, profile: man) == 83)
        #expect(FinishLine.waistCm(own: 86, profile: man) == 86)
        #expect(FinishLine.waistCm(own: nil, profile: SharedProfile(sex: .female, createdBy: .macroTrack)) == FinishLine.defaultWaist(heightCm: 165))
        // With only a body-fat estimate the line in force is body fat's; the waist line is still there to set.
        #expect(FinishLine.make(input(bodyFat: 20)).measure == .bodyFat(percent: 14))
        #expect(FinishLine.make(input(waist: 92, finish: 86)).measure == .waist(cm: FinishLine.waistCm(own: 86, profile: man)))
    }

    @Test("A finish line set in inches comes back in inches, to the quarter inch")
    func inches() {
        let cm = FinishWaist.centimetres(32.75, in: .inch)
        #expect(cm == 32.75 * 2.54)
        #expect(FinishWaist(cm: cm, unit: .inch, isDefault: false) == FinishWaist(value: 32.75, unit: .inch, isDefault: false))
        // Typed between quarters, it's taken to the nearest; stored in centimetres off the quarter, it's shown on it.
        #expect(FinishWaist.centimetres(32.8, in: .inch) == cm)
        #expect(FinishWaist.centimetres(32.9, in: .inch) == 33 * 2.54)
        #expect(FinishWaist(cm: 83.4, unit: .inch, isDefault: false).value == 32.75)
    }

    @Test("A finish line in centimetres goes to the half centimetre")
    func centimetres() {
        #expect(FinishWaist.centimetres(83.3, in: .cm) == 83.5)
        #expect(FinishWaist.centimetres(83.2, in: .cm) == 83)
        #expect(FinishWaist(cm: 83.185, unit: .cm, isDefault: false).value == 83)
        #expect(FinishWaist(cm: 83.3, unit: .cm, isDefault: false).value == 83.5)
    }

    @Test("The line as Plan shows it: in the profile's unit, and whether it's the default")
    func shown() {
        var profile = SharedProfile(sex: .male, heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack)
        #expect(FinishWaist(own: nil, profile: profile) == FinishWaist(value: 83, unit: .cm, isDefault: true))
        #expect(FinishWaist(own: 86, profile: profile) == FinishWaist(value: 86, unit: .cm, isDefault: false))
        profile.units = UnitPreference(weight: .lb, length: .inch)
        // 83 cm is 32.68 inches: the default, to the quarter.
        #expect(FinishWaist(own: nil, profile: profile) == FinishWaist(value: 32.75, unit: .inch, isDefault: true))
        #expect(FinishWaist(own: FinishWaist.centimetres(33.25, in: .inch), profile: profile).value == 33.25)
    }

    @Test("The default typed back is kept as the default, in inches too, where it's a rounding of a rounding")
    func typedDefault() {
        var profile = SharedProfile(sex: .male, heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack)
        #expect(FinishWaist.kept(83, profile: profile) == nil)
        #expect(FinishWaist.kept(83.2, profile: profile) == nil, "taken to the half centimetre, it's the default")
        #expect(FinishWaist.kept(86, profile: profile) == 86)
        #expect(FinishWaist.kept(83.3, profile: profile) == 83.5)
        profile.units = UnitPreference(weight: .lb, length: .inch)
        // 0.46 of 180 cm is 82.8, kept as 83 cm and shown as 32.75 in, which is 83.185 cm.
        #expect(FinishWaist.kept(32.75, profile: profile) == nil)
        #expect(FinishWaist.kept(32.7, profile: profile) == nil)
        #expect(FinishWaist.kept(33, profile: profile) == 33 * 2.54)
        // Their own line follows the default no further once their height changes.
        profile.heightCm = 190
        #expect(FinishWaist.kept(32.75, profile: profile) == 32.75 * 2.54)
    }

    @Test("A slip of the keys isn't a finish line")
    func settable() {
        #expect(FinishWaist.accepts(83, in: .cm))
        #expect(FinishWaist.accepts(32.75, in: .inch))
        #expect(!FinishWaist.accepts(8.3, in: .cm))
        #expect(!FinishWaist.accepts(833, in: .cm))
        #expect(!FinishWaist.accepts(3.25, in: .inch))
        #expect(!FinishWaist.accepts(0, in: .cm))
        #expect(!FinishWaist.accepts(.nan, in: .cm))
    }

    @Test("Plan says how far the line is from the latest tape, or asks for a tape")
    func progress() {
        #expect(FinishLine.make(input(waist: 89, finish: 83)).progress(in: .cm) == "6 cm to your finish line")
        #expect(FinishLine.make(input(waist: 89.4, finish: 83)).progress(in: .cm) == "6 cm to your finish line", "whole centimetres")
        // 6 cm is 2.36 inches: to the half inch.
        #expect(FinishLine.make(input(waist: 89, finish: 83)).progress(in: .inch) == "2.5 in to your finish line")
        #expect(FinishLine.make(input(waist: 83.3, finish: 83)).progress(in: .cm) == "1 cm to your finish line", "short of it is never 0 cm")
        #expect(FinishLine.make(input(waist: 82, finish: 83)).progress(in: .cm) == "Your last tape is at your finish line.")

        let ask = "Measure your waist in Stadig Lift to see how far your finish line is."
        #expect(FinishLine.make(input()).progress(in: .cm) == ask)
        #expect(FinishLine.make(input(bodyFat: 20)).progress(in: .inch) == ask, "body fat sets the pace, but only a tape says how far")
        let old = FinishLine.make(input(waist: 95, waistDay: today.adding(days: -57)))
        #expect(old.progress(in: .cm) == "Your last waist measurement is over 8 weeks old. Take a new one in Stadig Lift.")
        #expect(FinishLine.make(input(waist: 95, waistDay: today.adding(days: -56))).progress(in: .cm) == "12 cm to your finish line")
    }

    @Test("A block is the loading weeks of a cut and its deload")
    func blocks() {
        #expect(ManagedPlan.blockWeeks(.intermediate) == 5)
        #expect(ManagedPlan.blockWeeks(.novice) == 6)
    }

    @Test("What's left, in kilograms")
    func toGoKg() {
        #expect(ManagedPlan.toGoKg(FinishLine.make(input(waist: 90)), weightKg: 85) == 7)
        #expect(ManagedPlan.toGoKg(FinishLine.make(input(bodyFat: 20)), weightKg: 80) == 4.8)
        #expect(ManagedPlan.toGoKg(FinishLine.make(input()), weightKg: 80) == nil)
    }
}
