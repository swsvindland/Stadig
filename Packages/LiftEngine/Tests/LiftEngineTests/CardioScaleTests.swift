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
    }

    @Test func typedTextTakesACommaOrAPoint() {
        #expect(pace500.typed("2:30") == 150 && pace500.typed("2.30") == 150 && pace500.typed("230") == 150)
        #expect(pace500.typed("5") == nil && pace500.typed("2:75") == nil && pace500.typed("") == nil)
        #expect(floors.typed("1200") == nil && floors.typed("abc") == nil && floors.typed("120") == 120)
        #expect(km.typed("5,5") == 5500 && km.typed("5.5") == 5500 && km.typed("5.5.5") == nil && km.typed("inf") == nil)
        #expect(levels.typed("0") == nil)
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
        #expect(walkMiles.stored(walkMiles.shown(stored)) - stored < 1e-9)
    }
}
