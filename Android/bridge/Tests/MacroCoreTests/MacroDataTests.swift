import BridgeSupport
import FoodLogging
import Foundation
import MealPlanner
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// Backups, CSV files and a debug build's erase as a test asks for them.
enum HandData {
    typealias MacroAppTests = MacroCoreSuites.MacroAppTests

    static let oslo = "Europe/Oslo"

    /// Noon on Thursday, October 22, 2026 in Oslo: the week the golden backups are of.
    static let october: Int64 = 1_792_663_200_000

    /// One of the two backups that MealPlanner's tests keep, of 47 records.
    static func golden(_ name: String = "ios") -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Packages/MealPlanner/Tests/MealPlannerTests/Fixtures/Backups/\(name).macrobackup")
    }

    static func backup(_ app: MacroApp, in folder: URL, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroBackupMade {
        try HandLog.decode(app.makeBackupJSON(folder: folder.path, nowMillis: millis, zoneID: zone))
    }

    @discardableResult
    static func restore(
        _ app: MacroApp, _ file: URL = golden(), at millis: Int64 = october, zone: String = oslo
    ) throws -> MacroRestoreAnswer {
        try HandLog.decode(app.restoreBackupJSON(path: file.path, nowMillis: millis, zoneID: zone))
    }

    /// Brings what `other` has into `app`, as a file made of it would.
    @discardableResult
    static func restore(
        _ app: MacroApp, from other: MacroApp, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroRestoreAnswer {
        try inAFolder { folder in
            try restore(app, URL(fileURLWithPath: backup(other, in: folder, at: millis, zone: zone).path), at: millis, zone: zone)
        }
    }

    static func csv(_ app: MacroApp, in folder: URL, at millis: Int64 = HandLog.now) throws -> [MacroCSVFile] {
        let made: MacroCSVMade = try HandLog.decode(app.makeCSVJSON(folder: folder.path, nowMillis: millis, zoneID: HandLog.newYork))
        return made.files
    }

    static func erase(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroAppStatus {
        try HandLog.decode(app.debugErase(nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func today(_ app: MacroApp, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroTodayScreen {
        try HandLog.decode(app.todayJSON(nowMillis: millis, zoneID: zone))
    }

    /// The whole store, as a backup has it.
    static func contents(_ app: MacroApp) throws -> Data { try app.database.exportBackup(app: .macroTrack, created: MacroAppTests.date(0)) }

    static func inAFolder<Result>(_ work: (URL) throws -> Result) throws -> Result {
        let folder = FileManager.default.temporaryDirectory.appending(path: "stadig-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try work(folder)
    }

    static func expectStorage(_ call: () throws -> Void) {
        let error = #expect(throws: MacroCoreError.self) { try call() }
        guard case .storage(let message) = error else {
            Issue.record("It was \(String(describing: error))")
            return
        }
        #expect(!message.contains("/"), "a file's name is the person's own")
    }
}

extension MacroCoreSuites {
    /// Backups made and restored, the CSV files and a debug build's erase. What a restore merges is SystemRecords', and every kind of record
    /// coming through it MealPlanner's, with tests of their own: these are that what's here before isn't mixed up with what's here after.
    @Suite("Macro's backups and exports")
    struct MacroDataTests {
        // MARK: Making one

        @Test func theBackupIsTheStoresBytes() throws {
            let app = try HandLog.app([HandLog.food("Oats", 400, at: HandLog.at(8))])
            let before = app.revision
            try HandData.inAFolder { folder throws in
                // One that isn't there yet.
                let place = folder.appending(path: "share/backup")
                let made = try HandData.backup(app, in: place)
                #expect(made.name == "Stadig Macro 2026-12-14.macrobackup" && made.path == place.appending(path: made.name).path)
                let file = try Data(contentsOf: URL(fileURLWithPath: made.path))
                #expect(try file == app.database.exportBackup(app: .macroTrack, created: MacroAppTests.date(HandLog.now)))
                #expect(try made.bytes == file.count && made.records == BackupFile(data: file).records.count { !$0.deleted } && made.records > 3)
                #expect(try BackupFile(data: file).shared.isEmpty)
                #expect(try FileManager.default.contentsOfDirectory(atPath: place.path) == [made.name])
            }
            #expect(app.revision == before)
        }

        @Test func theNameIsTheDayInTheZone() throws {
            let app = try HandLog.app()
            // 23:30 on the 14th in UTC, and a day further on in Kiritimati.
            let late = HandLog.at(18, 30)
            try HandData.inAFolder { folder throws in
                for (zone, day) in [("UTC", 14), ("Pacific/Kiritimati", 15)] {
                    #expect(try HandData.backup(app, in: folder, at: late, zone: zone).name == "Stadig Macro 2026-12-\(day).macrobackup")
                }
            }
        }

        @Test func aFolderThatCantBeWrittenIsStorage() throws {
            let app = try HandLog.app()
            try HandData.inAFolder { folder throws in
                // Under a file, where nobody can make one.
                let file = folder.appending(path: "a file")
                try Data("mine".utf8).write(to: file)
                HandData.expectStorage { _ = try HandData.backup(app, in: file.appending(path: "backup")) }
                HandData.expectStorage { _ = try HandData.csv(app, in: file) }
                // A folder has the backup's name.
                try FileManager.default.createDirectory(
                    at: folder.appending(path: "Stadig Macro 2026-12-14.macrobackup/in the way"), withIntermediateDirectories: true)
                HandData.expectStorage { _ = try HandData.backup(app, in: folder) }
                #expect(try Data(contentsOf: file) == Data("mine".utf8))
            }
            #expect(try HandLog.settle(app).onboarded)
        }

        // MARK: Restoring one

        /// The iPhone's, and the one written here from it: what the person had is what the pages say, by value.
        @Test(arguments: ["ios", "android"]) func iPhonesGoldenBackupRestores(file: String) throws {
            let (now, zone) = (HandData.october, HandData.oslo)
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let answer = try HandData.restore(app, HandData.golden(file))
            #expect(answer.refused == nil && answer.records == 47 && answer.status?.onboarded == true)
            #expect(try answer.status == app.status(HandLog.moment(now, zone: zone)))

            // The log, with the day's own food in it.
            let foods = try HandLog.stored(app)
            #expect(
                foods.count == 10
                    && foods.map(\.day.iso) == [
                        "2026-10-19", "2026-10-19", "2026-10-19", "2026-10-19", "2026-10-20", "2026-10-20", "2026-10-20", "2026-10-21", "2026-10-21",
                        "2026-10-22",
                    ])
            let day = try HandLog.day(app, at: now, zone: zone)
            #expect(!day.items.isEmpty)
            #expect(try app.database.all(SavedMeal.self).map(\.name) == ["Frokost på hytta ⛺️"])

            // Their own food, the two they put right and the two they starred.
            let own = try app.database.all(CustomFoodRecord.self).map(\.food).sorted { $0.name < $1.name }
            #expect(own.map(\.name) == [#"Knekkebrød "med alt" fra Ålesund"#, "Kullsyrevann med lime 🫧"] && own.map(\.nutrients.kcal) == [418, 0])
            let right = try app.database.all(FoodCorrection.self).sorted { $0.food.id < $1.food.id }
            #expect(right.map(\.food.id) == ["off:02900004711033", "usda:173904"] && right.map(\.food.nutrients.kcal) == [62, 375])
            #expect(try app.database.all(FavoriteRecord.self).map(\.foodID).sorted() == ["off:02900004711033", "usda:173944"])
            #expect(app.records?.own.favorites == ["off:02900004711033", "usda:173944"])

            // The person, their settings, the plan they're on and what they weighed.
            let monday = Day(year: 2026, month: 10, day: 19)
            let profile = try #require(app.records?.profile)
            #expect(profile.heightCm == 182.5 && profile.birthYear == 1988 && profile.sex == .male)
            #expect(app.records?.settings.assessmentStart == monday.adding(days: -100))
            #expect(try app.records?.settings == MacroReading.settings(app.database.all(MacroSettings.self)))
            #expect(app.records?.plan != nil)
            #expect(try HandPlan.plan(app, at: now, zone: zone).phase != nil)
            #expect(try app.database.all(WeighIn.self).filter { !$0.excluded }.map(\.kg).sorted() == [86.15, 86.4])
            #expect(try app.database.all(MealPlan.self).count == 2)
            let scored = try #require(app.database.all(ScoreDayRecord.self).first { $0.scores[.vitality] == 71.5 })
            #expect(scored.scores[.physique] == 64 && scored.scores[.discipline] == 88.25)
        }

        /// Made again from what's restored, it's the same file. Once a page has been read there's more in it: what's written then is the day's
        /// scores, and nothing that came with the backup is changed by it.
        @Test(arguments: ["ios", "android"]) func whatsMadeAgainIsTheSameFile(file: String) throws {
            let (made, zone): (Int64, String) = (1_794_000_000_000, HandData.oslo)
            let android = try Data(contentsOf: HandData.golden("android"))
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try app.database.importBackup(Data(contentsOf: HandData.golden(file)), app: .macroTrack)
            try HandData.inAFolder { folder throws in
                #expect(try Data(contentsOf: URL(fileURLWithPath: HandData.backup(app, in: folder, at: made, zone: zone).path)) == android)
            }
            let phone = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try HandData.restore(phone, HandData.golden(file))
            let came = try BackupFile(data: android).records
            let now = try BackupFile(data: HandData.contents(phone)).records
            for record in came {
                #expect(
                    now.contains { RecordVersion($0) == RecordVersion(record) && ($0.kind, $0.uuid) == (record.kind, record.uuid) }, "\(record.kind)")
            }
            let added = now.filter { new in !came.contains { $0.kind == new.kind && $0.uuid == new.uuid } }
            #expect(added.allSatisfy { [ScoreDayRecord.kind, CheckIn.kind].contains($0.kind) }, "\(added.map(\.kind))")
        }

        @Test func aRestoreMovesTheRevisionOnce() throws {
            let app = try HandLog.app()
            let before = try HandLog.settle(app).revision
            #expect(try HandData.restore(app).status?.revision == before + 1)
            let again = try HandData.restore(app)
            #expect(again.records == 0 && again.refused == nil && again.status?.revision == before + 2)
        }

        /// Made on one phone and restored on another, it's the same person.
        @Test func whatIsMadeHereRestoresHere() throws {
            let app = try HandPlan.cutting(own: true)
            try HandSettings.change(app, HandSettings.allMacros(false))
            // What a page works out and keeps, the day's scores, is in the file then.
            let today = try HandData.today(app)
            let phone = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(try HandData.restore(phone, from: app).status?.onboarded == true)
            #expect(try HandData.contents(phone) == HandData.contents(app))
            #expect(try HandData.today(phone) == today)
        }

        /// The way in for somebody with a new phone. A page of setup that was open finishes late, and none of what's in it is theirs.
        @Test func aRestoreOnTheWelcomeIsSetUp() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(try !HandLog.settle(app).onboarded)
            let status = try #require(try HandData.restore(app).status)
            #expect(status.onboarded)
            let before = try HandData.contents(app)
            #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandData.october + 1_000, zone: HandData.oslo).onboarded)
            #expect(try HandData.contents(app) == before)
        }

        /// Its settings are saved and its weigh-in isn't, when the person comes in with a backup.
        @Test func aSetupHalfDoneIsntFinishedOverARestore() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            app.breakWrites(of: WeighIn.self)
            #expect(throws: MacroCoreError.self) { try MacroAppTests.finish(app, MacroAppTests.answers, HandData.october - 60_000) }
            app.mend()
            let status = try #require(try HandData.restore(app).status)
            #expect(status.onboarded)
            let before = try HandData.contents(app)
            #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandData.october + 1_000, zone: HandData.oslo).onboarded)
            #expect(try HandData.contents(app) == before)
        }

        /// Somebody who only ever logged, or whose setup isn't in the file: the food comes in, and setup goes on from there.
        @Test func aBackupWithoutASetupLeavesTheWelcome() throws {
            let other = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try other.database.save([HandLog.food("Oats", 400, at: HandLog.at(8))])
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let answer = try HandData.restore(app, from: other)
            #expect(answer.refused == nil && answer.records == 1 && answer.status?.onboarded == false)
            #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandLog.now + 1_000).onboarded)
            #expect(try HandLog.stored(app).map(\.name) == ["Oats"])
        }

        // MARK: What was here before it

        /// An Undo holds the food as it was, and would lay it over what came in.
        @Test func aRestoreDropsTheUndos() throws {
            let oats = HandLog.food("Oats", 400, at: HandLog.at(8))
            let app = try HandLog.app([oats])
            let token = try HandLog.delete(app, [oats.id.uuidString]).undo
            try HandData.restore(app, from: HandLog.app())
            let before = try HandData.contents(app)
            #expect(try HandLog.undo(app, token).kind != "undone")
            #expect(try HandData.contents(app) == before && HandLog.stored(app).isEmpty)
        }

        /// The answer to a tap was lost, and the same is sent again once the backup is in. What it logged is there still.
        @Test func aLostAnswerFromBeforeARestoreStillSaysSo() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let action = UUID().uuidString
            let logged = try HandLog.send(app, "banana", action: action)
            #expect(logged.receipt.kind == "logged")
            try HandData.restore(app, from: HandLog.app())
            #expect(try HandLog.stored(app).count == 1)
            #expect(try HandLog.send(app, "banana", action: action).receipt.kind == "logged")
            #expect(try HandLog.stored(app).count == 1, "logged once")
        }

        /// Try again on a food that wasn't saved would log it at the numbers of before. It's too late for it, and the person is told.
        @Test func theFoodThatWasntSavedIsLetGo() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "banana", action: action) }
            try HandData.restore(app, from: HandLog.app())
            #expect(try HandLog.send(app, "banana", action: action).receipt.kind == "tooLate")
            #expect(try HandLog.stored(app).isEmpty)
        }

        /// A start that saved its plan and not the targets: what's left is over a plan that came in, and neither Try again nor the next
        /// change writes it.
        @Test func whatAStartHadLeftIsLetGo() throws {
            for next in ["try again", "a setting", "the finish line"] {
                let app = try HandPlan.app()
                let offer = try #require(HandPlan.plan(app).recommendation)
                let action = UUID().uuidString
                app.breakWrites(of: CheckIn.self)
                #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: action) }
                app.mend()
                #expect(!app.unfinished.isEmpty)
                try HandData.restore(app, from: HandPlan.cutting(own: true))
                #expect(app.unfinished.isEmpty && app.finishedUnsaid.isEmpty)
                let before = try PlanStored(app)
                switch next {
                case "try again": #expect(try HandPlan.start(app, offer.id, action: action).result == "changed")
                case "a setting": try HandSettings.change(app, HandSettings.allMacros(false), at: HandLog.now + 1_000)
                default: #expect(try HandFinishLine.save(app, "80", at: HandLog.now + 1_000) == "saved")
                }
                let after = try PlanStored(app)
                #expect(after.plans == before.plans && after.checkIns == before.checkIns, "\(next)")
            }
        }

        /// A start that was finished by a tap which failed itself is told of by the next answer, and after a restore it's nobody's.
        @Test func whatAStartFinishedLaterIsntSaid() throws {
            let app = try HandPlan.app()
            let offer = try #require(HandPlan.plan(app).recommendation)
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.start(app, offer.id, action: UUID().uuidString) }
            app.mend()
            let away = try HandLife.sheet(app, start: "vacation").draft
            app.breakWrites(of: LifeModeRecord.self)
            #expect(throws: MacroCoreError.self) { try HandLife.save(app, away, at: HandLog.now + 1_000) }
            app.mend()
            try #require(app.finishedUnsaid.count == 1)
            try HandData.restore(app, from: HandPlan.cutting(own: true))
            let save = BridgeJSON.string(MacroFinishLineSave(action: UUID().uuidString, text: "80", unit: "cm"))
            let result: MacroPlanResult = try HandLog.decode(
                app.saveFinishLineJSON(requestJSON: save, nowMillis: HandLog.now + 1_000, zoneID: HandLog.newYork))
            #expect(result.result == "saved" && result.finished.isEmpty)
        }

        /// The days' scores are read apart from the rest: these came in with the backup.
        @Test func theScoresComeWithIt() throws {
            let app = try HandLog.app()
            _ = try HandLog.settle(app)
            #expect(!app.scores.history.points(.vitality).contains { $0.score == 71.5 })
            try HandData.restore(app)
            #expect(app.scores.history.points(.vitality).contains { $0.score == 71.5 })
        }

        // MARK: The same store

        /// Nothing in any of these is changed by it, and each is told apart.
        @Test func refusalsChangeNothing() throws {
            let app = try HandLog.app([HandLog.food("Oats", 400, at: HandLog.at(8))])
            let whole = try Data(contentsOf: HandData.golden())
            let text = String(decoding: whole, as: UTF8.self)
            func with(_ old: String, _ new: String) throws -> Data {
                try #require(text.contains(old))
                return Data(text.replacingOccurrences(of: old, with: new).utf8)
            }
            let isNot = "This file isn't a Stadig backup."
            let files = [
                ("some other file", Data("Oats 400 kcal".utf8), isNot), ("an empty one", Data(), isNot),
                ("other JSON", Data(#"{"food" : "Oats", "kcal" : 400}"#.utf8), isNot), ("a list", Data("[1, 2]".utf8), isNot),
                ("one cut short", whole.prefix(whole.count / 2), isNot), ("one without its end", whole.dropLast(2), isNot),
                (
                    "a newer app's", try with(#""formatVersion" : 1"#, #""formatVersion" : 2"#),
                    "This backup was made by a newer version of the app. Update the app, then restore it."
                ),
                (
                    "Stadig Lift's", try with(#""app" : "macroTrack""#, #""app" : "liftTrack""#),
                    "This backup is from Stadig Lift. Restore it there."
                ),
            ]
            let (status, contents) = (try HandLog.settle(app), try HandData.contents(app))
            try HandData.inAFolder { folder throws in
                for (what, data, words) in files {
                    let file = folder.appending(path: "picked")
                    try data.write(to: file)
                    // As it is when it's the first thing asked after a launch: the answer says who is here all the same.
                    app.records = nil
                    let answer = try HandData.restore(app, file, at: HandLog.now, zone: HandLog.newYork)
                    #expect(answer == MacroRestoreAnswer(refused: words, records: 0, status: status), "\(what)")
                }
                HandData.expectStorage { try HandData.restore(app, folder.appending(path: "gone")) }
            }
            #expect(try HandData.contents(app) == contents && HandLog.settle(app).revision == status.revision)
        }

        @Test func aStoreThatFailsHalfwayIsAsItWas() throws {
            let app = try HandLog.app([HandLog.food("Oats", 400, at: HandLog.at(8))])
            let (status, contents) = (try HandLog.settle(app), try HandData.contents(app))
            try app.database.connection.exec(
                "CREATE TRIGGER stop BEFORE INSERT ON record WHEN new.kind = 'water' BEGIN SELECT RAISE(ABORT, 'stopped'); END")
            HandData.expectStorage { try HandData.restore(app) }
            #expect(try HandLog.settle(app) == status && HandData.contents(app) == contents)
            try app.database.connection.exec("DROP TRIGGER stop")
            #expect(try HandData.restore(app).records > 0, "and it can be tried again")
        }

        /// The records are in by then, so it isn't said to have failed as one that never went in is.
        @Test func aRestoreThatCantBeReadBackIsIn() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let before = try HandLog.settle(app, at: HandData.october, zone: HandData.oslo)
            app.beforeRead = { .storage("gone") }
            #expect(try HandData.restore(app) == MacroRestoreAnswer(refused: nil, records: 47, status: nil))
            HandData.expectStorage { _ = try HandSettings.page(app) }
            #expect(app.records == nil && app.analysed == nil, "nothing of before is held meanwhile")
            app.mend()
            // As the person is told to: the same file again.
            let again = try HandData.restore(app)
            #expect(again.refused == nil && again.records == 0 && again.status?.onboarded == true)
            #expect(!before.onboarded && again.status?.revision == before.revision + 2)
        }

        @Test func newerHereStaysHere() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try HandData.restore(app)
            var profile = try #require(app.records?.profile)
            profile.heightCm = 171
            profile.updatedAt = MacroAppTests.date(HandData.october)
            try app.database.save([ProfileRecord(profile)])
            #expect(try HandData.restore(app).records == 0)
            #expect(app.records?.profile?.heightCm == 171)
        }

        /// Taller, heavier and a man in the file: the next Today is that person's, the floor under a cut included, and not what was worked
        /// out before.
        @Test func aRestoredProfileSetsTheTargetsAtOnce() throws {
            var tall = MacroAppTests.answers
            (tall.sex, tall.heightText, tall.weightText) = ("male", "198", "118")
            let theirs = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(theirs, tall, HandLog.now - 60_000)
            var small = MacroAppTests.answers
            (small.sex, small.heightText, small.weightText) = ("female", "152", "48")
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try MacroAppTests.finish(app, small, HandLog.at(9, daysAgo: 30))
            let before = try HandData.today(app)

            try HandData.restore(app, from: theirs)
            let after = try HandData.today(app)
            let new = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try new.database.importBackup(HandData.contents(app), app: .macroTrack)
            #expect(try after == HandData.today(new))
            let protein = try [before, after].map { try #require($0.hero.macros.first { $0.kind == "protein" }?.target) }
            #expect(protein == [85, 210])
            let floor = try #require(app.analysed?.analysis?.restingKcal)
            #expect(floor == new.analysed?.analysis?.restingKcal && floor > 1_800)
        }

        /// A newer version's settings under another id than the one there is here, which no Android phone could have before: a phone with
        /// both versions on an account can, and its backup brings them. What this one can't read is kept as it came, and beside it this one
        /// keeps settings of its own.
        @Test func aNewerVersionsSettingsUnderAnotherIDAreKept() throws {
            let other = UUID()
            let theirs = try HandLog.app()
            var newer = try HandSettings.stored(theirs)
            newer.id = other
            newer.dietHistory = .longCut
            newer.updatedAt = MacroAppTests.date(HandLog.now)
            try theirs.putNewer(newer, MacroSettings.kind)
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try HandData.restore(app, from: theirs)
            func kept() throws -> BackupRecord? { try BackupFile(data: HandData.contents(app)).records.first { $0.uuid == other } }
            let came = try #require(try kept())
            #expect(came.schemaVersion > MacroSettings.schemaVersion)
            #expect(try HandSettings.page(app).allMacros)
            let changed = try HandSettings.change(app, HandSettings.allMacros(false), at: HandLog.now + 1_000)
            #expect(try !changed.allMacros && !HandSettings.page(app).allMacros)
            #expect(try kept().map(RecordVersion.init) == RecordVersion(came))
        }

        /// It's held as every page holds it, and nothing says which number it was.
        @Test func aWeightNobodyHasIsHeldAsItsRead() throws {
            let theirs = try HandLog.app()
            let morning = MacroAppTests.date(HandLog.at(7))
            try theirs.database.save([WeighIn(date: morning, kg: 4_000, updatedAt: morning)])
            let app = try HandLog.app()
            let answer = try HandData.restore(app, from: theirs)
            #expect(answer.refused == nil && answer.status?.onboarded == true)
            // Their own setup's, this phone's, and the one that's held.
            #expect(app.records?.weighIns.map(\.kg) == [82, 82, 1_000])
        }

        // MARK: CSV

        @Test func everyTableIsWritten() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try HandData.restore(app)
            let before = app.revision
            try HandData.inAFolder { folder throws in
                let made: MacroCSVMade = try HandLog.decode(
                    app.makeCSVJSON(folder: folder.path, nowMillis: HandData.october, zoneID: HandData.oslo))
                let moment = try HandLog.moment(HandData.october, zone: HandData.oslo)
                let records = try app.records(at: moment)
                let files = NutritionExport.files(
                    NutritionExport.tables(
                        entries: records.foodLog.eaten, weighIns: records.weighIns, checkIns: records.checkIns, days: records.dayStatus,
                        supplements: records.supplementLogs, water: records.water, fasts: app.analysed?.analysis?.fasts ?? [], now: moment.now,
                        calendar: moment.calendar))
                #expect(made.files.map(\.name) == files.map(\.name) && files.count == 7)
                let place = folder.appending(path: "Stadig Macro Export 2026-10-22")
                for (file, made) in zip(files, made.files) {
                    #expect(made.path == place.appending(path: file.name).path)
                    #expect(try Data(contentsOf: URL(fileURLWithPath: made.path)) == file.data)
                    #expect(file.data.split(separator: UInt8(ascii: "\n")).count > 1, "\(file.name) has rows")
                }
            }
            #expect(app.revision == before)
        }

        @Test func foodForLaterIsntInTheDiary() throws {
            let app = try HandLog.app([HandLog.food("Oats", 400, at: HandLog.at(8)), HandLog.food("Pizza", 900, at: HandLog.at(19))])
            try HandData.inAFolder { folder throws in
                func diary(at millis: Int64) throws -> String {
                    let files = try HandData.csv(app, in: folder, at: millis).map { try String(contentsOfFile: $0.path, encoding: .utf8) }
                    return files.joined()
                }
                #expect(try diary(at: HandLog.now).contains("Oats") && !diary(at: HandLog.now).contains("Pizza"))
                #expect(try diary(at: HandLog.at(20)).contains("Pizza"), "eaten by then")
            }
        }

        /// Eating ends a fast, and the page that says so isn't asked for in between.
        @Test func whatWasJustLoggedIsInIt() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let began = MacroAppTests.date(HandLog.at(20, daysAgo: 1))
            try app.database.save([Fast(start: began, goalHours: 16, updatedAt: began)])
            app.records = nil
            _ = try HandLog.settle(app)
            #expect(try HandLog.send(app, "banana").receipt.kind == "logged")
            try HandData.inAFolder { folder throws in
                func fasts() throws -> String {
                    let file = try #require(try HandData.csv(app, in: folder).first { $0.name == "fasts.csv" })
                    return try String(contentsOfFile: file.path, encoding: .utf8)
                }
                let first = try fasts()
                _ = try HandLog.settle(app)
                #expect(try first == fasts(), "the fast is over")
            }
        }

        /// Half of someone's log would look like all of it. What was made earlier that day has gone by then too.
        @Test func aCSVThatFailsHalfwayLeavesNoFolder() throws {
            try HandData.inAFolder { folder throws in
                let place = folder.appending(path: "Stadig Macro Export 2026-12-14", directoryHint: .isDirectory)
                let moment = try HandLog.moment(HandLog.now)
                var files = NutritionExport.files(
                    NutritionExport.tables(
                        entries: [HandLog.food("Oats", 400, at: HandLog.at(8))], weighIns: [], checkIns: [], days: [], supplements: [], water: [],
                        fasts: [], now: moment.now, calendar: moment.calendar))
                #expect(try MacroApp.write(files, into: place).map(\.name) == files.map(\.name) && files.count > 1)
                files[1].name = "nowhere/\(files[1].name)"
                #expect(throws: (any Error).self) { try MacroApp.write(files, into: place) }
                #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
            }
        }

        /// Made twice in a day, the second takes the first one's place, and nothing that's no longer there is left in it.
        @Test func madeAgainReplacesTheFolder() throws {
            let app = try HandLog.app([HandLog.food("Oats", 400, at: HandLog.at(8))])
            try HandData.inAFolder { folder throws in
                let made = try HandData.csv(app, in: folder)
                let place = folder.appending(path: "Stadig Macro Export 2026-12-14")
                try Data("old".utf8).write(to: place.appending(path: "old.csv"))
                _ = try HandLog.delete(app, HandLog.stored(app).map(\.id.uuidString))
                #expect(try HandData.csv(app, in: folder) == made)
                #expect(try Set(FileManager.default.contentsOfDirectory(atPath: place.path)) == Set(made.map(\.name)))
                let texts = try made.map { try String(contentsOfFile: $0.path, encoding: .utf8) }
                #expect(!texts.joined().contains("Oats"))
            }
        }

        // MARK: Erasing

        /// A debug build's: setup is done again by somebody else, and nothing of the person before is theirs.
        @Test func anEraseStartsOver() throws {
            let oats = HandLog.food("Oats", 400, at: HandLog.at(8))
            let app = try HandLog.app([oats], catalog: HandLog.usda)
            let token = try HandLog.delete(app, [oats.id.uuidString]).undo
            let action = UUID().uuidString
            #expect(try HandLog.send(app, "banana", action: action).receipt.kind == "logged")
            let before = app.revision
            let status = try HandData.erase(app)
            #expect(!status.onboarded && status.revision == before + 1)
            #expect(try BackupFile(data: HandData.contents(app)).records.isEmpty)
            #expect(try HandLog.undo(app, token).kind != "undone" && HandLog.stored(app).isEmpty)

            var other = MacroAppTests.answers
            other.weightText = "60"
            #expect(try MacroAppTests.finish(app, other, HandLog.now + 1_000).onboarded)
            #expect(try app.database.all(WeighIn.self).map(\.kg) == [60])
            #expect(try HandLog.send(app, "banana", action: action, at: HandLog.now + 2_000).receipt.kind == "logged")
            #expect(try HandLog.stored(app).count == 1, "the answer from before it is let go of")
            #expect(
                try HandLog.undo(app, token).kind != "undone" && HandLog.stored(app).count == 1, "nor is an Undo from before taken for this one's")
        }

        /// A setup that stopped half way is started over by it.
        @Test func anEraseLetsGoOfASetupHalfDone() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            app.breakWrites(of: WeighIn.self)
            #expect(throws: MacroCoreError.self) { try MacroAppTests.finish(app) }
            app.mend()
            _ = try HandData.erase(app)
            #expect(try MacroAppTests.finish(app, MacroAppTests.answers, HandLog.now + 1_000).onboarded)
            #expect(try app.database.all(ProfileRecord.self).count == 1 && app.database.all(WeighIn.self).count == 1)
        }

        /// Everything is gone by then, so it isn't said to have failed: nobody is set up, whatever can be read.
        @Test func anEraseThatCantBeReadBackIsDone() throws {
            let app = try HandLog.app([HandLog.food("Oats", 400, at: HandLog.at(8))])
            let before = app.revision
            app.beforeRead = { .storage("gone") }
            let status = try HandData.erase(app)
            #expect(!status.onboarded && status.revision == before + 1)
            #expect(app.records == nil && app.analysed == nil)
            app.mend()
            #expect(try BackupFile(data: HandData.contents(app)).records.isEmpty)
            #expect(try !HandLog.settle(app).onboarded)
        }

        /// The foods whose sheets were opened are the last person's.
        @Test func anEraseForgetsTheSheets() throws {
            let eaten = HandLog.banana(at: HandLog.at(8))
            let app = try HandLog.app([eaten], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: eaten)
            try sheet.type("100")
            #expect(try sheet.save().kind == "saved")
            let copy = try #require(sheet.amount.state.copy)
            let saved = MacroApp.copyID(try #require(try HandLog.stored(app).first), in: nil)
            try #require(app.openedFoods[copy] == eaten && app.sheetSaves[saved] != nil)
            _ = try HandData.erase(app)
            #expect(app.openedFoods[copy] == nil && app.sheetSaves[saved] == nil)
        }

        // MARK: Everything that's held

        /// A field that's added is named in `Held`, whose `letGo` doesn't build until somebody has said what becomes of it.
        @Test func everythingHeldIsNamed() throws {
            let app = try HandLog.app()
            #expect(Mirror(reflecting: app).children.compactMap(\.label).sorted() == MacroApp.Held.allCases.map(\.rawValue).sorted())
        }

        /// A person who has used everything, and the handle that's opened on the store afterwards: every page says the same.
        @Test func aRestoredHandleIsAsANewOne() throws {
            let app = try HandPlan.cutting(own: true)
            _ = try (HandData.today(app), HandLog.day(app), HandPlan.plan(app), HandSettings.page(app), HandLog.compose(app, "oats"))
            try HandSettings.change(app, HandSettings.lately(.longCut))
            #expect(try HandFinishLine.save(app, "80") == "saved" && HandTargets.save(app, nil) == "saved")
            try HandData.restore(app)
            let new = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try new.database.importBackup(HandData.contents(app), app: .macroTrack)
            let (now, zone) = (HandData.october, HandData.oslo)
            func pages(_ app: MacroApp) throws -> [String] {
                var plan = try HandPlan.plan(app, at: now, zone: zone)
                (plan.revision, plan.analysis) = (0, 0)
                let json = try [
                    BridgeJSON.string(plan), app.todayJSON(nowMillis: now, zoneID: zone), app.shapeJSON(nowMillis: now, zoneID: zone),
                    app.checkInsJSON(nowMillis: now, zoneID: zone),
                ]
                return json.map { $0.replacing(/"(revision|analysis)":\d+/, with: "") }
            }
            #expect(try pages(app) == pages(new))
        }
    }
}
