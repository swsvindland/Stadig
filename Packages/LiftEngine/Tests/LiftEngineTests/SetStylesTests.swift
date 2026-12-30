import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("Rest-pause and drop sets: the rule") struct SetStylesTests {
    private func candidate(_ change: String = "") -> SetStyles.Candidate { candidate("seated-leg-curl", change) }

    private func candidate(_ id: String, _ change: String = "") -> SetStyles.Candidate {
        SetStyles.Candidate(
            slotID: UUID(), block: change == "main block" ? .main : .accessory, role: change == "main role" ? .main : .accessory,
            exercise: Fixture.catalog.resolve(id), workSets: change == "one set" ? 1 : 3, hasHistory: change != "no history",
            loadFactor: change == "injury ramp" ? 0.8 : 1, repOut: change == "rep-out")
    }

    private var day: SetStyles.Circumstances { circumstances("") }

    private func circumstances(_ change: String) -> SetStyles.Circumstances {
        var settings = LiftSettings()
        if change == "setting off" { settings.plansSetStyles = false }
        return SetStyles.Circumstances(
            targetRIR: change == "week RIR 2" ? 2 : 0.5, experience: change == "novice" ? .novice : .intermediate, settings: settings,
            assessment: change == "assessment", deload: change == "deload", checkIn: change == "check-in", reentry: change == "first week back",
            crunch: change == "crunch", light: change == "head cold", repOuts: 0)
    }

    private func with(_ day: SetStyles.Circumstances, rir: Double) -> SetStyles.Circumstances {
        var copy = day
        copy.targetRIR = rir
        return copy
    }

    private func with(_ day: SetStyles.Circumstances, repOuts: Int) -> SetStyles.Circumstances {
        var copy = day
        copy.repOuts = repOuts
        return copy
    }

    @Test func styleByExercise() {
        let expected: [String: SetStyle?] = [
            "seated-leg-curl": .dropSet, "cable-curl": .dropSet, "db-lateral-raise": .dropSet,
            "lat-pulldown": .restPause, "leg-press": .restPause, "barbell-curl": .restPause,
            "pull-up": .restPause, "assisted-pull-up": .restPause,
            "barbell-back-squat": nil, "barbell-bench-press": nil, "plank": nil,
        ]
        for (id, style) in expected { #expect(SetStyles.style(for: Fixture.catalog.resolve(id)) == style, "\(id)") }
    }

    @Test func theBaseDayGetsADropSet() {
        let base = candidate()
        #expect(SetStyles.plan([base], day) == [base.slotID: .dropSet])
    }

    @Test(arguments: [
        "novice", "setting off", "week RIR 2", "assessment", "deload", "check-in", "first week back", "crunch", "head cold",
        "main block", "main role", "one set", "no history", "injury ramp", "rep-out",
    ])
    func eachConditionTurnsItOff(_ change: String) {
        #expect(SetStyles.plan([candidate(change)], circumstances(change)).isEmpty)
    }

    /// As a damaged backup can have it: the first counts.
    @Test func aSlotThereTwiceIsStyledOnce() {
        let first = candidate()
        var second = candidate("lat-pulldown", "")
        #expect(SetStyles.plan([second], day) == [second.slotID: .restPause])
        second.slotID = first.slotID
        #expect(SetStyles.plan([first, second], day) == [first.slotID: .dropSet])
    }

    @Test func aHardWeekIsOneAndAHalfOrLess() {
        #expect(!SetStyles.plan([candidate()], with(day, rir: 1.5)).isEmpty)
        let hard: [Int: [Int]] = [3: [2], 4: [2, 3], 5: [3, 4], 6: [3, 4, 5]]
        for (weeks, expected) in hard {
            #expect((0..<weeks).filter { Progression.targetRIR(week: $0, of: weeks) <= SetStyles.hardWeekRIR } == expected)
        }
    }

    @Test func theCapGoesToTheLatest() {
        let three = [candidate("cable-curl"), candidate("seated-leg-curl"), candidate("db-lateral-raise")]
        #expect(Set(SetStyles.plan(three, day).keys) == Set(three.suffix(2).map(\.slotID)))
        #expect(Set(SetStyles.plan(three, with(day, repOuts: 1)).keys) == [three[2].slotID])
        #expect(SetStyles.plan(three, with(day, repOuts: 2)).isEmpty)
    }

    @Test func bursts() {
        #expect([12, 8, 6, 5, 10, 15, 3, 4].map { SetStyles.burstReps(firstSetReps: $0) } == [4, 3, 2, 2, 3, 5, 2, 2])
    }

    @Test func styledTakesTheLastTwoSets() {
        let three = Array(repeating: SetPrescription(kind: .working, loadKg: 40, targetReps: 12, targetRIR: 0.5), count: 3)
        let sets = SetStyles.styled(three, style: .restPause, increments: FixedIncrements(stepKg: 5))
        #expect(sets.count == 2 && sets[0].style == nil && sets[1].style == .restPause)
        #expect(sets[1].parts == Array(repeating: SetPart(loadKg: 40, reps: 4), count: 3))
        #expect(SetStyles.styled(Array(three.prefix(2)), style: .restPause, increments: FixedIncrements(stepKg: 5)).count == 1)
    }

    @Test func aSetWithNoWeightYetIsNotStyled() {
        let finding = Array(repeating: SetPrescription(kind: .findingWeight, loadKg: nil, targetReps: 12, targetRIR: 0.5), count: 3)
        #expect(SetStyles.styled(finding, style: .restPause, increments: FixedIncrements(stepKg: 5)) == finding)
        let stale = SetPrescription(
            kind: .working, loadKg: nil, targetReps: 12, targetRIR: 0.5, style: .dropSet, parts: [SetPart(loadKg: 20, reps: 5)])
        #expect(SetStyles.withParts(stale, increments: FixedIncrements(stepKg: 5)).parts == nil)
    }

    @Test func drops() {
        let five = FixedIncrements(stepKg: 5)
        #expect(SetStyles.dropLoads(from: 45, increments: five) == [35, 25])
        #expect(SetStyles.dropLoads(from: 10, increments: five) == [5])
        #expect(SetStyles.dropLoads(from: 5, increments: five).isEmpty)
        #expect(SetStyles.dropLoads(from: 20, increments: FixedIncrements(stepKg: 10)) == [10])  // 15 rounds to 20: one step lighter
    }

    @Test func dropGuesses() {
        #expect(SetStyles.dropGuess(topLoadKg: 45, topReps: 12, dropLoadKg: 35, index: 0) == 8)
        #expect(SetStyles.dropGuess(topLoadKg: 45, topReps: 12, dropLoadKg: 25, index: 1) == 7)
    }

    @Test func aDropSetWithNowhereToDropIsRestPause() {
        let set = SetPrescription(kind: .working, loadKg: 5, targetReps: 12, targetRIR: 0.5, style: .dropSet)
        let parted = SetStyles.withParts(set, increments: FixedIncrements(stepKg: 5))
        #expect(parted.style == .restPause && parted.parts?.count == 3)
    }

    @Test func dropsFollowATypedWeight() {
        let set = SetPrescription(
            kind: .working, loadKg: 30, targetReps: 12, targetRIR: 0.5, style: .dropSet,
            parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)])
        #expect(SetStyles.withParts(set, increments: FixedIncrements(stepKg: 5)).parts?.map(\.loadKg) == [25, 20])
    }

    @Test func withoutIncrementsTheDropsKeepTheirLoads() {
        let set = SetPrescription(
            kind: .working, loadKg: 30, targetReps: 12, targetRIR: 0.5, style: .dropSet,
            parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7), SetPart(loadKg: 20, reps: 5)])
        #expect(SetStyles.withParts(set, increments: nil).parts?.map(\.loadKg) == [25, 20])
        let plain = SetPrescription(kind: .working, loadKg: nil, targetReps: 12, targetRIR: 0.5)
        #expect(SetStyles.withParts(plain, increments: nil) == plain)
    }

    @Test func dropsInAPoundGymAreMakeable() {
        let exercise = Fixture.catalog.resolve("db-lateral-raise")
        let increments = Gym.preset(.fullGym, unit: .lb).increments(for: exercise)
        let top = increments.round(WeightUnit.lb.toKilograms(30), down: false)
        let loads = SetStyles.dropLoads(from: top, increments: increments)
        #expect(!loads.isEmpty)
        for (before, load) in zip([top] + loads, loads) {
            #expect(load < before)
            #expect(abs(increments.round(load, down: false) - load) < 1e-6)
        }
    }

    @Test func straightUndoesAStyle() {
        let styled = SetPrescription(
            kind: .working, loadKg: 45, targetReps: 12, targetRIR: 0.5, style: .dropSet, parts: [SetPart(loadKg: 35, reps: 8)])
        let sets = SetStyles.straight([styled])
        #expect(sets.count == 2 && sets.allSatisfy { $0.style == nil && $0.parts == nil && $0.loadKg == 45 && $0.targetReps == 12 })
    }

    @Test func partsTime() {
        #expect(SetStyles.seconds(of: [4, 4, 3].map { SetPart(loadKg: 60, reps: $0) }, style: .restPause) == 78)
        #expect(SetStyles.seconds(of: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)], style: .dropSet) == 65)
    }

    @Test func words() {
        #expect(SetStyles.summary(sets: 2, reps: "12", style: .restPause) == "1 × 12, then rest-pause")
        #expect(SetStyles.summary(sets: 3, reps: "12", style: .dropSet) == "2 × 12, then a drop set")
        #expect(
            SetStyles.why(style: .restPause, week: 4, savedSeconds: 70)
                == "Week 4: rest-pause in place of the last two sets, the same work in a minute less.")
        #expect(
            SetStyles.why(style: .dropSet, week: 3, savedSeconds: 130)
                == "Week 3: a drop set in place of the last two sets, the same work in 2 minutes less.")
        #expect(
            SetStyles.why(style: .dropSet, week: 3, savedSeconds: 30)
                == "Week 3: a drop set in place of the last two sets, the same work in less time.")
    }

    @Test func settingsDefaultOnAndReadOldRecords() throws {
        #expect(LiftSettings().pairsSupersets && LiftSettings().plansSetStyles)
        let old = try JSONDecoder().decode(LiftSettings.self, from: JSONEncoder().encode(LiftSettings()))
        #expect(old.supersetsOnShortDays == nil && old.pairsSupersets)
        var settings = LiftSettings()
        settings.plansSetStyles = false
        #expect(settings.setStyles == false)
    }
}
