import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftTrack

/// The numbers on every screen, and what typing one in does. The test plan pins English and the US.
@MainActor
@Suite("Format and entry")
struct FormatTests {
    @Test("Loads read by how the exercise is loaded")
    func loads() {
        #expect(Format.load(82.5, unit: .kg) == "82.5 kg")
        #expect(Format.load(nil, unit: .kg) == "Pick a weight")
        #expect(Format.load(0, unit: .kg, basis: .bodyweightPlus) == "Bodyweight")
        #expect(Format.load(10, unit: .kg, basis: .bodyweightPlus) == "+10 kg")
        #expect(Format.load(20, unit: .kg, basis: .assisted) == "20 kg assist")
        #expect(Format.load(0, unit: .kg, basis: .assisted) == "Bodyweight")
        #expect(Format.load(12, unit: .kg, basis: .perHand) == "12 kg each")
        #expect(Format.load(40, unit: .kg, basis: .none) == "")
        #expect(Format.load(100, unit: .lb) == "220.46 lb")
    }

    @Test("a mobility result reads in its own test's words, a retired one's too")
    func mobilityResults() {
        #expect(Format.mobility(2, .hip9090) == "Mostly clean" && Format.mobility(1, .kneeToWallFist) == "Heel lifts")
        #expect(Format.mobility(4, .toeTouch) == "Palms flat" && Format.mobility(9, .toeTouch) == "Palms flat")
        #expect(Format.mobility(42, .deepSquatHold) == "42 s")
        #expect(Format.mobility(9, .kneeToWall) == "9 cm" && Format.mobility(-4, .sitAndReach) == "-4 cm")
    }

    @Test("an activity never says it counts toward Agility, which only the mobility tests move")
    func activityCredit() {
        #expect(ActivityLogSheet.counts(.yoga) == "Counts against the same recovery budget as lifting.")
        #expect(ActivityLogSheet.counts(.bjj) == "Counts against the same recovery budget as lifting, and toward Endurance.")
        #expect(ActivityLogSheet.counts(.hiking) == "Counts against the same recovery budget as lifting, and toward Endurance and Vitality.")
        #expect(ActivityType.allCases.allSatisfy { !ActivityLogSheet.counts($0).contains("Agility") })
    }

    @Test("Every basis, unit and edge of a load reads the same as it always has")
    func loadsInEveryBasis() {
        for basis in [LoadBasis.external, .perHand, .bodyweightPlus, .assisted, .none] {
            #expect(Format.load(nil, unit: .kg, basis: basis) == "Pick a weight")
            #expect(Format.load(nil, unit: .lb, basis: basis) == "Pick a weight")
        }
        #expect(Format.load(0, unit: .kg) == "0 kg")
        #expect(Format.load(-5, unit: .kg) == "-5 kg")
        #expect(Format.load(12, unit: .kg, basis: .perHand) == "12 kg each")
        #expect(Format.load(100, unit: .lb, basis: .perHand) == "220.46 lb each")
        #expect(Format.load(0, unit: .kg, basis: .perHand) == "0 kg each")
        #expect(Format.load(0, unit: .kg, basis: .bodyweightPlus) == "Bodyweight")
        #expect(Format.load(-5, unit: .kg, basis: .bodyweightPlus) == "Bodyweight")
        #expect(Format.load(10, unit: .kg, basis: .bodyweightPlus) == "+10 kg")
        #expect(Format.load(10, unit: .lb, basis: .bodyweightPlus) == "+22.05 lb")
        #expect(Format.load(0, unit: .kg, basis: .assisted) == "Bodyweight")
        #expect(Format.load(-5, unit: .kg, basis: .assisted) == "Bodyweight")
        #expect(Format.load(20, unit: .kg, basis: .assisted) == "20 kg assist")
        #expect(Format.load(20, unit: .lb, basis: .assisted) == "44.09 lb assist")
        #expect(Format.load(40, unit: .kg, basis: .none) == "")
        #expect(Format.load(40, unit: .lb, basis: .none) == "")
        #expect(Format.load(0, unit: .kg, basis: .none) == "")
    }

