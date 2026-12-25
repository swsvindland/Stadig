import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Body through the bridge, asked as Kotlin asks. The facts are LiftEngine's and SystemCore's, with tests of their own: these are which
    /// records they're asked about, whose units, and what crosses. At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("Body")
    struct BodyScreenTests: SheetSuite {
        typealias Plan = LiftCoreSuites.PlanScreenTests

        static func body(_ app: LiftApp, at millis: Int64 = now) throws -> BodyScreen {
            try decoded(app.bodyJSON(nowMillis: millis, zoneID: Today.oslo))
        }

        /// Set up without a weight, which would be a check-in of its own.
        static func setUp(_ change: (inout OnboardingAnswers) -> Void = { _ in }, _ measured: [BodyMeasurements] = []) throws -> LiftApp {
            try Today.setUp(
                with(Today.answers) {
                    $0.bodyweightKg = nil
                    change(&$0)
                }
            ) { app in
                if !measured.isEmpty { try app.save(measured.map { MeasurementRecord($0, updatedAt: date(now)) }) }
            }
        }

        static func proportions(_ app: LiftApp) throws -> ProportionsView {
            let screen = try body(app)
            return try #require(screen.proportions)
        }

        @Test func aNewLifterHasNothingButTheInvitation() throws {
            let screen = try Self.body(try Self.setUp())
            #expect(screen.lastCheckIn == nil && screen.physique == nil && screen.waistToHeight == nil && screen.waist == nil)
            #expect(screen.tape.isEmpty && screen.checkIns.isEmpty && screen.photos == 0)
            #expect(screen.lengthUnit == "cm" && screen.weightUnit == "kg")
            let proportions = try #require(screen.proportions)
            #expect(!proportions.measured && proportions.ratios.isEmpty && proportions.sides.isEmpty && proportions.toWorkOn == 0)
        }

        /// Nothing there is to show of nobody, and it isn't a failure.
        @Test func beforeOnboardingThereAreOnlyTheUnits() throws {
            let screen = try Self.body(try LiftApp(path: "", inMemory: true))
            #expect(screen.physique == nil && screen.proportions == nil && screen.checkIns.isEmpty && screen.lengthUnit == "cm")
        }

        @Test func theSampleHasItsTwoCheckIns() throws {
            let app = try Plan.seeded()
            let screen = try Self.body(app)
            #expect(screen.checkIns.map(\.day) == ["2026-12-14", "2026-11-26"])
            #expect(screen.checkIns.map(\.waist) == [85, 86] && screen.checkIns.map(\.shoulders) == [116.5, 116])
            #expect(screen.checkIns.map(\.weight) == [nil, 82])
            #expect(screen.lastCheckIn == LastCheckInView(kind: "thisWeek", day: "2026-12-14"))

            #expect(screen.tape.map(\.field) == ["chest", "waist", "hips", "arm", "thigh"])
            let waist = try #require(screen.tape.first { $0.field == "waist" })
            #expect(waist == TapeReadingView(field: "waist", value: 85, change: -1, good: true))
            // Smaller too, and nobody's good news.
            let hips = try #require(screen.tape.first { $0.field == "hips" })
            #expect(hips == TapeReadingView(field: "hips", value: 93.5, change: -0.5, good: false))

            let line = try #require(screen.waist)
            #expect(line.points.map(\.value) == [86, 85] && line.change == -1 && !line.endsToday && line.points.last?.day == "2026-12-14")
            #expect(line.low == line.marks.first && line.high == line.marks.last && line.low <= 85 && line.high >= 86)

            let proportions = try #require(screen.proportions)
            #expect(proportions.measured && proportions.waist == 85 && proportions.waistChange == -1 && !proportions.ratios.isEmpty)
            let arm = try #require(proportions.sides.first)
            #expect(arm.limb == "Upper arm" && arm.left == 35.6 && arm.right == 37.4)
            #expect(arm.laggingLeft && !arm.laggingRight && proportions.lagging.count == 1 && proportions.lagging.first?.title == nil)

            let ratio = try #require(screen.waistToHeight)
            #expect(ratio.ratio == 85.0 / 180 && ratio.healthy && abs(ratio.fraction - (85.0 / 180 - 0.4) / 0.2) < 1e-9)
        }

        /// Setup's waist in the morning, and the tape that evening: the evening's is the latest, everywhere there's one.
        @Test func ofTwoOnOneDayTheOneSavedLastIsTheLatest() throws {
            typealias Sheet = LiftCoreSuites.MeasurementTests
            let app = try Self.setUp({ $0.waistCm = 90 })
            let new = try Sheet.typed(app, "88", "waistCm", try Sheet.open(app).draft, at: Self.now + 3_600_000)
            try Sheet.save(app, new.draft, at: Self.now + 3_600_000)
            let screen = try Self.body(app, at: Self.now + 3_600_000)
            #expect(screen.checkIns.map(\.waist) == [88, 90])
            #expect(screen.tape == [TapeReadingView(field: "waist", value: 88, change: -2, good: true)])
            #expect(screen.waist?.points.map(\.value) == [90, 88] && screen.waist?.change == -2)
            #expect(screen.proportions?.waist == 88 && screen.waistToHeight?.ratio == 88.0 / 180)

            // The morning's put right is the one saved last.
            let morning = try #require(try Sheet.stored(app).first { $0.waistCm == 90 })
            let right = try Sheet.typed(app, "89", "waistCm", try Sheet.open(app, morning.id).draft, at: Self.now + 7_200_000)
            try Sheet.save(app, right.draft, at: Self.now + 7_200_000)
            #expect(try Self.body(app, at: Self.now + 7_200_000).checkIns.map(\.waist) == [89, 88])
        }

        /// "Up 3 since August" on Body, and this month's on Progress, for the one score.
        @Test func physiquesChangeIsSinceTheLookBack() throws {
            let app = try Plan.seeded()
            _ = try Self.body(app)
            let score = try #require(app.read?.analysis?.physique.score)
            for (month, day, before) in [(8, 20, 7.0), (11, 10, 2)] {
                try app.save([
                    ScoreDayRecord(
                        day: Day(year: 2026, month: month, day: day), scores: [.physique: score - before], updatedAt: Self.date(Self.now))
                ])
            }
            let physique = try #require(try Self.body(app).physique)
            #expect(physique.score == Int(score.rounded()) && physique.fraction == score / 100 && physique.stat == "physique")
            let change = try #require(physique.change)
            let standings = try #require(app.read?.standings)
            #expect(change == standings.physiqueChange.map(ScoreChangeView.init) && change.points == 7 && change.period == "since")
            let shape = try LiftCoreSuites.ProgressScreenTests.shape(app)
            let row = try LiftCoreSuites.ProgressScreenTests.row(shape, "physique")
            #expect(row.line.change?.points == 2 && row.line.score == physique.score)
        }

        @Test func inchesAndPoundsCrossAsInchesAndPounds() throws {
            let app = try Self.setUp(
                {
                    $0.lengthUnit = "inch"
                    $0.weightUnit = "lb"
                },
                [
                    BodyMeasurements(day: Today.december(1), waistCm: 34 * 2.54),
                    BodyMeasurements(day: Today.december(16), weightKg: 80, shouldersCm: 46 * 2.54, waistCm: 33 * 2.54),
                ])
            let screen = try Self.body(app)
            #expect(screen.lengthUnit == "inch" && screen.weightUnit == "lb")
            let row = try #require(screen.checkIns.first)
            let (waist, weight) = (try #require(row.waist), try #require(row.weight))
            #expect(abs(waist - 33) < 1e-9 && abs(weight - 176.37) < 0.01 && abs((row.shoulders ?? 0) - 46) < 1e-9)
            let line = try #require(screen.waist)
            #expect(abs(line.change + 1) < 1e-9 && line.endsToday && line.marks == [33, 33.5, 34])
            #expect(abs((screen.tape.first { $0.field == "waist" }?.change ?? 0) + 1) < 1e-9)
            #expect(abs((screen.proportions?.waistChange ?? 0) + 1) < 1e-9)
            #expect(screen.lastCheckIn == LastCheckInView(kind: "today", day: "2026-12-16"))
        }

        /// Broad enough for the V-taper, and what's beside it says so.
        @Test func anOnTargetRatioSaysSo() throws {
            let app = try Self.setUp({ _ in }, [BodyMeasurements(day: Today.december(10), shouldersCm: 130, waistCm: 76)])
            let ratio = try #require(try Self.proportions(app).ratios.first { $0.label == "Shoulders to waist" })
            #expect(ratio.caption == "onTarget" && ratio.target == nil && ratio.value == 130.0 / 76)
        }

        @Test func targetsOffHaveNoLabel() throws {
            let app = try Self.setUp({ _ in }, [BodyMeasurements(day: Today.december(10), shouldersCm: 116, waistCm: 85)])
            #expect(try Self.proportions(app).targets == "V-taper")
            var settings = try #require(app.read).settings
            settings.proportionTargets = .off
            settings.updatedAt = Self.date(Self.now)
            try app.save([settings])
            let off = try Self.proportions(app)
            #expect(off.targets == nil && off.measured)
        }

        /// What training brings up comes first, and it's what the row on Body counts.
        @Test func aWaistDrivenGapIsListedAfterTheOthers() throws {
            let app = try Self.setUp(
                { _ in }, [BodyMeasurements(day: Today.december(10), neckCm: 41, shouldersCm: 124, waistCm: 88, armCm: 30)])
            let proportions = try Self.proportions(app)
            let physique = try #require(app.read?.analysis?.physique)
            let fat = physique.proportions.filter { $0.cause == .fat }
            try #require(!physique.gaps.isEmpty && !fat.isEmpty)
            #expect(proportions.gaps.map(\.title) == physique.gaps.map(\.region.label) + fat.map(\.rule.label))
            #expect(proportions.toWorkOn == physique.gaps.count && !proportions.autoPrioritiseOff)
            #expect(proportions.gaps.allSatisfy { !$0.finding.isEmpty })
            #expect(
                proportions.ratios.contains { $0.caption == "fatLoss" } && proportions.ratios.contains { $0.caption == "target" && $0.target != nil })

            var settings = try #require(app.read).settings
            settings.autoPrioritise = false
            settings.updatedAt = Self.date(Self.now)
            try app.save([settings])
            #expect(try Self.proportions(app).autoPrioritiseOff)
        }

        @Test func bodyFatSaysWhereItsFrom() throws {
            var tape = BodyMeasurements(day: Today.december(10), weightKg: 80, neckCm: 39, waistCm: 85)
            let estimated = try Self.proportions(try Self.setUp({ _ in }, [tape]))
            #expect(estimated.bodyFat?.source == "tape" && estimated.ffmi?.estimated == true)
            #expect(estimated.ffmi.map { $0.band == $0.band.lowercased() && !$0.band.isEmpty } == true)
            tape.bodyFatPercent = 18.5
            let entered = try Self.proportions(try Self.setUp({ _ in }, [tape]))
            #expect(entered.bodyFat == BodyFatView(percent: 18.5, source: "entered") && entered.ffmi?.estimated == false)
        }

        /// Made even for height, which only shows on somebody who isn't 180 cm.
        @Test func ffmiIsTheOneMadeEvenForHeight() throws {
            let tape = BodyMeasurements(day: Today.december(10), weightKg: 80, bodyFatPercent: 18.5)
            let app = try Self.setUp({ $0.heightCm = 165 }, [tape])
            let ffmi = try #require(try Self.proportions(app).ffmi)
            let lean = 80 * (1 - 0.185) / (1.65 * 1.65)
            #expect(abs(ffmi.value - (lean + 6.3 * (1.8 - 1.65))) < 1e-9)
        }

        /// The page and the tape's sheet can each be the process's first call.
        @Test func theFirstCallClosesAnOldSession() throws {
            let open = BridgeJSON.string(MeasurementRequest(save: false, id: nil, changed: nil, text: nil, draft: nil))
            try Self.expectClosesAnOldSession([
                ("Body", { _ = try Self.body($0, at: $1) }),
                ("the tape", { _ = try $0.measurementJSON(requestJSON: open, nowMillis: $1, zoneID: Today.oslo) }),
            ])
        }

        /// One that isn't a photo at all is counted: nothing has read it.
        @Test func photosAreCountedWithoutReadingThem() throws {
            struct Broken: StoredRecord {
                static var kind: String { ProgressPhoto.kind }
                static var schemaVersion: Int { ProgressPhoto.schemaVersion }
                var id = UUID()
                var updatedAt = BodyScreenTests.date(BodyScreenTests.now)
            }
            let app = try Self.setUp()
            try app.save([ProgressPhoto(day: Today.december(1), pose: .front, jpeg: Data([1]), updatedAt: Self.date(Self.now))])
            try app.save([Broken()])
            #expect(try Self.body(app).photos == 2)
        }
    }
}
