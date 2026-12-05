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
        #expect(FinishLine.reached(input(waist: 90, checkIns: two)))
        let same = [checkIn(day: a, waist: TapeReading(cm: 82.5, day: a)), checkIn(day: b, waist: TapeReading(cm: 82.5, day: a))]
        #expect(!FinishLine.reached(input(waist: 90, checkIns: same)))
        // Today's tape is the second one.
        let one = [checkIn(day: a, waist: TapeReading(cm: 82.5, day: a))]
        #expect(FinishLine.reached(input(waist: 82.9, checkIns: one)))
        #expect(!FinishLine.reached(input(waist: 83.5, checkIns: one)))
        // The same tape seen by a check-in and as the current one is one reading.
        #expect(!FinishLine.reached(input(waist: 82.5, waistDay: a, checkIns: one)))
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
