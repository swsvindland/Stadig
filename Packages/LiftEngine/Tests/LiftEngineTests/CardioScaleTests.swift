import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("Cardio scale")
struct CardioScaleTests {
    static func scale(_ id: String, _ part: KeyPath<CardioSpec, CardioMeasure>, _ unit: DistanceUnit = .km) -> CardioScale {
        CardioScale(ExerciseLibrary.byID[id]!.conditioning!.progression![keyPath: part], distance: unit)
    }

    let floors = scale("stairmaster-zone-2", \.amount)
    let levels = scale("stairmaster-zone-2", \.intensity)
    let pace500 = scale("rower-zone-2", \.intensity)
    let metres = scale("rower-zone-2", \.amount)
    let km = scale("treadmill-incline-walk", \.amount)
    let bikeMiles = scale("bike-zone-2", \.amount, .mile)
    let runMiles = scale("outdoor-run", \.intensity, .mile)
    let walkMiles = scale("treadmill-incline-walk", \.intensity, .mile)

    static func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }

    @Test func harderLandsOnTheGridAndIsAlwaysHarder() {
        #expect(floors.harder(97, by: 1) == 110)
        #expect(floors.harder(94, by: 1) == 100)
        #expect(floors.harder(120, by: 2) == 140)
        #expect(floors.harder(500, by: 1) == nil)
        #expect(pace500.harder(150, by: 1) == 145)
        #expect(pace500.isHarder(145, than: 150))
        #expect(pace500.stepped(150, by: 1) == 155)
        #expect(levels.harder(20, by: 1) == nil)
        #expect(levels.easier(1) == nil)
        #expect(levels.easier(8) == 7)
        #expect(pace500.easier(150) == 155)
        #expect(pace500.harder(80, by: 1) == nil)
        #expect(floors.stepped(10, by: -1) == 10)
        #expect(floors.rounded(3) == 10 && floors.rounded(96) == 100 && floors.roundedDown(96) == 90 && floors.roundedDown(3) == 10)
        #expect(floors.isSame(100, 100.4) && !floors.isSame(100, 101))
    }

    @Test func readingsAndTexts() {
        #expect(pace500.number(150) == "2:30")
        #expect(pace500.text(150) == "2:30 /500 m")
        #expect(levels.text(8) == "level 8" && levels.symbol == nil)
        #expect(floors.text(1) == "1 floor" && floors.text(120) == "120 floors")
        #expect(metres.number(2500) == Self.whole(2500) && metres.text(2500) == "\(Self.whole(2500)) m")
        #expect(km.text(1200) == "\((1.2).formatted()) km" && km.symbol == "km")
        #expect(Self.scale("stairmaster-intervals", \.amount).text(1) == "1 round")
        #expect(Self.scale("jump-rope-intervals", \.intensity).text(110) == "110 skips/min")
        #expect(Self.scale("treadmill-incline-walk", \.intensity).text(5) == "\((5.0).formatted()) km/h")
        // A treadmill is set in tenths, so 9 km/h is never 5.59 mph. Distances keep their hundredths.
        #expect(walkMiles.number(9) == (5.6).formatted() && walkMiles.text(9) == "\((5.6).formatted()) mph")
        #expect(bikeMiles.number(bikeMiles.stored(3.25)) == (3.25).formatted())
    }

    @Test func typedTextTakesACommaOrAPoint() {
        #expect(pace500.typed("2:30") == 150 && pace500.typed("2.30") == 150 && pace500.typed("230") == 150)
        #expect(pace500.typed("5") == nil && pace500.typed("2:75") == nil && pace500.typed("") == nil)
        #expect(floors.typed("1200") == nil && floors.typed("abc") == nil && floors.typed("120") == 120)
        #expect(km.typed("5,5") == 5500 && km.typed("5.5") == 5500 && km.typed("5.5.5") == nil && km.typed("inf") == nil)
        #expect(levels.typed("0") == nil)
    }

    /// No machine has a level 8.4, and it would read as 8 while the next target was built on 8.4.
    @Test func whatsCountedIsTypedWhole() {
        #expect(levels.typed("8.4") == 8 && levels.typed("8,5") == 9 && levels.typed("0.4") == nil && levels.typed("20.4") == 20)
        #expect(floors.typed("94.6") == 95 && floors.typed("500.4") == 500 && metres.typed("2500.4") == 2500)
        #expect(Self.scale("stairmaster-intervals", \.amount).typed("4.2") == 4)
        #expect(Self.scale("jump-rope-intervals", \.intensity).typed("112.4") == 112)
        // A speed and a distance have their decimals.
        #expect(Self.scale("treadmill-incline-walk", \.intensity).typed("5.4") == 5.4 && km.typed("1.25") == 1250)
    }

    @Test func milesLandOnRoundNumbers() throws {
        let next = try #require(bikeMiles.harder(bikeMiles.stored(3.1), by: 1))
        #expect(bikeMiles.number(next) == (3.25).formatted(.number.precision(.fractionLength(0...2))))
        #expect(runMiles.number(360) == "9:39" && runMiles.symbol == "/mi")
        #expect(runMiles.isHarder(runMiles.stored(540), than: runMiles.stored(555)))
        #expect(bikeMiles.typed("3") == bikeMiles.stored(3))
    }

    @Test func switchingUnitsKeepsTheStoredValue() throws {
        let stored = 5.0
        let up = try #require(walkMiles.harder(stored, by: 1))
        // One 0.3 mph step on, as miles read it, and a number on that grid.
        let mph = walkMiles.shown(up)
        #expect(abs(mph / 0.3 - (mph / 0.3).rounded()) < 1e-9 && mph > walkMiles.shown(stored))
        let back = CardioScale(walkMiles.measure, distance: .km)
        #expect(back.shown(stored) == 5 && back.stored(back.shown(up)) == up)
        #expect(abs(walkMiles.stored(walkMiles.shown(stored)) - stored) < 1e-9)
    }

    @Test func eachUnitStepsOneStepAsShown() throws {
        let stored = 5000.0
        let inKm = CardioScale(km.measure, distance: .km)
        let inMiles = CardioScale(km.measure, distance: .mile)
        let upKm = try #require(inKm.harder(stored, by: 1))
        #expect(abs(inKm.shown(upKm) - inKm.shown(stored) - 0.1) < 1e-9)
        let upMiles = try #require(inMiles.harder(upKm, by: 1))
        #expect(abs(inMiles.shown(upMiles) - inMiles.shown(upKm) - 0.05) < 0.05 + 1e-9 && inMiles.isHarder(upMiles, than: upKm))
        let backKm = try #require(inKm.harder(upMiles, by: 1))
        #expect(inKm.isHarder(backKm, than: upMiles) && inKm.shown(backKm) > inKm.shown(upMiles))
        #expect(abs(inKm.shown(backKm) / 0.1 - (inKm.shown(backKm) / 0.1).rounded()) < 1e-9)
    }

    @Test func aPaceInMilesIsHarderAsTheNumberFalls() throws {
        let next = try #require(runMiles.harder(360, by: 1))
        let shown = runMiles.shown(next)
        #expect(shown < runMiles.shown(360) && abs(shown / 15 - (shown / 15).rounded()) < 1e-9)
        #expect(runMiles.number(next) == "9:30")
    }

    @Test func typedInMiles() {
        #expect(abs((bikeMiles.typed("3,1") ?? 0) - bikeMiles.stored(3.1)) < 1e-9)
        let pace = runMiles.typed("9:00")
        #expect(pace != nil && abs((pace ?? 0) - 540 / DistanceUnit.metresPerMile * 1000) < 1e-9)
        #expect(runMiles.typed("900") == pace && runMiles.typed("9") == nil)
    }

    /// 9 and 2 km/h are 5.59 and 1.24 mph, and read 5.6 and 1.2. Typed as they read, a hair past the ends, they're the ends.
    @Test func anEndTypedAsItReadsIsThatEnd() {
        #expect(walkMiles.typed("5.6") == 9 && walkMiles.typed("1.2") == 2)
        #expect(walkMiles.typed("5.5") == walkMiles.stored(5.5) && walkMiles.typed("1.3") == walkMiles.stored(1.3))
        // A number that reads as another is another: no treadmill said 9 km/h to someone typing 5.7.
        #expect(walkMiles.typed("5.7") == nil && walkMiles.typed("1.1") == nil)
        #expect(floors.typed("10") == 10 && floors.typed("500") == 500 && metres.typed("250") == 250)
        for text in ["5", "9", "501", "505"] { #expect(floors.typed(text) == nil, "\(text) floors") }
        #expect(metres.typed("100") == nil && metres.typed("249") == nil)
        for exercise in ExerciseLibrary.bundled {
            guard let measure = exercise.conditioning?.progression?.intensity else { continue }
            for unit in [DistanceUnit.km, .mile] {
                let scale = CardioScale(measure, distance: unit)
                for end in [measure.range.lowerBound, measure.range.upperBound] {
                    #expect(scale.typed(scale.number(end)) != nil, "\(exercise.id), \(scale.number(end)) in \(unit)")
                }
            }
        }
        // Nothing done is never a little.
        for exercise in ExerciseLibrary.bundled {
            guard let spec = exercise.conditioning?.progression else { continue }
            for (measure, unit) in [(spec.intensity, DistanceUnit.km), (spec.intensity, .mile), (spec.amount, .km), (spec.amount, .mile)] {
                #expect(CardioScale(measure, distance: unit).typed("0") == nil, "\(exercise.id), \(measure.label) in \(unit)")
            }
        }
    }

    @Test func steppingInMilesGetsToTheEnds() {
        #expect(walkMiles.stepped(walkMiles.stored(5.4), by: 1) == 9 && walkMiles.stepped(9, by: 1) == 9)
        #expect(walkMiles.stepped(walkMiles.stored(1.5), by: -1) == 2 && walkMiles.stepped(2, by: -1) == 2)
        #expect(abs(walkMiles.shown(walkMiles.stepped(9, by: -1)) - 5.4) < 1e-9 && abs(walkMiles.shown(walkMiles.stepped(2, by: 1)) - 1.5) < 1e-9)
    }

    @Test func aDamagedNumberReadsAsADash() {
        #expect(pace500.number(.nan) == "–" && floors.number(.infinity) == "–")
    }
}
