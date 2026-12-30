import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Backups made and restored, the CSV files and a debug build's erase. What a restore merges is SystemRecords', with tests of its own:
    /// these are that what's here before it isn't mixed up with what's here after. Restored into on Wednesday 2026-10-21 in Oslo, which is
    /// inside the golden backup's block.
    @Suite("Backups and exports")
    struct DataTests: SheetSuite {
        typealias Live = LiveSessionTests
        typealias Records = RecordAnswerTests

        static var october: Int64 { Today.moment(day: 2) }

        /// The iPhone's backup that LiftEngine's tests keep, of 16 records.
        static let golden = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Packages/LiftEngine/Tests/LiftEngineTests/Fixtures/Backups/ios.liftbackup")

        static func backup(_ app: LiftApp, in folder: URL, at millis: Int64 = now, _ zone: String = Today.oslo) throws -> BackupMade {
            try decoded(app.makeBackupJSON(folder: folder.path, nowMillis: millis, zoneID: zone))
        }

        @discardableResult
        static func restore(_ app: LiftApp, _ file: URL = golden, at millis: Int64 = october) throws -> RestoreAnswer {
            try decoded(app.restoreBackupJSON(path: file.path, nowMillis: millis, zoneID: Today.oslo))
        }

        static func csv(_ app: LiftApp, in folder: URL) throws -> [CSVFileView] {
            let made: CSVMade = try decoded(app.makeCSVJSON(folder: folder.path, nowMillis: now, zoneID: Today.oslo))
            return made.files
        }

        static func status(_ app: LiftApp, at millis: Int64 = october) throws -> AppStatus {
            try decoded(app.statusJSON(nowMillis: millis, zoneID: Today.oslo))
        }

        /// The whole store, as a backup has it, without the shared files.
        static func contents(_ app: LiftApp) throws -> Data { try app.database.exportBackup(app: .liftTrack, created: date(now)) }

        static func inAFolder(_ work: (URL) throws -> Void) throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            try work(folder)
        }

        static func expectStorage(_ call: () throws -> Void) {
            let error = #expect(throws: LiftCoreError.self) { try call() }
            guard case .storage(let message) = error else {
                Issue.record("It was \(String(describing: error))")
                return
            }
            #expect(!message.contains("/"), "a file's name is the person's own")
        }

        // MARK: Making one

        @Test func theBackupIsTheStoresBytes() throws {
            let app = try PlanScreenTests.seeded()
            try PhotosTests.add(app)
            _ = try Today.today(app, Self.now)
            let before = app.revision
            try Self.inAFolder { folder in
                // One that isn't there yet.
                let place = folder.appending(path: "share/backup")
                let made = try Self.backup(app, in: place)
                #expect(made.name == "Stadig Lift 2026-12-16.liftbackup" && made.path == place.appending(path: made.name).path)
                let file = try Data(contentsOf: URL(fileURLWithPath: made.path))
                #expect(try file == app.database.exportBackup(app: .liftTrack, created: Self.date(Self.now), shared: app.sharedFiles))
                #expect(made.bytes == file.count)
                #expect(try made.records == BackupFile(data: file).records.count { !$0.deleted } && made.photos == 1)
                #expect(try FileManager.default.contentsOfDirectory(atPath: place.path) == [made.name])
            }
            #expect(app.revision == before)
        }

        @Test func theNameIsTheDayInTheZone() throws {
            let app = try Today.setUp()
            // 23:30 on the 16th in UTC, and a day further on in Kiritimati.
            let late = Self.now + 12 * 3_600_000 + 1_800_000
            try Self.inAFolder { folder in
                for (zone, day) in [("UTC", 16), ("Pacific/Kiritimati", 17)] {
                    let made = try Self.backup(app, in: folder, at: late, zone)
                    #expect(made.name == "Stadig Lift 2026-12-\(day).liftbackup")
                }
            }
        }

        @Test func aFolderThatCantBeWrittenIsStorage() throws {
            let app = try Today.setUp()
            try Self.inAFolder { folder in
                // Under a file, where nobody can make one.
                let file = folder.appending(path: "a file")
                try Data("mine".utf8).write(to: file)
                Self.expectStorage { _ = try Self.backup(app, in: file.appending(path: "backup")) }
                Self.expectStorage { _ = try Self.csv(app, in: file) }
                // A folder has the backup's name.
                try FileManager.default.createDirectory(
                    at: folder.appending(path: "Stadig Lift 2026-12-16.liftbackup/in the way"), withIntermediateDirectories: true)
                Self.expectStorage { _ = try Self.backup(app, in: folder) }
                #expect(try Data(contentsOf: file) == Data("mine".utf8))
            }
            #expect(try Today.today(app, Self.now).session != nil)
        }

        // MARK: Restoring one

        @Test func iOSsGoldenBackupRestores() throws {
            let app = try LiftApp(path: "", inMemory: true)
            #expect(try !Self.status(app).onboarded)
            let answer = try Self.restore(app)
            // The person is set up by it, on the welcome.
            #expect(answer.refused == nil && answer.records == 16 && answer.status?.onboarded == true)
            #expect(try answer.status == Self.status(app))

            let history: HistoryScreen = try Self.decoded(app.historyJSON(limit: 60, nowMillis: Self.october, zoneID: Today.oslo))
            let titles = history.months.flatMap(\.rows).map(\.title)
            #expect(titles.contains("Underkropp A") && titles.contains(#"Overkropp A – Ø 💪 "tung""#))
            #expect(try PlanScreenTests.block(app).block.range == DayRange(Day(year: 2026, month: 10, day: 5), Day(year: 2026, month: 11, day: 8)))
            #expect(try PhotosTests.photos(app, at: Self.october).count == 1)
            // Setup finished late, by a page that was open: the person it's for is here already.
            #expect(try LiftAppTests.finish(app, nowMillis: Self.october).revision == answer.status?.revision)
        }

        @Test func aRestoreMovesTheRevisionOnce() throws {
            let app = try Today.onboarded()
            let before = try Self.status(app).revision
            #expect(try Self.restore(app).status?.revision == before + 1)
            let again = try Self.restore(app)
            #expect(again.records == 0 && again.refused == nil && again.status?.revision == before + 2)
        }

        /// Made on one phone and restored on another, it's the same person.
        @Test func whatIsMadeHereRestoresHere() throws {
            let app = try PlanScreenTests.seeded()
            let today = try Today.today(app, Self.now)
            try Self.inAFolder { folder in
                let made = try Self.backup(app, in: folder)
                let phone = try LiftApp(path: "", inMemory: true)
                // The steps are in no record, so in no backup: they're Health Connect's, or the sample's as here.
                phone.health.hasSampleSteps = true
                let answer = try Self.restore(phone, URL(fileURLWithPath: made.path), at: Self.now)
                #expect(try answer.records == made.records && Self.contents(phone) == Self.contents(app))
                #expect(try Today.today(phone, Self.now) == today)
            }
        }

        @Test func aRestoreKeepsTheSessionInProgress() throws {
            try Self.inAFolder { folder in
                let (app, id, file) = try Live.logged(in: folder)
                #expect(try Self.restore(app, at: Live.at(20)).records > 0)
                #expect(app.live?.id.uuidString == id && Live.loggedSets(app).count == 1)
                #expect(try Data(contentsOf: Live.liveFile(folder)) == file)
                let screen = try Live.send(app, Live.request("show"), at: Live.at(30))
                #expect(screen.live?.id == id)
                #expect(try Live.finish(app, id, at: Live.at(60)).summaryID == id)
                #expect(try Live.records(app).contains { $0.id.uuidString == id })
            }
        }

        @Test func aRestoreDropsThePlannedPreviewAndTheHeldDelete() throws {
            let app = try PlanScreenTests.seeded()
            let climb = Records.another()
            try app.save([climb])
            #expect(try Records.ask(app, "delete", "activity", climb.id).done)
            let plan = try #require(try NextBlockTests.ask(app).plan)
            _ = try PhotosTests.photos(app)
            #expect(app.preview != nil && !app.lastDeleted.held.isEmpty && app.photoList != nil)

            try Self.restore(app, at: Self.now)
            #expect(app.preview == nil && app.lastDeleted.held.isEmpty && app.photoList == nil)
            #expect(app.endings.isEmpty && app.untaught.isEmpty)
            #expect(try !Records.ask(app, "undo", "activity", climb.id).done)
            // Started by a sheet that was open, it isn't what was read: that's asked for again.
            #expect(try !NextBlockTests.ask(app, "start", plan: plan.previewID).done)
        }

        /// Everything that's held beside the records, in one walk: History's table, the next block that Program offers, several deleted at once,
        /// what Health Connect gave and is to be told, and a file of Stadig Macro's that nothing has read yet.
        @Test func aRestoreLetsGoOfAllThatWasHeld() throws {
            typealias Batch = RecordBatchTests
            typealias Writes = HealthWritesTests
            typealias Table = HistoryTableScreenTests
            try LiftAppSharedTests.phone { folder in
                let app = try folder.setUp()
                let phone = HealthTests.Phone(app)
                try phone.ask("saves", on: true)
                // In the backup, and after it.
                var (kept, later) = (try Today.session(14, "Upper A"), try Today.session(15, "Lower A"))
                (kept.device, later.device) = (LiftApp.deviceName, LiftApp.deviceName)
                try app.save([kept])
                let made = try Self.backup(app, in: folder.folder.appending(path: "backup"))
                try app.save([later])
                try phone.read(HealthTests.everything)
                #expect(try Table.table(app).rows.count == 3)
                let batch = UUID()
                #expect(try Batch.ask(app, "delete", [Batch.item(kept), Batch.item(later)], batch).done)
                #expect(try Table.table(app).rows.count == 1)
                _ = try ProgramScreenTests.column(app)
                try folder.write([LiftAppSharedTests.trip()], .lifeModes)
                #expect(try folder.take(into: app) == 1)
                #expect(app.historyTable != nil && app.offered != nil && !app.lastDeleted.held.isEmpty && app.sharedIsStale)
                #expect(phone.values != HealthValues() && app.health.writing.waiting.map(\.kind) == [.deleteSession, .deleteSession])

                let answer = try Self.restore(app, URL(fileURLWithPath: made.path), at: Self.now + 60_000)
                #expect(answer.refused == nil && app.lastDeleted.held.isEmpty && app.offered == nil && app.historyTable == nil)
                #expect(phone.values == HealthValues())
                // The trip was the person's before the backup went in, and stays.
                #expect(!app.sharedIsStale && app.read?.lifeModes.count == 1)
                // A deletion that was made since is later than the backup, so they stay deleted, and can't be put back any more.
                let rows = try Table.table(app).rows.map(\.row.id)
                #expect(rows.count == 1 && !rows.contains(kept.id.uuidString) && !rows.contains(later.id.uuidString))
                #expect(try !Batch.ask(app, "undo", [Batch.item(kept), Batch.item(later)], batch).done)
                // Health Connect is still to be told, by the records there are now, under numbers of their own.
                let writes = try Writes.ask(phone, at: Self.now + 120_000)
                #expect(Writes.kinds(writes) == ["deleteSession", "deleteSession"] && writes.map(\.number) == [3, 4])
            }
        }

        /// What a session done before it was set against and taught, and what was refused in a sheet that was open.
        @Test func aRestoreDropsWhatWasMeasuredAndRefusedBefore() throws {
            try Self.inAFolder { folder in
                let (app, id, _) = try Live.logged(in: folder)
                #expect(try Live.finish(app, id, at: Live.at(20)).summaryID == id)
                let refused = LiftApp.DraftRefusals(id: UUID(), refusals: LiftApp.Refusals())
                (app.checkInRefusals, app.measurementRefusals) = (refused, refused)
                #expect(!app.endings.isEmpty && !app.untaught.isEmpty)
                try Self.restore(app, at: Live.at(30))
                #expect(app.endings.isEmpty)
                #expect(app.untaught.isEmpty)
                #expect(app.checkInRefusals == nil)
                #expect(app.measurementRefusals == nil)
            }
        }

        /// Setup failed at its last write, and its page has Finish to tap again: the person it's for has come in with the backup by then.
        @Test func aSetupHalfDoneIsntFinishedOverARestore() throws {
            let app = try LiftApp(path: "", inMemory: true)
            LiftAppTests.fail(app, at: Mesocycle.kind)
            let restored = try #require(try Self.restore(app).status)
            let profile = app.read?.profile
            #expect(try LiftAppTests.finish(app, nowMillis: Self.october + 60_000).revision == restored.revision)
            #expect(app.read?.profile == profile)
        }

        /// They were worked out from the records there were, and the day has gone by when the others come in.
        @Test func scoresThatWaitedArentSavedOverARestore() throws {
            let app = try ScoreDaysTests.scored()
            app.database.nextCommitFailure = Records.diskFull
            _ = try Today.today(app, Self.now)
            #expect(try ScoreDaysTests.theDay(app).scores[.strength] == nil)
            let day = try ScoreDaysTests.theDay(app).day
            try Self.restore(app, at: Self.now + 86_400_000)
            #expect(try ScoreDaysTests.days(app).first { $0.day == day }?.scores[.strength] == nil)
        }

        /// A day's scores aren't read again with the rest after a write, and these came in with the backup.
        @Test func theScoresComeWithIt() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try Self.status(app)
            let day = try #require(
                try BackupFile(data: Data(contentsOf: Self.golden)).records.first { $0.kind == ScoreDayRecord.kind }?.uuid)
            #expect(app.read?.scoreDays.contains { $0.id == day } == false)
            try Self.restore(app)
            #expect(app.read?.scoreDays.contains { $0.id == day } == true)
        }

        @Test func refusalsAreAnswersAndChangeNothing() throws {
            let app = try Today.onboarded()
            let whole = try Data(contentsOf: Self.golden)
            let text = String(decoding: whole, as: UTF8.self)
            func with(_ old: String, _ new: String) throws -> Data {
                try #require(text.contains(old))
                return Data(text.replacingOccurrences(of: old, with: new).utf8)
            }
            let isNot = "This file isn't a Stadig backup."
            let files = [
                ("some other file", Data("Bench 100 kg".utf8), isNot), ("an empty one", Data(), isNot),
                ("one cut short", whole.prefix(whole.count / 2), isNot),
                (
                    "a newer app's", try with(#""formatVersion" : 1"#, #""formatVersion" : 2"#),
                    "This backup was made by a newer version of the app. Update the app, then restore it."
                ),
                (
                    "Stadig Macro's", try with(#""app" : "liftTrack""#, #""app" : "macroTrack""#),
                    "This backup is from Stadig Macro. Restore it there."
                ),
            ]
            let (status, contents) = (try Self.status(app), try Self.contents(app))
            try Self.inAFolder { folder in
                for (what, data, words) in files {
                    let file = folder.appending(path: "picked")
                    try data.write(to: file)
                    #expect(try Self.restore(app, file) == RestoreAnswer(refused: words, records: 0, status: status), "\(what)")
                }
                Self.expectStorage { try Self.restore(app, folder.appending(path: "gone")) }
            }
            #expect(try Self.contents(app) == contents)
        }

        @Test func aStoreThatFailsHalfwayIsAsItWas() throws {
            let app = try Today.onboarded()
            let (status, contents) = (try Self.status(app), try Self.contents(app))
            try app.database.connection.exec(
                "CREATE TRIGGER stop BEFORE INSERT ON record WHEN new.kind = 'photo' BEGIN SELECT RAISE(ABORT, 'stopped'); END")
            Self.expectStorage { try Self.restore(app) }
            #expect(try Self.status(app) == status && Self.contents(app) == contents)
            try app.database.connection.exec("DROP TRIGGER stop")
            #expect(try Self.restore(app).records > 0, "and it can be tried again")
        }

        /// The records are in by then, so it isn't said to have failed as one that never went in is.
        @Test func aRestoreThatCantBeReadBackIsIn() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let before = try Self.status(app)
            app.beforeRead = { .storage("gone") }
            #expect(try Self.restore(app) == RestoreAnswer(refused: nil, records: 16, status: nil))
            Self.expectStorage { _ = try app.settingsJSON(nowMillis: Self.october, zoneID: Today.oslo) }
            app.beforeRead = nil
            // As the person is told to: the same file again.
            let again = try Self.restore(app)
            #expect(again.refused == nil && again.records == 0 && again.status?.onboarded == true)
            #expect(try !before.onboarded && again.status == Self.status(app))
        }

        @Test func newerHereStaysHere() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try Self.restore(app)
            var profile = try #require(app.read?.profile)
            profile.schedule.daysPerWeek = 2
            profile.updatedAt = Self.date(Self.october)
            try app.save([ProfileRecord(profile)])
            #expect(try Self.restore(app).records == 0)
            #expect(app.read?.profile?.schedule.daysPerWeek == 2)
        }

        // MARK: The files shared with Stadig Macro

        /// A phone with both apps on it, backed up once Stadig Macro has shared a plan and a trip.
        static func sharedBackup(_ body: (LiftAppSharedTests.Phone, LiftApp, _ backup: URL) throws -> Void) throws {
            try LiftAppSharedTests.phone { phone in
                let app = try phone.setUp()
                try phone.write([LiftAppSharedTests.trip()], .lifeModes)
                try SharedPlanTests.share(phone, app, SharedPlanTests.cut)
                let made = try Self.backup(app, in: phone.folder.appending(path: "backup"))
                try body(phone, app, URL(fileURLWithPath: made.path))
            }
        }

        /// `backup` once somebody or something has been at the files in it, beside it.
        static func changed(_ backup: URL, _ change: (inout [String: Data]) throws -> Void) throws -> URL {
            var file = try BackupFile(data: Data(contentsOf: backup))
            try change(&file.shared)
            let url = backup.deletingLastPathComponent().appending(path: "changed")
            try SystemJSON.encoder().encode(file).write(to: url)
            return url
        }

        /// A shared file as Stadig Macro writes one, dated `millis`.
        static func sharedFile(_ payload: some Codable & Sendable, schema: Int, at millis: Int64) throws -> Data {
            try SystemJSON.encoder().encode(
                SharedEnvelope(schemaVersion: schema, writtenBy: .macroTrack, writtenAt: date(millis), payload: payload))
        }

        @Test func theSharedFilesGoToAnotherPhone() throws {
            try Self.sharedBackup { phone, app, backup in
                let (files, today) = (LiftAppSharedTests.bytes(phone), try Today.today(app, Self.now))
                #expect(files.keys.contains(SharedKey.nutrition.path) && files.keys.contains(SharedKey.lifeModes.path))
                try LiftAppSharedTests.phone { other in
                    let new = try other.open()
                    #expect(try Self.restore(new, backup, at: Self.now).status?.onboarded == true)
                    // But for this app's own summary, which it makes again: that says the same, of now.
                    let own = SharedKey.summary(.liftTrack)
                    #expect(LiftAppSharedTests.bytes(other).filter { $0.key != own.path } == files.filter { $0.key != own.path })
                    var (made, before) = (try #require(new.sharedFiles.read(own)), try #require(app.sharedFiles.read(own)))
                    (made.updated, before.updated) = (.distantPast, .distantPast)
                    #expect(made == before)
                    #expect(new.read?.nutrition?.phase == SharedPlanTests.cut && new.read?.lifeModes == app.read?.lifeModes)
                    #expect(try Today.today(new, Self.now).actions == today.actions)
                    #expect(new.sharedWrites() > 0, "Stadig Macro there is to be told")
                }
            }
        }

        @Test func restoredTwiceWritesNothing() throws {
            try Self.sharedBackup { phone, app, backup in
                let (files, writes, contents) = (LiftAppSharedTests.bytes(phone), app.sharedWrites(), try Self.contents(app))
                for _ in 0..<2 {
                    let answer = try Self.restore(app, backup, at: Self.now + 60_000)
                    #expect(answer.refused == nil && answer.records == 0 && answer.status != nil)
                }
                #expect(try LiftAppSharedTests.bytes(phone) == files && app.sharedWrites() == writes && Self.contents(app) == contents)
            }
        }

        /// It comes back as it was, and says when Stadig Macro last touched it.
        @Test func aBackupsOldPlanIsNoPlan() throws {
            try Self.sharedBackup { _, _, backup in
                for (days, counts) in [(28, true), (29, false)] {
                    try LiftAppSharedTests.phone { other in
                        let new = try other.open()
                        try Self.restore(new, backup, at: Self.now + Int64(days) * LiftAppSharedTests.day)
                        #expect(new.read?.shared.plan?.phase == SharedPlanTests.cut && (new.read?.nutrition != nil) == counts, "\(days) days on")
                    }
                }
            }
        }

        /// A trip cut short since, or deleted: the backup's older copy of it doesn't bring it back as it was.
        @Test(arguments: [false, true]) func aTripInABackupMergesWithTheOneHere(deleted: Bool) throws {
            try Self.sharedBackup { phone, app, backup in
                let trip = try #require(app.read?.lifeModes.first)
                let since = Self.date(Self.now + 60_000)
                let edited = LiftAppSharedTests.with(trip) { ($0.end, $0.updatedAt) = (Today.december(22), since) }
                let left = deleted ? trip.deleted(at: since) : edited
                try phone.write([left], .lifeModes, at: Self.now + 60_000)
                try phone.hand(to: app, at: Self.now + 60_000)
                try Self.restore(app, backup, at: Self.now + 120_000)
                #expect(app.read?.lifeModes == (deleted ? [] : [left]) && phone.files.read(.lifeModes) == [left])
            }
        }

        /// Damaged, or from a newer app, and dated later than what's here: it takes the place of nothing, and isn't put where there was
        /// nothing, so what Stadig Macro and this app do next still counts. The restore is as good as any.
        @Test(arguments: ["not JSON", "damaged", "newer"]) func aFileThisAppCantReadStaysInTheBackup(_ kind: String) throws {
            try Self.sharedBackup { phone, app, backup in
                let bad = try Self.changed(backup) { files in
                    for (path, schema) in [
                        (SharedKey.nutrition.path, NutritionSummary.schemaVersion), (SharedKey.lifeModes.path, LifeModePeriod.schemaVersion),
                    ] {
                        let file = try Self.sharedFile(["what": "it is"], schema: kind == "newer" ? schema + 1 : schema, at: Self.now + 3_600_000)
                        files[path] = kind == "not JSON" ? Data("nope".utf8) : file
                    }
                }
                let bulk = SharedPlanTests.phase(.leanBulk, from: Today.december(1), weeks: 12)
                try SharedPlanTests.share(phone, app, bulk, at: Self.now + 60_000)
                let (files, trips) = (LiftAppSharedTests.bytes(phone), try #require(app.read?.lifeModes))
                let answer = try Self.restore(app, bad, at: Self.now + 120_000)
                #expect(answer.refused == nil && answer.status != nil && LiftAppSharedTests.bytes(phone) == files)
                #expect(app.read?.nutrition?.phase == bulk && app.read?.lifeModes == trips && trips.count == 1)

                try LiftAppSharedTests.phone { other in
                    let new = try other.open()
                    let answer = try Self.restore(new, bad, at: Self.now)
                    #expect(answer.refused == nil && answer.status?.onboarded == true && new.read?.nutrition == nil)
                    #expect(LiftAppSharedTests.bytes(other)[SharedKey.nutrition.path] == nil)
                    // The trip is among the records.
                    #expect(new.read?.lifeModes == trips && other.files.read(.lifeModes) == trips)
                    try SharedPlanTests.share(other, new, bulk, at: Self.now + 60_000)
                    #expect(new.read?.nutrition?.phase == bulk, "Stadig Macro's next plan")
                    let next = LiftAppSharedTests.trip(by: .liftTrack)
                    try new.save([LifeModeRecord(next)])
                    _ = try other.status(new, at: Self.now + 60_000)
                    try other.handBack(at: Self.now + 60_000)
                    #expect(other.macro.read(.lifeModes)?.contains(next) == true, "a trip set here reaches Stadig Macro")
                }
            }
        }

        /// Handed over as the backup was being looked for: it's in the files alone, and the backup's are the later by their date.
        @Test func whatWasHandedOverAndNotReadIsKept() throws {
            try Self.sharedBackup { phone, app, backup in
                let later = try Self.changed(backup) { files in
                    for path in [SharedKey.lifeModes.path, SharedKey.profile.path] {
                        let data = try #require(files[path])
                        var file = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
                        file["writtenAt"] = Self.now + 3_600_000
                        files[path] = try JSONSerialization.data(withJSONObject: file)
                    }
                }
                let ill = LifeModePeriod(
                    kind: .illness(.systemic), start: Today.december(16), createdBy: .macroTrack, updatedAt: Self.date(Self.now + 60_000))
                let trips = try #require(app.read?.lifeModes)
                try phone.write(trips + [ill], .lifeModes, at: Self.now + 60_000)
                var profile = try #require(phone.files.read(.profile))
                (profile.heightCm, profile.updatedAt) = (171, Self.date(Self.now + 60_000))
                try phone.write(profile, .profile, at: Self.now + 60_000)
                for path in [SharedKey.lifeModes.path, SharedKey.profile.path] {
                    let file = try Data(contentsOf: phone.macro.directory.appending(path: path))
                    #expect(try app.takeShared(path: path, file: [UInt8](file), nowMillis: Self.now + 60_000))
                }
                #expect(app.read?.lifeModes == trips && app.read?.profile?.heightCm != 171, "not read yet")
                try Self.restore(app, later, at: Self.now + 120_000)
                #expect(app.read?.lifeModes.contains(ill) == true && phone.files.read(.lifeModes)?.contains(ill) == true)
                #expect(app.read?.profile?.heightCm == 171 && phone.files.read(.profile)?.heightCm == 171)
            }
        }

        /// A file that's no backup changes nothing on the screens. What waited to be read is news in its answer, and told once.
        @Test func afterARefusalWhatWasHandedOverIsStillNews() throws {
            try LiftAppSharedTests.phone { phone in
                let app = try phone.setUp()
                let (before, picked) = (try phone.status(app), phone.folder.appending(path: "picked"))
                try phone.write([LiftAppSharedTests.trip()], .lifeModes)
                #expect(try phone.take(into: app) == 1 && app.read?.lifeModes == [])
                try Data("Bench 100 kg".utf8).write(to: picked)
                let answer = try Self.restore(app, picked, at: Self.now)
                #expect(answer.refused != nil && answer.status?.revision == before.revision + 1 && app.read?.lifeModes.count == 1)
                #expect(try LiftAppTests.status(app.readSharedJSON(nowMillis: Self.now, zoneID: Today.oslo)) == answer.status)
            }
        }

        /// It has them, so it isn't told of them. Of this app's own it is.
        @Test func stadigMacrosOwnFilesArentToldOf() throws {
            try Self.sharedBackup { phone, app, backup in
                let writes = app.sharedWrites()
                for (path, count) in [(SharedKey.nutrition.path, 0), (SharedKey.calendar.path, 1)] {
                    let file = try #require(LiftAppSharedTests.bytes(phone)[path])
                    try FileManager.default.removeItem(at: phone.shared.appending(path: path))
                    try Self.restore(app, backup, at: Self.now)
                    #expect(LiftAppSharedTests.bytes(phone)[path] == file && app.sharedWrites() == writes + Int64(count), "\(path)")
                }
            }
        }

        @Test(arguments: ["../../lift.sqlite", "core"]) func aPathNoAppWritesIsNoBackup(_ path: String) throws {
            try Self.sharedBackup { phone, _, backup in
                let bad = try Self.changed(backup) { $0[path] = $0[SharedKey.nutrition.path] }
                try LiftAppSharedTests.phone { other in
                    let new = try other.open()
                    let answer = try Self.restore(new, bad, at: Self.now)
                    #expect(answer.refused == "This file isn't a Stadig backup." && answer.records == 0 && answer.status?.onboarded == false)
                    #expect(try LiftAppSharedTests.bytes(other).isEmpty && new.database.all(ProfileRecord.self).isEmpty)
                }
            }
        }

        /// It has what Apple Health gave there, and Stadig Macro reads the folder whether this app has got to its own summary or not. Here it
        /// doesn't, since the records can't be read again.
        @Test func anIPhonesSummaryStaysInItsBackup() throws {
            try Self.sharedBackup { phone, app, backup in
                let (summary, scores) = (SharedKey.summary(.liftTrack).path, SharedKey.scores(.liftTrack).path)
                let own = try #require(LiftAppSharedTests.bytes(phone)[summary])
                let iPhones = try Self.changed(backup) { files in
                    var file = try SystemJSON.decoder().decode(SharedEnvelope<AppSummary>.self, from: own)
                    let walked = StepDay(day: Day(year: 2026, month: 12, day: 16), steps: 12_345)
                    file.payload.steps = StepSummary(days: [walked], aim: 9_000, baseline: nil)
                    // Newer than whatever is there, or it wouldn't go in for that.
                    (file.writtenAt, file.payload.updated) = (Self.date(Self.now + 60_000), Self.date(Self.now + 60_000))
                    files[summary] = try SystemJSON.encoder().encode(file)
                }
                app.beforeRead = { .storage("gone") }
                #expect(try Self.restore(app, iPhones, at: Self.now).status == nil)
                #expect(LiftAppSharedTests.bytes(phone)[summary] == own)
                try LiftAppSharedTests.phone { other in
                    let new = try other.open()
                    #expect(try !other.status(new, at: Self.now).onboarded)
                    new.beforeRead = { .storage("gone") }
                    let answer = try Self.restore(new, iPhones, at: Self.now)
                    #expect(answer.refused == nil && answer.records > 0 && answer.status == nil)
                    let files = LiftAppSharedTests.bytes(other)
                    #expect(files[summary] == nil && files[scores] != nil && files[SharedKey.calendar.path] != nil)
                    new.beforeRead = nil
                    // Read again it has one of its own.
                    _ = try other.status(new, at: Self.now)
                    #expect(new.sharedFiles.read(.summary(.liftTrack))?.steps == nil && LiftAppSharedTests.bytes(other)[summary] != nil)
                }
            }
        }

        /// Said as a restore that couldn't be read back is: it's in, and the same file once more finishes it.
        @Test func filesThatFailLeaveTheRecordsIn() throws {
            try Self.sharedBackup { phone, _, backup in
                try LiftAppSharedTests.phone { other in
                    let taken = other.shared.appending(path: SharedKey.nutrition.path)
                    try FileManager.default.createDirectory(at: taken.appending(path: "in the way"), withIntermediateDirectories: true)
                    let new = try other.open()
                    let answer = try Self.restore(new, backup, at: Self.now)
                    #expect(answer.refused == nil && answer.records > 0 && answer.status == nil)
                    #expect(try other.status(new).onboarded && new.read?.nutrition == nil)
                    // The rest went in: these come after it, and don't go by the plan.
                    let (here, there) = (LiftAppSharedTests.bytes(phone), LiftAppSharedTests.bytes(other))
                    for path in [SharedKey.calendar.path, SharedKey.lifeModes.path, SharedKey.profile.path] {
                        #expect(here[path] != nil && there[path] == here[path], "\(path)")
                    }
                    try FileManager.default.removeItem(at: taken)
                    let again = try Self.restore(new, backup, at: Self.now)
                    #expect(again.records == 0 && again.status != nil && new.read?.nutrition?.phase == SharedPlanTests.cut)
                }
            }
        }

        // MARK: The CSV files

        /// Half of someone's history would look like all of it. What was made earlier that day has gone by then too.
        @Test func aCSVThatFailsHalfwayLeavesNoFolder() throws {
            try Self.inAFolder { folder in
                let app = try PlanScreenTests.seeded()
                let moment = try LiftApp.Moment(nowMillis: Self.now, zoneID: Today.oslo)
                let state = try app.current(moment)
                var files = Export.files(app.liftState(state, profile: try #require(state.profile), moment))
                let place = folder.appending(path: Export.folderName(on: moment.today), directoryHint: .isDirectory)
                #expect(try LiftApp.write(files, into: place).count == files.count)
                files[1].name = "nowhere/\(files[1].name)"
                #expect(throws: (any Error).self) { try LiftApp.write(files, into: place) }
                #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
            }
        }

        @Test func everyTableIsWritten() throws {
            let app = try PlanScreenTests.seeded()
            try Self.inAFolder { folder in
                let made = try Self.csv(app, in: folder)
                let place = folder.appending(path: "Stadig Lift Export 2026-12-16")
                #expect(made.map(\.path) == made.map { place.appending(path: $0.name).path } && made.count > 5)
                #expect(try FileManager.default.contentsOfDirectory(atPath: place.path).sorted() == made.map(\.name).sorted())
                let sets = try #require(made.first { $0.name == "sets.csv" })
                #expect(try String(contentsOfFile: sets.path, encoding: .utf8).split(separator: "\r\n").count > 50)
            }
        }

        @Test func madeAgainReplacesTheFolder() throws {
            let app = try PlanScreenTests.seeded()
            try Self.inAFolder { folder in
                let first = try Self.csv(app, in: folder)
                let old = folder.appending(path: "Stadig Lift Export 2026-12-16/old.csv")
                try Data("old".utf8).write(to: old)
                #expect(try Self.csv(app, in: folder) == first)
                #expect(!FileManager.default.fileExists(atPath: old.path))
            }
        }

        @Test func beforeSetupThereIsNothingToWrite() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try Self.inAFolder { folder in
                let made = try Self.csv(app, in: folder)
                #expect(try made.isEmpty && FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
            }
        }

        // MARK: Starting over

        @Test func anEraseStartsOver() throws {
            try Self.inAFolder { folder in
                let (app, _, _) = try Live.logged(in: folder)
                app.look.open(1, in: try #require(app.live))
                #expect(app.lastLogged != nil && app.look != SessionLook())
                let before = app.revision
                let erased = try Self.decoded(app.debugErase(nowMillis: Live.at(20), zoneID: Today.oslo)) as AppStatus
                #expect(!erased.onboarded && erased.summary == nil && erased.revision == before + 1)
                #expect(app.live == nil && !FileManager.default.fileExists(atPath: Live.liveFile(folder).path))
                #expect(app.lastLogged == nil && app.look == SessionLook())
                #expect(try BackupFile(data: Self.contents(app)).records.isEmpty)
                #expect(try Live.send(app, Live.request("show"), at: Live.at(30)).live == nil)

                // Setup goes through again as on a new phone, to a block of its own.
                #expect(try LiftAppTests.finish(app, nowMillis: Live.at(60)).onboarded)
                #expect(try app.database.all(Mesocycle.self).count == 1)
                #expect(try Live.openApp(folder).statusJSON(nowMillis: Live.at(90), zoneID: Today.oslo).contains(#""onboarded":true"#))
            }
        }

        /// Finished before it, and with a summary to show and a Finish that could come again.
        @Test func anEraseForgetsTheSessionsThatWereFinished() throws {
            try Self.inAFolder { folder in
                let (app, id, _) = try Live.logged(in: folder)
                #expect(try Live.finish(app, id, at: Live.at(20)).summaryID == id)
                app.pendingSummary = id
                let erased = try Self.decoded(app.debugErase(nowMillis: Live.at(30), zoneID: Today.oslo)) as AppStatus
                #expect(erased.summary == nil)
                #expect(try Live.finish(app, id, at: Live.at(40)).summaryID == nil)
            }
        }

        /// The process's first call too, with a session left open for hours.
        @Test func eachClosesAnOldSession() throws {
            try Self.inAFolder { folder in
                // One with nothing in it, so the session closed is the only one.
                let none = URL(fileURLWithPath: try Self.backup(LiftApp(path: "", inMemory: true), in: folder).path)
                try Self.expectClosesAnOldSession([
                    ("a backup", { app, late in _ = try Self.backup(app, in: folder, at: late) }),
                    ("a restore", { app, late in try Self.restore(app, none, at: late) }),
                    ("the CSV files", { app, late in _ = try app.makeCSVJSON(folder: folder.path, nowMillis: late, zoneID: Today.oslo) }),
                ])
            }
        }
    }
}