    @Test("Weights and lengths in the person's units, a dash when unknown")
    func weightsAndLengths() {
        #expect(Format.weight(82.46, unit: .kg) == "82.5 kg")
        #expect(Format.weight(nil, unit: .kg) == "—")
        #expect(Format.length(2.54, unit: .inch) == "1 in")
        #expect(Format.length(nil, unit: .cm) == "—")
    }

    @Test("Durations and clocks at the minute's edges")
    func durations() {
        #expect(Format.duration(45) == "45 s")
        #expect(Format.duration(59) == "59 s")
        #expect(Format.duration(60) == "1 min")
        #expect(Format.duration(61) == "1:01")
        #expect(Format.duration(150) == "2:30")
        #expect(Format.clock(125) == "2:05")
        #expect(Format.clock(0) == "0:00")
        #expect(Format.clock(-5) == "0:00")
    }

    @Test("Temperatures, rounded, in either unit")
    func temperatures() {
        #expect(Format.temperature(80, fahrenheit: false) == "80°C")
        #expect(Format.temperature(88.4, fahrenheit: false) == "88°C")
        #expect(Format.temperature(80, fahrenheit: true) == "176°F")
        #expect(Format.rir(0) == "to failure")
        #expect(Format.rir(2) == "2 in reserve")
    }

    @Test("The thermometer steps 2 °C or 5 °F at a time, onto round readings")
    func thermometerSteps() {
        let celsius = Thermometer(celsius: 80, fahrenheit: false) { _ in }
        #expect(celsius.step(by: 1) == 82)
        #expect(celsius.step(by: -1) == 78)
        let fahrenheit = Thermometer(celsius: 80, fahrenheit: true) { _ in }
        #expect(Format.temperature(fahrenheit.step(by: 1), fahrenheit: true) == "180°F")
        #expect(Format.temperature(fahrenheit.step(by: -1), fahrenheit: true) == "170°F")
        // From an odd reading, onto the 5 °F grid.
        let odd = Thermometer(celsius: (183 - 32) * 5 / 9, fahrenheit: true) { _ in }
        #expect(Format.temperature(odd.step(by: 1), fahrenheit: true) == "190°F")
    }

    @Test("A typed load is kept as typed, off the gym's steps too, and slips are refused")
    func typedLoads() {
        let kg = Gym.preset(.fullGym, unit: .kg).increments(for: .barbell)
        #expect(LoadControl.typedLoad("100", increments: kg) == 100)
        #expect(LoadControl.typedLoad("102,5", increments: kg) == 102.5)
        #expect(LoadControl.typedLoad(" 60 ", increments: kg) == 60)
        #expect(LoadControl.typedLoad("-5", increments: kg) == nil)
        #expect(LoadControl.typedLoad("abc", increments: kg) == nil)
        #expect(LoadControl.typedLoad("", increments: kg) == nil)
        // A few extra digits: past anything anyone lifts (the engine's limit), and the plate maths would stall on it.
        #expect(LoadControl.typedLoad("100000", increments: kg) == nil)
        let limit = Int(GymIncrements.maximumLoadKg)
        #expect(LoadControl.typedLoad("\(limit)", increments: kg) != nil)
        #expect(LoadControl.typedLoad("\(limit + 1)", increments: kg) == nil)
        let lb = Gym.preset(.fullGym, unit: .lb).increments(for: .barbell)
        #expect(LoadControl.typedLoad("3400", increments: lb) == nil)
        let typed = LoadControl.typedLoad("225", increments: lb)
        #expect(typed.map { Format.load($0, unit: .lb) } == "225 lb")
        // 85 on a stack that the gym has in steps of 10: what was lifted, not 80 or 90. + goes on to 90.
        let stack = Gym.preset(.fullGym, unit: .lb).increments(for: .machine)
        let between = LoadControl.typedLoad("85", increments: stack)
        #expect(between.map { Format.load($0, unit: .lb) } == "85 lb")
        #expect(between.map { Format.load(stack.step($0, direction: 1), unit: .lb) } == "90 lb")
        #expect(between.map { Format.load(stack.step($0, direction: -1), unit: .lb) } == "80 lb")
    }

