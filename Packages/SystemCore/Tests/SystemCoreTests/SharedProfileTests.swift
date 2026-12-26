import Foundation
import Testing

@testable import SystemCore

/// The shared profile as Stadig Lift leaves it: its training days and classes, whoever wrote the file.
@Suite("The shared profile")
struct SharedProfileTests {
    func profile(days: [Weekday], recurring: [RecurringActivity] = []) -> SharedProfile {
        SharedProfile(
            schedule: TrainingSchedule(daysPerWeek: days.count, minutesPerSession: 90, preferredDays: days), recurring: recurring,
            createdBy: .liftTrack)
    }

    @Test func stadigLiftFillsAMissingFileAndRepairsAWrongOne() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let own = profile(days: [.monday], recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday])])
        #expect(own.sharing(over: nil, writtenBy: nil, now: now) == own)
        #expect(own.sharing(over: own, writtenBy: .liftTrack, now: now) == nil)

        // Stadig Macro's copy, with its own edit and nothing of the classes.
        var other = SharedProfile(createdBy: .macroTrack)
        other.heightCm = 180
        let repaired = own.sharing(over: other, writtenBy: .macroTrack, now: now)
        #expect(repaired?.recurring == own.recurring)
        #expect(repaired?.schedule == own.schedule)
        #expect(repaired?.heightCm == 180)
        #expect(repaired?.updatedAt == now)
    }

    @Test("A goal replaced keeps the others' order and lists each goal once")
    func replacingAGoal() {
        func replaced(_ goals: [OutcomeGoal]) -> [OutcomeGoal] {
            var profile = SharedProfile(goals: goals, createdBy: .macroTrack)
            profile.replaceGoal(.leaner, with: .biggerAndStronger)
            return profile.goals
        }
        #expect(replaced([.leaner]) == [.biggerAndStronger])
        #expect(replaced([.stronger, .leaner, .fitter]) == [.stronger, .biggerAndStronger, .fitter])
        #expect(replaced([.biggerAndStronger, .leaner]) == [.biggerAndStronger], "already there: once")
        #expect(replaced([.leaner, .stronger, .biggerAndStronger]) == [.biggerAndStronger, .stronger])
        #expect(replaced([.stronger, .healthier]) == [.stronger, .healthier], "nothing to replace")
    }

    /// The profile's height by each way one gets in: made with it, set to it, and read from a store
    /// that holds it.
    private func heights(_ cm: Double?) throws -> [Double?] {
        let made = SharedProfile(heightCm: cm, createdBy: .liftTrack)
        var set = SharedProfile(heightCm: 171, createdBy: .liftTrack)
        set.heightCm = cm
        var json = try #require(try JSONSerialization.jsonObject(with: ContractJSON.encoder.encode(made)) as? [String: Any])
        json["heightCm"] = cm
        let stored = try ContractJSON.decoder.decode(SharedProfile.self, from: JSONSerialization.data(withJSONObject: json))
        return [made.heightCm, set.heightCm, stored.heightCm]
    }

    @Test("A height someone could be is kept as it is, 50 and 300 included", arguments: [50, 62.5, 140, 177.8, 180, 180.3, 272, 300])
    func heightsKept(cm: Double) throws {
        #expect(try heights(cm) == [cm, cm, cm])
    }

    @Test("Heights in inches are kept as they are")
    func inchesKept() throws {
        for inches in stride(from: 20.0, through: 118, by: 0.5) {
            let cm = LengthUnit.inch.toCentimetres(inches)
            #expect(try heights(cm) == [cm, cm, cm], "\(inches) in")
        }
    }

    /// Metres, feet, nothing, a slip of a digit, and centimetres typed with inches picked (180 in).
    @Test("A height nobody could be counts as not given", arguments: [nil, 0, 1.8, 5.9, 18, 49.9, 300.1, 457.2, 1_800, -180])
    func heightsRefused(cm: Double?) throws {
        #expect(try heights(cm) == [nil, nil, nil])
    }

    @Test func aHeightThatIsNoNumberCountsAsNotGiven() {
        for cm in [Double.nan, .infinity, -.infinity] { #expect(SharedProfile(heightCm: cm, createdBy: .liftTrack).heightCm == nil) }
    }

    @Test("What a height field says it takes, it takes")
    func heightRangeInWords() {
        #expect(SharedProfile.plausibleHeights(in: .cm) == 50...300)
        #expect(SharedProfile.plausibleHeights(in: .inch) == 20...118)
        for unit in LengthUnit.allCases {
            let range = SharedProfile.plausibleHeights(in: unit)
            for end in [range.lowerBound, range.upperBound] {
                let cm = unit.toCentimetres(Double(end))
                #expect(SharedProfile.plausibleHeight(cm) == cm, "\(end) \(unit.symbol)")
            }
        }
    }

    /// A height of 0 made it infinite.
    @Test func theTapeHasNoBodyFatWithoutAHeightSomeoneCouldBe() {
        let tape = BodyMeasurements(day: Day(year: 2026, month: 12, day: 24), neckCm: 39, waistCm: 88)
        for cm in [0, 1.8, 18] {
            let profile = SharedProfile(sex: .male, heightCm: cm, createdBy: .liftTrack)
            let analysis = Physique.analyse([tape], sex: profile.sex, heightCm: profile.heightCm)
            #expect(analysis.bodyFatPercent == nil && analysis.waistToHeight == nil, "\(cm)")
        }
    }

    /// Classes edited on the iPad reach the iPhone's file before the profile record does.
    @Test func stadigLiftLeavesItsOwnNewerEditFromAnotherDevice() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        var own = profile(days: [.monday])
        own.updatedAt = now.addingTimeInterval(-3600)
        var edited = profile(days: [.monday], recurring: [RecurringActivity(activity: .bjj, weekdays: [.tuesday])])
        edited.updatedAt = now.addingTimeInterval(-60)
        #expect(own.sharing(over: edited, writtenBy: .liftTrack, now: now) == nil)
        #expect(own.sharing(over: edited, writtenBy: .macroTrack, now: now) != nil, "another app's copy still gets repaired")
    }

    /// A copy whose stamp is no date isn't newer than any other, so Stadig Lift's days still go over it, and it never holds off
    /// an edit that says when it was made.
    @Test(arguments: [1e297, -1e297]) func aCopyWithADamagedStampIsRepaired(seconds: Double) {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        var own = profile(days: [.monday])
        own.updatedAt = now.addingTimeInterval(-3600)
        var damaged = profile(days: [.tuesday])
        damaged.updatedAt = Date(timeIntervalSince1970: seconds)
        let repaired = own.sharing(over: damaged, writtenBy: .liftTrack, now: now)
        #expect(repaired?.schedule == own.schedule && repaired?.updatedAt == now)
        #expect(damaged.sharing(over: own, writtenBy: .liftTrack, now: now) == nil)
    }

    @Test func cardOrderHasEveryGoalOnce() {
        #expect(OutcomeGoal.cardOrder == [.stronger, .fitter, .leaner, .biggerAndStronger, .healthier, .moreMobile])
        #expect(Set(OutcomeGoal.cardOrder) == Set(OutcomeGoal.allCases))
        #expect(OutcomeGoal.cardOrder.count == OutcomeGoal.allCases.count)
    }
}
