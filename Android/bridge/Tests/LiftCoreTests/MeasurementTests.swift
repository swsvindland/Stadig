import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// A check-in with the tape (`SheetSuite`).
    @Suite("The tape's sheet")
    struct MeasurementTests: SheetSuite {
        @discardableResult
        static func sheet(_ app: LiftApp, _ request: MeasurementRequest, at millis: Int64 = now) throws -> MeasurementScreen {
            try decoded(app.measurementJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static func open(_ app: LiftApp, _ id: UUID? = nil) throws -> MeasurementScreen {
            try sheet(app, MeasurementRequest(save: false, id: id?.uuidString, changed: nil, text: nil, draft: nil))
        }

        static func typed(
            _ app: LiftApp, _ text: String, _ field: String, _ draft: MeasurementDraftView, at millis: Int64 = now
        ) throws -> MeasurementScreen {
            try sheet(app, MeasurementRequest(save: false, id: nil, changed: field, text: text, draft: draft), at: millis)
        }

        @discardableResult
        static func save(_ app: LiftApp, _ draft: MeasurementDraftView, at millis: Int64 = now) throws -> MeasurementScreen {
            try sheet(app, MeasurementRequest(save: true, id: nil, changed: nil, text: nil, draft: draft), at: millis)
        }

        static func field(_ name: String, _ screen: MeasurementScreen) throws -> MeasurementFieldView {
            try #require(screen.fields.first { $0.field == name })
        }

        static func stored(_ app: LiftApp) throws -> [BodyMeasurements] { try app.database.all(MeasurementRecord.self).map(\.measurements) }

        static let id = UUID(uuid: (0x3D, 0x81, 0x6C, 0x0E, 0x52, 0x9B, 0x4A, 0x77, 0x9E, 0x10, 0x64, 0x2F, 0x8A, 0xB3, 0xC5, 0xD1))

        /// A value in every field there is, and a note, which the sheet has no field for.
        static let full: BodyMeasurements = {
            var measurements = BodyMeasurements(id: id, day: Today.december(10), note: "Before breakfast")
            for (index, field) in MeasurementField.allCases.enumerated() { measurements[keyPath: field.path] = 30.05 + Double(index) }
            return measurements
        }()

        static func kept(_ measurements: BodyMeasurements = full, _ units: (inout OnboardingAnswers) -> Void = { _ in }) throws -> LiftApp {
            try BodyScreenTests.setUp(units, [measurements])
        }

        /// A size `BodyMeasurements` gained and the sheet doesn't know would be lost to nobody's notice.
        @Test func theSheetHasEverySizeThereIs() throws {
            let json = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(Self.full))
            let keys = Set(try #require(json as? [String: Any]).keys)
            #expect(Set(MeasurementField.allCases.map(\.rawValue)) == keys.subtracting(["id", "day", "note"]))
        }

        @Test func aNewOneOpensOnToday() throws {
            let app = try BodyScreenTests.setUp()
            let sheet = try Self.open(app)
            #expect(sheet.isNew && sheet.draft.day == "2026-12-16" && sheet.latestDay == "2026-12-16" && sheet.draft.values.isEmpty)
            #expect(UUID(uuidString: sheet.draft.id) != nil && !sheet.canSave && sheet.refusedNews == 0 && sheet.done == nil)
            // Without those from before both sides were measured.
            #expect(sheet.fields.map(\.field) == MeasurementField.allCases.filter { !$0.isUnsided }.map(\.rawValue))
            #expect(sheet.fields.count == 15 && sheet.fields.allSatisfy { $0.value == nil && !$0.refused })
            #expect(sheet.lengthUnit == "cm" && sheet.weightUnit == "kg")
            #expect(try Self.stored(app).isEmpty)
        }

        /// The whole record, but for the one size and when it was made.
        @Test func oneSizeChangedLeavesTheRest() throws {
            let app = try Self.kept()
            let sheet = try Self.open(app, Self.id)
            #expect(!sheet.isNew && sheet.canSave && sheet.draft.day == "2026-12-10" && sheet.fields.count == 18)
            let saved = try Self.save(app, try Self.typed(app, "104,2", "chestCm", sheet.draft).draft)
            #expect(saved.done?.revision == app.revision)
            var expected = Self.full
            expected.chestCm = 104.2
            #expect(try Self.stored(app) == [expected])
        }

        /// 85.55 cm shows as 85.6. It isn't rounded by a save, nor by its own field's number coming back.
        @Test func anUntouchedFieldKeepsItsCentimetres() throws {
            let app = try Self.kept(BodyMeasurements(id: Self.id, day: Today.december(10), waistCm: 85.55))
            let sheet = try Self.open(app, Self.id)
            #expect(try Self.field("waistCm", sheet).value == 85.6)
            let same = try Self.typed(app, "85.6", "waistCm", sheet.draft)
            #expect(same.draft == sheet.draft)
            try Self.save(app, try Self.typed(app, "104", "chestCm", same.draft).draft)
            let kept = try #require(try Self.stored(app).first)
            #expect(kept.waistCm == 85.55 && kept.chestCm == 104)
            #expect(try Self.field("waistCm", try Self.typed(app, "85.5", "waistCm", sheet.draft)).value == 85.5)
        }

        @Test(arguments: ["85,5", "٨٥٫٥", "85.5", " 85,5 "]) func aCommaAndArabicDigitsRead(_ text: String) throws {
            let app = try BodyScreenTests.setUp()
            let sheet = try Self.typed(app, text, "waistCm", try Self.open(app).draft)
            #expect(sheet.draft.values == ["waistCm": 85.5] && sheet.canSave && sheet.refusedNews == 0)
        }

        @Test func poundsAndInchesThereAndBack() throws {
            let app = try BodyScreenTests.setUp {
                $0.lengthUnit = "inch"
                $0.weightUnit = "lb"
            }
            var sheet = try Self.typed(app, "33.5", "waistCm", try Self.open(app).draft)
            sheet = try Self.typed(app, "176.4", "weightKg", sheet.draft)
            sheet = try Self.typed(app, "18.5", "bodyFatPercent", sheet.draft)
            #expect(sheet.lengthUnit == "inch" && sheet.weightUnit == "lb")
            for (field, shown) in [("waistCm", 33.5), ("weightKg", 176.4), ("bodyFatPercent", 18.5)] {
                #expect(try Self.field(field, sheet).value == shown)
            }
            try Self.save(app, sheet.draft)
            let kept = try #require(try Self.stored(app).first)
            #expect(kept.waistCm == 33.5 * 2.54 && abs((kept.weightKg ?? 0) - 80.01) < 0.01 && kept.bodyFatPercent == 18.5)
            let again = try Self.open(app, kept.id)
            #expect(again.fields == sheet.fields)
            #expect(again.draft.day == sheet.draft.day && again.draft.values == sheet.draft.values)
        }

        @Test func clearingAFieldRemovesIt() throws {
            let app = try Self.kept()
            let sheet = try Self.typed(app, " ", "neckCm", try Self.open(app, Self.id).draft)
            #expect(try Self.field("neckCm", sheet).value == nil && sheet.draft.values["neckCm"] == nil)
            try Self.save(app, sheet.draft)
            var expected = Self.full
            expected.neckCm = nil
            #expect(try Self.stored(app) == [expected])
        }

        /// The first Save says so and saves nothing, the size it was still in its field; the next takes what shows. A good one beside it is
        /// kept all along.
        @Test(arguments: ["8x", "0", "-3", "1200", "1,2,3"]) func aRefusedSizeHoldsTheFirstSave(_ text: String) throws {
            let app = try Self.kept(BodyMeasurements(id: Self.id, day: Today.december(10), waistCm: 85))
            var sheet = try Self.typed(app, "104", "chestCm", try Self.open(app, Self.id).draft)
            sheet = try Self.typed(app, text, "waistCm", sheet.draft)
            let refused = try Self.field("waistCm", sheet)
            #expect(refused.refused && refused.value == 85 && sheet.refusedNews == 1 && sheet.canSave)
            #expect(try !Self.field("chestCm", sheet).refused && Self.field("chestCm", sheet).value == 104)

            let held = try Self.save(app, sheet.draft, at: Self.now + 5000)
            #expect(held.done == nil && held.refusedNews == 2 && held.draft == sheet.draft)
            #expect(try Self.stored(app).map(\.chestCm) == [nil])

            let saved = try Self.save(app, held.draft, at: Self.now + 10_000)
            #expect(saved.done != nil)
            let kept = try #require(try Self.stored(app).first)
            #expect(kept.waistCm == 85 && kept.chestCm == 104)
        }

        /// What a record is read back without is refused, and nothing else is: a size that was taken and is gone when the check-in is opened
        /// again was lost without a word. The check-in has every size: the sheet has a row for one with no side only then.
        @Test func whatIsRefusedIsWhatIsReadAsNone() throws {
            let app = try Self.kept()
            let draft = try Self.open(app, Self.id).draft
            var refusals = 0
            for field in MeasurementField.allCases {
                for text in ["0", "0.4", "0.9", "1", "1.1", "18.5", "99.9", "100", "100.1", "185", "999.9", "1000", "1000.1", "8500"] {
                    let number = try #require(Double(text))
                    var typed = BodyMeasurements(day: Today.december(16))
                    typed[keyPath: field.path] = number
                    let read = try JSONDecoder().decode(BodyMeasurements.self, from: JSONEncoder().encode(typed))[keyPath: field.path]
                    let answer = try Self.field(field.rawValue, try Self.typed(app, text, field.rawValue, draft))
                    #expect(answer.refused == (read == nil), "\(field) \(text)")
                    if read == nil { refusals += 1 } else { #expect(answer.value == read, "\(field) \(text)") }
                }
            }
            // Three are under one. Two are past a thousand, for each size and the weight; six past a hundred, for the body fat.
            #expect(refusals == (MeasurementField.allCases.count - 1) * 5 + 9)
        }

        @Test func typedAgainItsFine() throws {
            let app = try BodyScreenTests.setUp()
            var sheet = try Self.typed(app, "8x", "waistCm", try Self.open(app).draft)
            #expect(try Self.field("waistCm", sheet).refused && !sheet.canSave)
            sheet = try Self.typed(app, "85", "waistCm", sheet.draft)
            #expect(try !Self.field("waistCm", sheet).refused)
            #expect(try Self.save(app, sheet.draft, at: Self.now + 5000).done != nil)
        }

        /// Put right along with a Save that then failed: the next one isn't held for the number it was.
        @Test func aSaveThatFailedIsntHeldAgain() throws {
            let app = try BodyScreenTests.setUp()
            let sheet = try Self.typed(app, "8x", "waistCm", try Self.open(app).draft)
            app.database.nextCommitFailure = RecordAnswerTests.diskFull
            let right = MeasurementRequest(save: true, id: nil, changed: "waistCm", text: "85", draft: sheet.draft)
            #expect(throws: LiftCoreError.self) { try Self.sheet(app, right, at: Self.now + 5000) }
            #expect(try Self.stored(app).isEmpty)
            let draft = Self.with(sheet.draft) { $0.values["waistCm"] = 85 }
            #expect(try Self.save(app, draft, at: Self.now + 10_000).done != nil)
            #expect(try Self.stored(app).map(\.waistCm) == [85])
        }

        /// What was refused is that sheet's: another one, or the same opened again, has none of it.
        @Test func anotherCheckInHasNoneOfIt() throws {
            let app = try Self.kept()
            let other = try Self.typed(app, "85", "waistCm", try Self.open(app).draft).draft
            _ = try Self.typed(app, "8x", "waistCm", try Self.open(app, Self.id).draft)
            #expect(try Self.save(app, other).done != nil)
            _ = try Self.typed(app, "8x", "waistCm", try Self.open(app, Self.id).draft)
            let again = try Self.open(app, Self.id)
            #expect(again.fields.allSatisfy { !$0.refused } && again.refusedNews == 0)
            #expect(try Self.save(app, again.draft).done != nil)
        }

        /// Saved, and the same Save again, as when the first's answer never arrived.
        @Test func savingTwiceKeepsOneRow() throws {
            let app = try BodyScreenTests.setUp()
            let draft = try Self.typed(app, "85", "waistCm", try Self.open(app).draft).draft
            try Self.save(app, draft)
            let revision = app.revision
            #expect(try Self.save(app, draft, at: Self.now + 1000).done?.revision == revision, "nothing is written for it")
            #expect(try Self.stored(app).map(\.id.uuidString) == [draft.id])
        }

        @Test func anEmptyOneCantSave() throws {
            let app = try BodyScreenTests.setUp()
            let (sheet, revision) = (try Self.open(app), app.revision)
            let saved = try Self.save(app, sheet.draft)
            #expect(saved.done == nil && !saved.canSave && app.revision == revision)
            #expect(try Self.stored(app).isEmpty)
        }

        /// The day moves back and not ahead: past midnight where the phone was, say.
        @Test func aDayAheadIsToday() throws {
            let app = try BodyScreenTests.setUp()
            let draft = try Self.typed(app, "85", "waistCm", try Self.open(app).draft).draft
            let ahead = try Self.save(app, Self.with(draft) { $0.day = "2026-12-17" })
            #expect(ahead.draft.day == "2026-12-16")
            #expect(try Self.stored(app).map(\.day) == [Today.december(16)])
            #expect(try Self.save(app, Self.with(draft) { $0.day = "2026-12-01" }).draft.day == "2026-12-01")
            #expect(try Self.stored(app).map(\.day) == [Today.december(1)])
        }

        /// Kept in Tokyo on the 17th, and opened further west while it's the 16th here. Its day isn't one that was picked now: it stays, with
        /// nothing typed and with something.
        @Test func aCheckInKeptAheadKeepsItsDay() throws {
            let tomorrow = BodyMeasurements(id: Self.id, day: Today.december(17), waistCm: 85)
            let app = try Self.kept(tomorrow)
            let (sheet, revision) = (try Self.open(app, Self.id), app.revision)
            #expect(sheet.draft.day == "2026-12-17" && sheet.latestDay == "2026-12-16")
            let untouched = try Self.save(app, sheet.draft)
            #expect(untouched.done != nil && untouched.draft == sheet.draft && app.revision == revision)
            #expect(try Self.stored(app) == [tomorrow])
            try Self.save(app, try Self.typed(app, "104", "chestCm", sheet.draft).draft)
            #expect(try Self.stored(app).map(\.day) == [Today.december(17)] && Self.stored(app).map(\.chestCm) == [104])
            // One further ahead that's picked is today.
            #expect(try Self.save(app, Self.with(sheet.draft) { $0.day = "2026-12-18" }).draft.day == "2026-12-16")
        }

        /// The name a field goes by is the size it's stored as: each typed in a sheet of its own, and the record has that one alone.
        @Test func eachFieldIsTheSizeItsNamed() throws {
            let app = try BodyScreenTests.setUp()
            for field in MeasurementField.allCases {
                // A new one has no row for a size without a side. With a value it does, as when its check-in was deleted under the sheet.
                let sheet = try Self.typed(app, "31", field.rawValue, try Self.open(app).draft)
                #expect(try Self.field(field.rawValue, sheet).value != nil)
                try Self.save(app, sheet.draft)
                let kept = try #require(try Self.stored(app).first { $0.id.uuidString == sheet.draft.id })
                let json = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(kept)) as? [String: Any]
                #expect(json?.filter { !["id", "day", "note"].contains($0.key) } as? [String: Double] == [field.rawValue: 31])
            }
        }

        @Test func anOldUnsidedArmStays() throws {
            let app = try Self.kept(BodyMeasurements(id: Self.id, day: Today.december(10), waistCm: 85, armCm: 36.5, armLeftCm: nil))
            let sheet = try Self.open(app, Self.id)
            #expect(try Self.field("armCm", sheet).value == 36.5 && sheet.fields.count == 16)
            try Self.save(app, try Self.typed(app, "84", "waistCm", sheet.draft).draft)
            #expect(try Self.stored(app).first?.armCm == 36.5)
            // Emptied, its row stays for a slip to be typed again, until that's saved.
            let emptied = try Self.typed(app, "", "armCm", sheet.draft)
            #expect(try Self.field("armCm", emptied).value == nil && emptied.fields.count == 16)
            #expect(try Self.field("armCm", try Self.typed(app, "37", "armCm", emptied.draft)).value == 37)
            try Self.save(app, emptied.draft)
            #expect(try Self.open(app, Self.id).fields.count == 15)
        }

        /// A Save sent before the delete was answered: the delete stands, with its Undo. It stands as well once that's gone, as it is when
        /// the app has been started again.
        @Test(arguments: [true, false]) func aSaveAfterItsDeleteDoesntBringItBack(held: Bool) throws {
            let app = try Self.kept()
            let draft = try Self.open(app, Self.id).draft
            #expect(try RecordAnswerTests.ask(app, "delete", "measurement", Self.id).done)
            if !held { app.lastDeleted = LiftApp.LastDeleted() }
            let late = try Self.save(app, draft, at: Self.now + 1000)
            #expect(late.done != nil)
            #expect(try Self.stored(app).isEmpty)
            #expect(try RecordAnswerTests.ask(app, "undo", "measurement", Self.id, at: Self.now + 2000).done == held)
            #expect(try Self.stored(app) == (held ? [Self.full] : []))
        }

        /// Changes the check-in as another device does while its sheet is open, and this one has read it.
        static func elsewhere(_ app: LiftApp, _ change: (inout BodyMeasurements) -> Void) throws {
            try app.save([MeasurementRecord(try changed(app, change), updatedAt: date(now + 60_000))])
        }

        static func changed(_ app: LiftApp, _ change: (inout BodyMeasurements) -> Void) throws -> BodyMeasurements {
            var copy = try #require(try stored(app).first)
            change(&copy)
            return copy
        }

        /// The size that was typed goes in, and everything that was changed elsewhere stays.
        @Test func aSaveChangesWhatWasTypedAlone() throws {
            let app = try Self.kept()
            let typed = try Self.typed(app, "84", "waistCm", try Self.open(app, Self.id).draft).draft
            try Self.elsewhere(app) {
                $0.day = Today.december(9)
                $0.chestCm = 111
                $0.neckCm = nil
                $0.note = "After breakfast"
            }
            let expected = try Self.changed(app) { $0.waistCm = 84 }
            #expect(try Self.save(app, typed, at: Self.now + 120_000).done != nil)
            #expect(try Self.stored(app) == [expected])
        }

        /// The day is a field like the others, and so is a size that was emptied.
        @Test func aPickedDayAndAnEmptiedSizeAreChangesToo() throws {
            let app = try Self.kept()
            let emptied = try Self.typed(app, "", "chestCm", try Self.open(app, Self.id).draft).draft
            try Self.elsewhere(app) {
                $0.day = Today.december(9)
                $0.chestCm = 111
                $0.waistCm = 84
            }
            let expected = try Self.changed(app) {
                $0.day = Today.december(8)
                $0.chestCm = nil
            }
            try Self.save(app, Self.with(emptied) { $0.day = "2026-12-08" }, at: Self.now + 120_000)
            #expect(try Self.stored(app) == [expected])
        }

        /// Nor is anything written for a size that was typed and is as the sheet opened on it.
        @Test func nothingTypedWritesNothing() throws {
            let app = try Self.kept(BodyMeasurements(id: Self.id, day: Today.december(10), waistCm: 85))
            let opened = try Self.open(app, Self.id).draft
            try Self.elsewhere(app) { $0.waistCm = 84 }
            let (there, revision) = (try Self.stored(app), app.revision)
            #expect(try Self.save(app, opened, at: Self.now + 120_000).done != nil)
            let typed = try Self.typed(app, "86", "waistCm", opened).draft
            let back = try Self.typed(app, "85", "waistCm", typed).draft
            #expect(typed != opened && back == opened)
            #expect(try Self.save(app, back, at: Self.now + 121_000).done != nil)
            #expect(try Self.stored(app) == there && app.revision == revision)
        }

        /// One this handle hasn't read refuses the first Save, as the store has a newer copy. The next goes over that.
        @Test func aCopyNobodyReadIsKeptTheNextTime() throws {
            let app = try Self.kept()
            let typed = try Self.typed(app, "84", "waistCm", try Self.open(app, Self.id).draft).draft
            let there = try Self.changed(app) { $0.chestCm = 111 }
            try app.database.save([MeasurementRecord(there, updatedAt: Self.date(Self.now + 60_000))])
            #expect(throws: LiftCoreError.self) { try Self.save(app, typed, at: Self.now + 1000) }
            #expect(try Self.stored(app) == [there])
            let expected = try Self.changed(app) { $0.waistCm = 84 }
            #expect(try Self.save(app, typed, at: Self.now + 2000).done != nil)
            #expect(try Self.stored(app) == [expected])
        }

        /// A Save landed and its answer was lost, so it's sent again as it was. What was changed elsewhere stays the second time too.
        @Test func theSameSaveTwicePutsNothingBack() throws {
            let app = try Self.kept()
            let typed = try Self.typed(app, "84", "waistCm", try Self.open(app, Self.id).draft).draft
            try Self.elsewhere(app) { $0.chestCm = 111 }
            let expected = try Self.changed(app) { $0.waistCm = 84 }
            try Self.save(app, typed, at: Self.now + 120_000)
            #expect(try Self.stored(app) == [expected])
            let revision = app.revision
            #expect(try Self.save(app, typed, at: Self.now + 121_000).done != nil)
            #expect(try Self.stored(app) == [expected] && app.revision == revision)
        }

        /// Two sheets were opened on it before either was saved: the second leaves what the first saved.
        @Test func theSecondOfTwoSheetsLeavesTheFirsts() throws {
            let app = try Self.kept()
            let (one, other) = (try Self.open(app, Self.id).draft, try Self.open(app, Self.id).draft)
            try Self.save(app, try Self.typed(app, "84", "waistCm", one).draft)
            try Self.save(app, try Self.typed(app, "111", "chestCm", other).draft, at: Self.now + 1000)
            var expected = Self.full
            (expected.waistCm, expected.chestCm) = (84, 111)
            #expect(try Self.stored(app) == [expected])
        }

        /// A field shows one decimal of what's kept. That number typed again, after another, is the size it was, to its last digit.
        @Test(arguments: [
            ("waistCm", false, 85.55, 85.6), ("waistCm", true, 85.55, 33.7), ("weightKg", false, 82.46, 82.5), ("weightKg", true, 82.46, 181.8),
            ("bodyFatPercent", false, 17.24, 17.2),
        ]) func aNumberPutBackAsItWasShownIsTheSizeItWas(name: String, imperial: Bool, kept: Double, shown: Double) throws {
            var full = Self.full
            full[keyPath: try #require(MeasurementField(rawValue: name)).path] = kept
            let app = try Self.kept(full) { if imperial { ($0.lengthUnit, $0.weightUnit) = ("inch", "lb") } }
            let opened = try Self.open(app, Self.id)
            #expect(try Self.field(name, opened).value == shown)
            let (typed, revision) = (try Self.typed(app, "31", name, opened.draft).draft, app.revision)
            #expect(typed != opened.draft)
            let back = try Self.typed(app, "\(shown)", name, typed).draft
            #expect(back == opened.draft)
            #expect(try Self.save(app, back).done != nil)
            #expect(try Self.stored(app) == [full] && app.revision == revision)
        }

        /// What the sheet still shows was taken away elsewhere, and the rest was emptied here: a check-in of nothing isn't kept.
        @Test func aCheckInIsntLeftWithNothing() throws {
            let app = try Self.kept(BodyMeasurements(id: Self.id, day: Today.december(10), chestCm: 104, waistCm: 85))
            let emptied = try Self.typed(app, "", "waistCm", try Self.open(app, Self.id).draft).draft
            try Self.elsewhere(app) { $0.chestCm = nil }
            let (there, revision) = (try Self.stored(app), app.revision)
            #expect(try Self.save(app, emptied, at: Self.now + 120_000).done != nil)
            #expect(try Self.stored(app) == there && app.revision == revision)
        }

        /// The words go into the log, which has nobody's sizes in it.
        @Test func aSizeNobodyKnowsIsRefusedByItsNameAlone() throws {
            let app = try BodyScreenTests.setUp()
            let draft = Self.with(try Self.open(app).draft) { $0.values["wristCm"] = 17.5 }
            #expect(throws: LiftCoreError.invalidRequest("Not a size of the tape's: 'wristCm'")) { try Self.save(app, draft) }
        }

        @Test func aFailedSaveSaysSoAndIsTriedAgain() throws {
            let app = try BodyScreenTests.setUp()
            let draft = try Self.typed(app, "85", "waistCm", try Self.open(app).draft).draft
            app.database.nextCommitFailure = RecordAnswerTests.diskFull
            #expect(throws: LiftCoreError.self) { try Self.save(app, draft) }
            #expect(try Self.stored(app).isEmpty)
            #expect(try Self.save(app, draft).done != nil)
        }

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let app = try Self.kept()
            let draft = try Self.open(app, Self.id).draft
            func send(_ request: MeasurementRequest) -> () throws -> Void { { try Self.sheet(app, request) } }
            func request(
                save: Bool = false, id: String? = nil, changed: String? = nil, text: String? = nil, _ draft: MeasurementDraftView?
            ) -> MeasurementRequest { MeasurementRequest(save: save, id: id, changed: changed, text: text, draft: draft) }
            try Self.expectInvalid(
                app,
                [
                    ("a save of nothing", send(request(save: true, nil))), ("a size of nothing", send(request(changed: "waistCm", text: "8", nil))),
                    ("one that isn't there", send(request(id: UUID().uuidString, nil))), ("not an id", send(request(id: "x", nil))),
                    ("no such size", send(request(changed: "wristCm", text: "17", draft))),
                    ("a size without its text", send(request(changed: "waistCm", draft))),
                    ("not a day", send(request(Self.with(draft) { $0.day = "yesterday" }))),
                    ("a size nobody knows", send(request(Self.with(draft) { $0.values["wristCm"] = 17 }))),
                    ("one it opened on", send(request(Self.with(draft) { $0.opened?.values["wristCm"] = 17 }))),
                ])
        }
    }
}