    @Test("A rest-pause or drop set reads on one line, each drop's weight a bare number")
    func styledSetsReadOnOneLine() {
        let catalog = ExerciseCatalog()
        let restPause = LoggedSet(
            exerciseID: "lat-pulldown", loadKg: 180, reps: 12, rating: .orange, style: .restPause,
            parts: [SetPart(loadKg: 180, reps: 4), SetPart(loadKg: 180, reps: 4), SetPart(loadKg: 180, reps: 3)])
        let drop = LoggedSet(
            exerciseID: "seated-leg-curl", loadKg: 45, reps: 12, rating: .orange, style: .dropSet,
            parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)])
        #expect(Format.logged(restPause, exercise: catalog.resolve("lat-pulldown"), unit: .kg) == "180 kg × 12 + 4 + 4 + 3")
        #expect(Format.logged(drop, exercise: catalog.resolve("seated-leg-curl"), unit: .kg) == "45 kg × 12 → 35 × 8 → 25 × 7")
        // The plan reads the same way.
        let planned = SetPrescription(kind: .working, loadKg: 45, targetReps: 12, targetRIR: 1, style: .dropSet, parts: drop.parts)
        #expect(Format.set(planned, exercise: catalog.resolve("seated-leg-curl"), unit: .kg) == "45 kg × 12 → 35 × 8 → 25 × 7")
        // In the gym's unit; dumbbells say "each" once, on the first set.
        let pounds = LoggedSet(
            exerciseID: "seated-leg-curl", loadKg: WeightUnit.lb.toKilograms(100), reps: 12, rating: .orange, style: .dropSet,
            parts: [SetPart(loadKg: WeightUnit.lb.toKilograms(80), reps: 8), SetPart(loadKg: WeightUnit.lb.toKilograms(60), reps: 7)])
        #expect(Format.logged(pounds, exercise: catalog.resolve("seated-leg-curl"), unit: .lb) == "100 lb × 12 → 80 × 8 → 60 × 7")
        let curl = LoggedSet(
            exerciseID: "db-curl", loadKg: 12.5, reps: 12, rating: .orange, style: .dropSet,
            parts: [SetPart(loadKg: 10, reps: 8), SetPart(loadKg: 7.5, reps: 6)])
        #expect(Format.logged(curl, exercise: catalog.resolve("db-curl"), unit: .kg) == "12.5 kg each × 12 → 10 × 8 → 7.5 × 6")
    }

    @Test("A missed first set with nothing after it reads as one set")
    func missedWithNoPartsReadsAsOneSet() {
        let catalog = ExerciseCatalog()
        let missedNoParts = LoggedSet(exerciseID: "seated-leg-curl", loadKg: 45, reps: 9, rating: .red, style: .dropSet, parts: nil)
        #expect(Format.logged(missedNoParts, exercise: catalog.resolve("seated-leg-curl"), unit: .kg) == "45 kg × 9")
        var noneDone = missedNoParts
        noneDone.parts = []
        #expect(Format.logged(noneDone, exercise: catalog.resolve("seated-leg-curl"), unit: .kg) == "45 kg × 9")
    }

    @Test("Typed reps are whole numbers from 0 to 100")
    func typedReps() {
        #expect(Stepperish.typedReps("12") == 12)
        #expect(Stepperish.typedReps("0") == 0)
        #expect(Stepperish.typedReps("150") == 100)
        #expect(Stepperish.typedReps("-1") == nil)
        #expect(Stepperish.typedReps("8.5") == nil)
        #expect(Stepperish.typedReps("") == nil)
    }
}
