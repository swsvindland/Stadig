import BridgeSupport
import Foundation
import LiftEngine
import Synchronization
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// The files Stadig Lift and Stadig Macro share on Android, with the real `LiftApp` over a folder of its own and Stadig Macro's files in
    /// another, written as it writes them. `hand` is what Kotlin does when Stadig Lift comes to the front. What the exchange itself decides
    /// is `SharedExchangeTests`' and `TwoFoldersTests`' (SystemRecords). The first ones are iOS's own by name (`SharedContainerTests`).
    @Suite("The files shared with Stadig Macro")
    struct LiftAppSharedTests: SheetSuite {
        /// The two apps on one phone, each with its folder.
        struct Phone {
            let folder: URL
            let macro: SharedFiles

            init() throws {
                folder = try Today.makeFolder()
                macro = LiftApp.files(at: folder.appending(path: "macro"))
            }

            var shared: URL { folder.appending(path: "shared") }
            /// Stadig Lift's folder, read as a stranger to the handle would.
            var files: SharedFiles { LiftApp.files(at: shared) }

            /// Stadig Lift taken off the phone and put on it again: its store and its folder are gone. What else there is stays.
            func installAgain() throws -> LiftApp {
                for file in try FileManager.default.contentsOfDirectory(atPath: folder.path) where file != "macro" && file != "backup" {
                    try FileManager.default.removeItem(at: folder.appending(path: file))
                }
                return try open()
            }

            func open() throws -> LiftApp {
                try LiftApp(path: folder.appending(path: "lift.sqlite").path, sharedPath: shared.path, inMemory: false)
            }

            /// Stadig Lift, set up at noon on the Wednesday.
            func setUp(_ answers: OnboardingAnswers = Today.answers) throws -> LiftApp {
                let app = try open()
                _ = try LiftAppTests.finish(app, answers, nowMillis: LiftAppSharedTests.now)
                _ = try status(app)
                return app
            }

            func status(_ app: LiftApp, at millis: Int64 = LiftAppSharedTests.now) throws -> AppStatus {
                try LiftAppTests.status(app.statusJSON(nowMillis: millis, zoneID: Today.oslo))
            }

            /// Every file Stadig Macro serves, handed over, and read once they're all in. How many changed anything on disk, and the status.
            @discardableResult
            func hand(to app: LiftApp, at millis: Int64 = LiftAppSharedTests.now) throws -> (changed: Int, status: AppStatus) {
                (try take(into: app, at: millis), try LiftAppTests.status(app.readSharedJSON(nowMillis: millis, zoneID: Today.oslo)))
            }

            /// The first half of that: they're in, and nothing has asked for them to be read.
            func take(into app: LiftApp, at millis: Int64 = LiftAppSharedTests.now) throws -> Int {
                var changed = 0
                for path in SharedExchange.served(by: .macroTrack) {
                    guard let file = try? Data(contentsOf: macro.directory.appending(path: path)) else { continue }
                    if try app.takeShared(path: path, file: [UInt8](file), nowMillis: millis) { changed += 1 }
                }
                return changed
            }

            /// Stadig Macro takes what Stadig Lift serves, and has it.
            func handBack(at millis: Int64 = LiftAppSharedTests.now) throws {
                for path in SharedExchange.served(by: .liftTrack) {
                    guard let file = try? Data(contentsOf: shared.appending(path: path)) else { continue }
                    _ = try SharedExchange.take(
                        file, at: path, from: .liftTrack, into: macro, by: .macroTrack, now: LiftAppSharedTests.date(millis))
                }
            }

            func write<T>(_ value: T, _ key: SharedKey<T>, at millis: Int64 = LiftAppSharedTests.now) throws {
                try macro.write(value, to: key, by: .macroTrack, now: LiftAppSharedTests.date(millis), pastTheCopy: true)
            }

            func remove() { try? FileManager.default.removeItem(at: folder) }
        }

        static let minute: Int64 = 60_000
        static let day: Int64 = 86_400_000

        static func phone(_ body: (Phone) throws -> Void) throws {
            let phone = try Phone()
            defer { phone.remove() }
            try body(phone)
        }

        static func trip(at millis: Int64 = now, by app: AppID = .macroTrack) -> LifeModePeriod {
            LifeModePeriod(kind: .vacation, start: Today.december(19), end: Today.december(25), createdBy: app, updatedAt: date(millis))
        }

        static func periods(_ app: LiftApp) throws -> [LifeModePeriod] { try app.database.all(LifeModeRecord.self).map(\.period) }

        /// Stadig Macro's, with no score in it before it has one to give.
        static func summary(vitality: Double?, at millis: Int64 = now) -> AppSummary {
            let reading = vitality.map { StatReading(stat: .vitality, score: $0, label: "Steady", trend: .notEnoughData, updated: date(millis)) }
            return AppSummary(app: .macroTrack, updated: date(millis), stats: [reading].compactMap(\.self))
        }

        /// The bytes of every file in Stadig Lift's folder.
        static func bytes(_ phone: Phone) -> [String: Data] { phone.files.allFiles() }

        private struct Header: Decodable { var writtenAt: Int64 }

        /// When a shared file says it was written, in milliseconds.
        private static func writtenAt(_ file: Data?) throws -> Int64 {
            try JSONDecoder().decode(Header.self, from: try #require(file)).writtenAt
        }

        // MARK: iOS's own, by name

        /// With sessions, whose tiredness is counted by region of the body.
        @Test func publishesTheSummaryAndTheCalendarOnce() throws {
            try Self.phone { phone in
                let app = try phone.open()
                _ = try LiftAppTests.finish(app, Today.answers, nowMillis: Self.now)
                try app.save([try Today.session(14, "Upper A"), try Today.session(15, "Upper B")])
                try app.save([try Today.log(.rowing, 14, 7), try Today.log(.swimming, 15, 7)])
                _ = try phone.status(app)
                let summary = try #require(phone.files.envelope(.summary(.liftTrack)))
                #expect(summary.writtenBy == .liftTrack && summary.payload.app == .liftTrack && summary.payload.updated == Self.date(Self.now))
                let calendar = try #require(phone.files.envelope(.calendar))
                #expect(calendar.payload.publishedBy == .liftTrack && calendar.payload.currentBlock?.start == Today.december(16))
                #expect(summary.payload.sessions.contains { $0.fatigue.local.count > 1 })
                // Nothing by the next launch.
                let before = Self.bytes(phone)
                _ = try phone.status(try phone.open(), at: Self.now + Self.minute)
                #expect(Self.bytes(phone) == before)
                // Analysed again for a write that changes neither the calendar nor the profile, and by the launch after that.
                try app.save([MeasurementRecord(BodyMeasurements(day: Today.december(16), neckCm: 38), updatedAt: Self.date(Self.now))])
                _ = try phone.status(app, at: Self.now + Self.minute)
                _ = try phone.status(try phone.open(), at: Self.now + 2 * Self.minute)
                let after = Self.bytes(phone)
                for path in [SharedKey.calendar.path, SharedKey.profile.path] { #expect(after[path] == before[path], "\(path)") }
            }
        }

        @Test func readsMacrosPhase() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let phase = NutritionPhase(kind: .cut, ratePerWeek: -0.5, start: Today.december(6), source: .macroTrack)
                try phone.write(NutritionSummary(phase: phase, maintenanceKcal: 2_600, days: [], updated: Self.date(Self.now)), .nutrition)
                try phone.hand(to: app)
                #expect(app.read?.nutrition?.phase?.kind == .cut && app.read?.analysis?.phase.kind == .cut)
                // Twenty-nine days on nobody has touched it: Stadig Macro may be gone. Nothing was read again for that.
                _ = try phone.status(app, at: Self.now + 28 * Self.day)
                #expect(app.read?.nutrition != nil)
                _ = try phone.status(app, at: Self.now + 29 * Self.day)
                #expect(app.read?.nutrition == nil && app.read?.analysis?.phase.kind != .cut)
            }
        }

        @Test func readsMacrosFast() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let fast = PublishedFast(start: Self.date(Self.now - 30 * 60 * Self.minute), goalHours: 48)
                try phone.write(NutritionSummary(phase: nil, maintenanceKcal: nil, days: [], fast: fast, updated: Self.date(Self.now)), .nutrition)
                try phone.hand(to: app)
                #expect(app.read?.nutrition?.fast == fast)
                let analysis = try #require(app.read?.analysis)
                let sessionToDo = analysis.next?.scheduledToday == true && analysis.block?.week(of: Today.december(16)) != .deload
                #expect(analysis.actions.contains { $0.kind == .fasting } == sessionToDo)
            }
        }

        @Test func aLifeModeFromMacroIsKept() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip()
                try phone.write([trip], .lifeModes)
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.map(\.id) == [trip.id])
                #expect(try Self.periods(app).map(\.id) == [trip.id])
            }
        }

        @Test func aDeleteInMacroHolds() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip(at: Self.now - Self.minute)
                try phone.write([trip], .lifeModes)
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.count == 1)
                try phone.write([trip.deleted(at: Self.date(Self.now))], .lifeModes, at: Self.now + 1)
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.isEmpty == true && app.read?.analysis?.life.active.isEmpty == true)
                #expect(try Self.periods(app).first?.isDeleted == true && phone.files.read(.lifeModes)?.first?.isDeleted == true)
                let next = try phone.open()
                _ = try phone.status(next)
                #expect(next.read?.lifeModes.isEmpty == true)
            }
        }

        @Test func aDeleteHereIsShared() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip(by: .liftTrack)
                try app.save([LifeModeRecord(trip)])
                _ = try phone.status(app)
                #expect(phone.files.read(.lifeModes)?.map(\.id) == [trip.id])
                try phone.handBack()
                let sheet = try LifeModeSheetTests.lifeMode(app, period: trip.id.uuidString)
                #expect(try LifeModeSheetTests.lifeMode(app, "delete", draft: sheet.draft).done != nil)
                _ = try phone.status(app)
                #expect(app.read?.lifeModes.isEmpty == true && phone.files.read(.lifeModes)?.map(\.isDeleted) == [true])
                // Stadig Macro still has its old copy.
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.isEmpty == true && phone.files.read(.lifeModes)?.first?.isDeleted == true)
            }
        }

        @Test func theNewestEditWins() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                var trip = Self.trip(by: .liftTrack)
                try app.save([LifeModeRecord(trip)])
                _ = try phone.status(app)
                trip.end = Today.december(26)
                trip.updatedAt = Self.date(Self.now + Self.minute)
                try phone.write([trip], .lifeModes, at: Self.now + Self.minute)
                try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                #expect(app.read?.lifeModes.first?.end == Today.december(26))
                // And the one made here after it in turn, though the phone's clock has been set back an hour since.
                let sheet = try LifeModeSheetTests.lifeMode(app, period: trip.id.uuidString)
                let edited = Self.with(sheet.draft) { $0.end = "2026-12-24" }
                #expect(try LifeModeSheetTests.lifeMode(app, "save", draft: edited, at: Self.now - 60 * Self.minute).done != nil)
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.first?.end == Today.december(24))
            }
        }

        /// Stadig Macro's period is only in what was read, the store having refused it, and the phone's clock has been set back since.
        @Test(arguments: ["save", "delete"]) func anEditGoesPastACopyTheStoreDoesntHave(action: String) throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip(at: Self.now + 90 * Self.minute)
                try phone.write([trip], .lifeModes, at: Self.now + 90 * Self.minute)
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                try phone.hand(to: app, at: Self.now + 91 * Self.minute)
                #expect(try Self.periods(app).isEmpty)
                let sheet = try LifeModeSheetTests.lifeMode(app, period: trip.id.uuidString)
                let edited = Self.with(sheet.draft) { $0.end = "2026-12-24" }
                #expect(try LifeModeSheetTests.lifeMode(app, action, draft: edited).done != nil)
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.map(\.end) == (action == "save" ? [Today.december(24)] : []))
            }
        }

        @Test func aDamagedStampLosesToEdits() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip()
                try phone.write([trip], .lifeModes)
                let url = phone.macro.directory.appending(path: SharedKey.lifeModes.path)
                let stamp = "\"updatedAt\":\(trip.updatedAt.wholeMilliseconds)"
                let text = try String(contentsOf: url, encoding: .utf8)
                #expect(text.contains(stamp))
                try Data(text.replacing(stamp, with: "\"updatedAt\":1e300").utf8).write(to: url)
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.map(\.id) == [trip.id])
                let sheet = try LifeModeSheetTests.lifeMode(app, period: trip.id.uuidString)
                let edited = Self.with(sheet.draft) { $0.end = "2026-12-26" }
                try LifeModeSheetTests.lifeMode(app, "save", draft: edited)
                // The damaged copy again, as an old backup would bring it.
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.first?.end == Today.december(26))
                #expect(phone.files.read(.lifeModes)?.first?.end == Today.december(26))
            }
        }

        @Test func aRestoredProfileWithNoRealDateIsTheOldest() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                var theirs = try #require(app.read?.profile)
                theirs.heightCm = 171
                try phone.write(theirs, .profile, at: Self.now + 1)
                let url = phone.macro.directory.appending(path: SharedKey.profile.path)
                let stamp = "\"updatedAt\":\(theirs.updatedAt.wholeMilliseconds)"
                let text = try String(contentsOf: url, encoding: .utf8)
                #expect(text.contains(stamp))
                try Data(text.replacing(stamp, with: "\"updatedAt\":1e300").utf8).write(to: url)
                try phone.hand(to: app)
                #expect(app.read?.profile?.heightCm == 180 && phone.files.read(.profile)?.heightCm == 180)
            }
        }

        // MARK: Publishing

        @Test func theScoresFileIsWrittenOnceADayThatChanges() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try app.save([MobilityRecord(MobilityResult(test: .toeTouch, day: Today.december(16), value: 2), updatedAt: Self.date(Self.now))])
                _ = try phone.status(app)
                let first = try #require(phone.files.envelope(.scores(.liftTrack)))
                let days = try #require(app.read?.scoreDays)
                #expect(first.payload == ScoreHistory(app: .liftTrack, days: days, today: Today.december(16)) && !first.payload.isEmpty)
                _ = try phone.status(app, at: Self.now + Self.minute)
                _ = try phone.status(try phone.open(), at: Self.now + 2 * Self.minute)
                #expect(phone.files.envelope(.scores(.liftTrack))?.writtenAt == first.writtenAt)
                _ = try phone.status(app, at: Self.now + Self.day)
                let next = try #require(phone.files.envelope(.scores(.liftTrack)))
                #expect(next.writtenAt > first.writtenAt && next.payload != first.payload)
            }
        }

        /// Stadig Macro takes a file that's later than its copy. So each of the five is dated past the one there was, though the phone's clock
        /// has been set back since: here from half past midnight to eleven the evening before.
        @Test func aClockSetBackHoldsNoFileBack() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip(by: .liftTrack)
                func change(_ day: Int, end: Int, reach: Double, minutes: Int, at millis: Int64) throws {
                    let now = Self.date(millis)
                    try app.save([LifeModeRecord(Self.with(trip) { ($0.end, $0.updatedAt) = (Today.december(end), now) })])
                    try app.save([MobilityRecord(MobilityResult(test: .toeTouch, day: Today.december(day), value: reach), updatedAt: now)])
                    let profile = Self.with(try ProfileEditTests.stored(app)) { ($0.schedule.minutesPerSession, $0.updatedAt) = (minutes, now) }
                    try app.save([ProfileRecord(profile)])
                    _ = try phone.status(app, at: millis)
                }
                let (late, back) = (try Today.decemberAt(17, 0, 30), try Today.decemberAt(16, 23))
                try change(17, end: 25, reach: 2, minutes: 75, at: late)
                try phone.handBack(at: late)
                let before = Self.bytes(phone)
                #expect(phone.macro.allFiles() == before)
                // The calendar is the block and its deloads.
                try PlanScreenTests.addTrainingBlock(app, from: Today.december(16))
                try change(16, end: 27, reach: 9, minutes: 90, at: back)
                try phone.handBack(at: back)
                let files = Self.bytes(phone)
                for path in SharedExchange.served(by: .liftTrack) {
                    #expect(files[path] != nil && files[path] != before[path], "\(path) has something new")
                    #expect(phone.macro.allFiles()[path] == files[path], "and Stadig Macro has it: \(path)")
                    // Life modes get across whatever their file's date, period by period, and it's later all the same.
                    let (then, since) = (try Self.writtenAt(before[path]), try Self.writtenAt(files[path]))
                    #expect(since > then, "\(path) says it's later")
                }
            }
        }

        /// A file where the app's own folder of them should be: neither its scores nor its summary can be written.
        private static func block(_ phone: Phone) throws -> URL {
            let folder = phone.shared.appending(path: "apps/liftTrack")
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: folder)
            return folder
        }

        @Test func aFailedSummaryStillWritesTheCalendar() throws {
            try Self.phone { phone in
                _ = try Self.block(phone)
                let app = try phone.setUp()
                #expect(phone.files.read(.summary(.liftTrack)) == nil)
                #expect(phone.files.read(.calendar)?.currentBlock != nil && phone.files.read(.profile) == app.read?.profile)
            }
        }

        @Test func aFailedPublishFailsNoScreenAndIsTriedAgain() throws {
            try Self.phone { phone in
                let blocked = try Self.block(phone)
                let app = try phone.setUp()
                let (status, writes) = (try phone.status(app), app.sharedWrites())
                #expect(status.onboarded)
                #expect(try Today.today(app, Self.now).hasBlock)
                #expect(app.publishing.refused == [SharedKey.summary(.liftTrack).path] || app.publishing.refused.count == 2)
                try FileManager.default.removeItem(at: blocked)
                // The next analysis, for whatever reason, though the summary says what it did: here for a score of Stadig Macro's.
                try phone.write(Self.summary(vitality: 70), .summary(.macroTrack))
                let read = try phone.hand(to: app, at: Self.now + Self.minute).status
                #expect(phone.files.read(.summary(.liftTrack)) != nil && app.publishing.refused.isEmpty && app.sharedWrites() > writes)
                // What's published is nothing the person did: a day on it's all written again, and no screen has anything new for it.
                let published = app.sharedWrites()
                #expect(try phone.status(app, at: Self.now + Self.day).revision == read.revision && app.sharedWrites() > published)
            }
        }

        // MARK: Reading

        @Test func readingWithNothingNewKeepsTheRevision() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try phone.write([Self.trip()], .lifeModes)
                try phone.write(Self.summary(vitality: 70), .summary(.macroTrack))
                let first = try phone.hand(to: app)
                try phone.handBack()
                let (files, writes) = (Self.bytes(phone), app.sharedWrites())
                let second = try phone.hand(to: app)
                #expect(second.changed == 0 && second.status == first.status)
                #expect(Self.bytes(phone) == files && app.sharedWrites() == writes)
            }
        }

        /// The first thing a launch asks can be this. A session left past its window is closed by it as by any other call.
        @Test func aSessionLeftOpenIsClosedByAReadingToo() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try TodayAnswersTests.debug(app) { ($0.startSession, $0.sessionAt) = (true, "rest") }
                try #require(app.live != nil)
                let next = try phone.open()
                let status = try phone.hand(to: next, at: Self.now + 7 * 60 * Self.minute).status
                #expect(status.summary != nil && next.read?.sessions.count == 1)
            }
        }

        @Test func readingSomethingNewMovesItOnce() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let before = try phone.status(app).revision
                try phone.write([Self.trip()], .lifeModes)
                try phone.write(Self.summary(vitality: 70), .summary(.macroTrack))
                let read = try phone.hand(to: app)
                #expect(read.changed == 2 && read.status.revision == before + 1)
                #expect(try phone.status(app).revision == before + 1)
                #expect(app.read?.standings?.lines.first { $0.stat == .vitality }?.score == 70)
            }
        }

        @Test func takingTheSameFileTwiceChangesNothing() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try phone.write(Self.summary(vitality: 70), .summary(.macroTrack))
                let path = SharedKey.summary(.macroTrack).path
                let file = [UInt8](try Data(contentsOf: phone.macro.directory.appending(path: path)))
                #expect(try app.takeShared(path: path, file: file, nowMillis: Self.now))
                #expect(try !app.takeShared(path: path, file: file, nowMillis: Self.now))
                // What Stadig Macro doesn't hand over, and what's no file of either's.
                #expect(try !app.takeShared(path: SharedKey.calendar.path, file: file, nowMillis: Self.now))
                #expect(try !app.takeShared(path: path, file: [UInt8]("{".utf8), nowMillis: Self.now))
                #expect(try Data(contentsOf: phone.shared.appending(path: path)) == Data(file))
            }
        }

        @Test func ownWritesAreCountedAndTakenOnesArent() throws {
            try Self.phone { phone in
                let app = try phone.open()
                _ = try phone.status(app)
                #expect(app.sharedWrites() == 0 && Self.bytes(phone).isEmpty, "nobody is set up")
                _ = try LiftAppTests.finish(app, Today.answers, nowMillis: Self.now)
                _ = try phone.status(app)
                let mine = app.sharedWrites()
                #expect(mine >= 3)
                try phone.write(Self.summary(vitality: 70), .summary(.macroTrack))
                try phone.hand(to: app)
                #expect(app.sharedWrites() == mine)
                // One from each: the list of both is this app's writing, and so is what follows from it, such as the calendar.
                let modes = SharedKey.lifeModes.path
                let changes: [() throws -> Void] = [
                    { try app.save([LifeModeRecord(Self.trip(by: .liftTrack))]) },
                    { try phone.write([Self.trip()], .lifeModes, at: Self.now + 5) },
                ]
                for change in changes {
                    let (files, writes) = (Self.bytes(phone), app.sharedWrites())
                    try change()
                    try phone.hand(to: app)
                    let written = Self.bytes(phone).filter { files[$0.key] != $0.value }.keys
                    #expect(written.contains(modes) && app.sharedWrites() == writes + Int64(written.count), "\(written.sorted())")
                }
                #expect(phone.files.read(.lifeModes)?.count == 2)
            }
        }

        @Test func aLaunchThatKeepsNothingTouchesNoRealFile() throws {
            try Self.phone { phone in
                let folder: URL
                do {
                    let app = try LiftApp(path: phone.folder.appending(path: "lift.sqlite").path, sharedPath: phone.shared.path, inMemory: true)
                    _ = try LiftAppTests.finish(app, Today.answers, nowMillis: Self.now)
                    _ = try phone.status(app)
                    folder = app.sharedFiles.directory
                    #expect(app.sharedFiles.read(.profile) != nil && folder.path.hasPrefix(FileManager.default.temporaryDirectory.path))
                    let other = try LiftApp(path: "", sharedPath: "", inMemory: true)
                    #expect(other.sharedFiles.directory != folder)
                    #expect(FileManager.default.fileExists(atPath: folder.path), "this process runs still")
                }
                #expect(!FileManager.default.fileExists(atPath: folder.path), "gone with its handle")
                #expect(!FileManager.default.fileExists(atPath: phone.shared.path))
                // What a launch that was killed left: no process has this number.
                let all = folder.deletingLastPathComponent()
                // And one that runs, though it's nobody's to ask about: the first there is.
                let (left, running) = (all.appending(path: "\(Int32.max)-left"), all.appending(path: "1-\(UUID().uuidString)"))
                defer { try? FileManager.default.removeItem(at: running) }
                for folder in [left, running] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
                _ = try LiftApp(path: "", sharedPath: "", inMemory: true)
                #expect(!FileManager.default.fileExists(atPath: left.path) && FileManager.default.fileExists(atPath: running.path))
            }
        }

        /// Every analysis reads the files, and finds the same.
        @Test func theLogHearsOfAFileOnce() throws {
            try Self.phone { phone in
                try phone.write(Self.summary(vitality: 70), .summary(.macroTrack))
                try phone.write([Self.trip()], .lifeModes)
                let files = phone.macro.directory
                try Data("{".utf8).write(to: files.appending(path: SharedKey.lifeModes.path))
                let summary = files.appending(path: SharedKey.summary(.macroTrack).path)
                let newer = try String(contentsOf: summary, encoding: .utf8).replacing("\"schemaVersion\":1", with: "\"schemaVersion\":99")
                try Data(newer.utf8).write(to: summary)
                let told = ToldOf()
                let heard = LiftApp.files(at: files) { problem in told.problems.withLock { $0.append(problem) } }
                for _ in 0..<3 { #expect(heard.read(.lifeModes) == nil && heard.read(.summary(.macroTrack)) == nil) }
                #expect(told.problems.withLock(\.count) == 2)
            }
        }

        private final class ToldOf: Sendable { let problems = Mutex<[SharedFileProblem]>([]) }

        @Test func cutOffBetweenTheStoreAndTheFileIsFinishedNextTime() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let (mine, theirs) = (Self.trip(by: .liftTrack), Self.trip())
                try phone.write([theirs], .lifeModes)
                try phone.hand(to: app)
                // In the store, and the app was closed before the file: it has only what came.
                try app.database.save([LifeModeRecord(mine)])
                let next = try phone.open()
                _ = try phone.status(next)
                #expect(Set(phone.files.read(.lifeModes)?.map(\.id) ?? []) == [mine.id, theirs.id])
                #expect(next.read?.lifeModes.count == 2)
            }
        }

        @Test func arrivedPeriodsCountWhenTheStoreRefusesThem() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip()
                try phone.write([trip], .lifeModes)
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                let read = try phone.hand(to: app)
                #expect(app.read?.lifeModes.map(\.id) == [trip.id] && read.status.onboarded)
                #expect(try Self.periods(app).isEmpty && app.publishing.refused == [LifeModeRecord.kind])
                // The next read tries again, though nothing is new to a screen.
                let again = try phone.hand(to: app)
                #expect(try Self.periods(app).map(\.id) == [trip.id] && again.status == read.status && app.publishing.refused.isEmpty)
            }
        }

        /// Stadig Macro is set up here from its first day, before it has a score to give, and for as long as it says something about now.
        @Test(arguments: [70, nil]) func macrosScoresGoAfterFourWeeks(vitality: Int?) throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try phone.write(Self.summary(vitality: vitality.map(Double.init)), .summary(.macroTrack))
                try phone.hand(to: app)
                func shape(_ days: Int64) throws -> ShapeScreen {
                    try ProgressScreenTests.shape(app, at: Self.now + days * Self.day)
                }
                let fresh = try shape(28)
                let row = try ProgressScreenTests.row(fresh, "vitality")
                #expect(!fresh.waiting && !row.getMacro && row.line.score == vitality)
                let old = try shape(29)
                let gone = try ProgressScreenTests.row(old, "vitality")
                #expect(old.waiting && gone.getMacro && gone.line.score == nil)
            }
        }

        /// How Vitality has moved is in Stadig Macro's own scores, day by day.
        @Test func macrosScoresSayHowTheyMoved() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try phone.write(Self.summary(vitality: 70), .summary(.macroTrack))
                try phone.hand(to: app)
                func points() throws -> Int? { try ProgressScreenTests.row(try ProgressScreenTests.shape(app), "vitality").line.change?.points }
                #expect(try points() == nil)
                let days = [ScorePoint(day: Today.december(1), score: 61), ScorePoint(day: Today.december(16), score: 70)]
                try phone.write(ScoreHistory(app: .macroTrack, stats: [.vitality: days]), .scores(.macroTrack))
                try phone.hand(to: app)
                #expect(try points() == 9)
            }
        }

        // MARK: What someone trains by

        @Test func anInjuryFromMacroLeavesItsExercisesOut() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let knee = LifeModePeriod(
                    kind: .injury(Injury(parts: [InjuredPart(.knee)], severity: .severe)), start: Today.december(16), createdBy: .macroTrack,
                    updatedAt: Self.date(Self.now))
                try phone.write([knee], .lifeModes)
                try phone.hand(to: app)
                #expect(app.read?.analysis?.life.active.map(\.id) == [knee.id])
                let squat = try ExerciseScreenTests.page(app, "barbell-back-squat")
                #expect(squat.standing?.injuries == [InjurySayView(periodID: knee.id.uuidString, summary: "Knee, severe", out: true)])
            }
        }

        @Test func anIllnessFromMacroCounts() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let ill = LifeModePeriod(
                    kind: .illness(.systemic), start: Today.december(16), createdBy: .macroTrack, updatedAt: Self.date(Self.now))
                let before = try Today.today(app, Self.now)
                try phone.write([ill], .lifeModes)
                try phone.hand(to: app)
                let after = try Today.today(app, Self.now)
                #expect(before.banners.isEmpty && after.banners.map(\.kind) == ["illness"])
                #expect(after.session != before.session || after.note != before.note, "it's a day to rest")
            }
        }

        @Test func anInjurySurvivesADamagedFile() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let knee = LifeModePeriod(
                    kind: .injury(Injury(parts: [InjuredPart(.knee)], severity: .severe)), start: Today.december(16), createdBy: .macroTrack,
                    updatedAt: Self.date(Self.now))
                try phone.write([knee], .lifeModes)
                try phone.hand(to: app)
                let url = phone.shared.appending(path: SharedKey.lifeModes.path)
                for damage in ["", "{", #"{"schemaVersion":2,"writtenBy":"macroTrack","writtenAt":1,"payload":7}"#] {
                    try Data(damage.utf8).write(to: url)
                    let next = try phone.open()
                    _ = try phone.status(next)
                    #expect(next.read?.lifeModes.map(\.id) == [knee.id], "\(damage)")
                    #expect(phone.files.read(.lifeModes)?.map(\.id) == [knee.id], "written again: \(damage)")
                }
                // And one that's gone.
                try FileManager.default.removeItem(at: url)
                let next = try phone.open()
                _ = try phone.status(next)
                #expect(next.read?.lifeModes.map(\.id) == [knee.id] && phone.files.read(.lifeModes)?.map(\.id) == [knee.id])
            }
        }

        @Test func aTombstoneBeatsAnOlderCopy() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip(at: Self.now - Self.minute)
                try app.save([LifeModeRecord(trip.deleted(at: Self.date(Self.now)))])
                _ = try phone.status(app)
                try phone.write([trip], .lifeModes, at: Self.now + Self.minute)
                try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                #expect(app.read?.lifeModes.isEmpty == true && app.read?.allLifeModes.map(\.isDeleted) == [true])
            }
        }

        @Test func aSaveOverAPeriodMacroDeletedIsDone() throws {
            for action in ["save", "end"] {
                try Self.phone { phone in
                    let app = try phone.setUp()
                    let trip = LifeModePeriod(
                        kind: .vacation, start: Today.december(14), end: Today.december(25), createdBy: .macroTrack,
                        updatedAt: Self.date(Self.now - Self.minute))
                    try phone.write([trip], .lifeModes)
                    try phone.hand(to: app)
                    let sheet = try LifeModeSheetTests.lifeMode(app, period: trip.id.uuidString)
                    try phone.write([trip.deleted(at: Self.date(Self.now))], .lifeModes, at: Self.now + 1)
                    // The store refuses the tombstone, so only what was read has it.
                    app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                    try phone.hand(to: app)
                    #expect(try LifeModeSheetTests.lifeMode(app, action, draft: sheet.draft).done != nil, "\(action)")
                    _ = try phone.status(app)
                    #expect(app.read?.lifeModes.isEmpty == true && phone.files.read(.lifeModes)?.first?.isDeleted == true, "\(action)")
                }
            }
        }

        // MARK: A save between the taking and the reading

        /// Whether the files are read before About you's save or by it, both edits are kept: made over what was held, the save would be the
        /// later profile, and take Stadig Macro's height with it.
        @Test(arguments: [true, false]) func aProfilesSaveKeepsWhatCameBeforeIt(read: Bool) throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let typed = try ProfileEditTests.edit(app, try ProfileEditTests.open(app)) { $0.draft.experience = "experienced" }
                try phone.write(Self.inMacro(try #require(app.read?.profile)) { $0.heightCm = 171 }, .profile, at: Self.now + Self.minute)
                let later = Self.now + 2 * Self.minute
                if read { try phone.hand(to: app, at: later) } else { #expect(try phone.take(into: app, at: later) == 1) }
                let revision = app.revision
                #expect(try ProfileEditTests.edit(app, typed, save: true, at: later).draft.heightCm == 171)
                #expect(app.revision > revision)
                try phone.hand(to: app, at: later + Self.minute)
                try phone.handBack(at: later + Self.minute)
                let profiles = [app.read?.profile, try ProfileEditTests.stored(app), phone.files.read(.profile), phone.macro.read(.profile)]
                for profile in profiles { #expect(profile?.heightCm == 171 && profile?.experience == .experienced) }
            }
        }

        /// An injury's end is put off in Stadig Macro, and an exercise allowed on it here. With a trip here that Stadig Macro hasn't had, the
        /// file that's taken is written anew, with both, and is no less to be read for that.
        @Test(arguments: [true, false], [true, false]) func anAnswerKeepsWhatCameBeforeIt(read: Bool, withATrip: Bool) throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                if withATrip {
                    try app.save([LifeModeRecord(Self.trip(by: .liftTrack))])
                    _ = try phone.status(app)
                }
                let knee = LifeModePeriod(
                    kind: .injury(Injury(parts: [InjuredPart(.knee)], severity: .severe)), start: Today.december(14), end: Today.december(20),
                    createdBy: .macroTrack, updatedAt: Self.date(Self.now - 2 * Self.minute))
                try phone.write([knee], .lifeModes)
                try phone.hand(to: app)
                let since = Self.with(knee) { ($0.end, $0.updatedAt) = (Today.december(30), Self.date(Self.now - Self.minute)) }
                try phone.write([since], .lifeModes, at: Self.now + 1)
                if read { try phone.hand(to: app) } else { #expect(try phone.take(into: app) == 1) }
                try PlanAnswersTests.answer(app, "allow") { ($0.exerciseID, $0.periodID) = ("barbell-back-squat", knee.id.uuidString) }
                try phone.hand(to: app)
                let kept = try #require(app.read?.lifeModes.first { $0.id == knee.id })
                #expect(app.read?.lifeModes.count == (withATrip ? 2 : 1))
                #expect(kept.end == Today.december(30) && kept.updatedAt > since.updatedAt)
                #expect(try ExerciseScreenTests.page(app, "barbell-back-squat").standing?.injuries.first?.out != true)
            }
        }

        /// One that was deleted in Stadig Macro stays so, though its sheet was open here and is saved after.
        @Test(arguments: [true, false]) func aDeleteThatCameBeforeASaveHolds(read: Bool) throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let trip = Self.trip(at: Self.now - 2 * Self.minute)
                try phone.write([trip], .lifeModes)
                try phone.hand(to: app)
                let sheet = try LifeModeSheetTests.lifeMode(app, period: trip.id.uuidString)
                try phone.write([trip.deleted(at: Self.date(Self.now - Self.minute))], .lifeModes, at: Self.now + 1)
                if read { try phone.hand(to: app) } else { #expect(try phone.take(into: app) == 1) }
                #expect(try LifeModeSheetTests.lifeMode(app, "save", draft: sheet.draft).done != nil)
                try phone.hand(to: app)
                #expect(app.read?.lifeModes.isEmpty == true && phone.files.read(.lifeModes)?.map(\.isDeleted) == [true])
            }
        }

        /// A question that comes between two files has the first of them, and the second is read after it. Whoever asks for the reading then
        /// hears that the screens have changed, though those questions read it all before.
        @Test func whatAQuestionReadIsToldAfterIt() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let before = try phone.status(app)
                try phone.write(Self.inMacro(try #require(app.read?.profile)) { $0.heightCm = 171 }, .profile, at: Self.now + Self.minute)
                let later = Self.now + 2 * Self.minute
                #expect(try phone.take(into: app, at: later) == 1)
                _ = try app.todayJSON(minutes: 0, nowMillis: later, zoneID: Today.oslo)
                #expect(app.read?.profile?.heightCm == 171 && app.read?.lifeModes == [])
                try phone.write([Self.trip()], .lifeModes, at: Self.now + Self.minute)
                #expect(try phone.take(into: app, at: later) == 1)
                _ = try app.settingsJSON(nowMillis: later, zoneID: Today.oslo)
                #expect(app.read?.profile?.heightCm == 171 && app.read?.lifeModes.count == 1)
                let told = try phone.hand(to: app, at: later)
                #expect(told.changed == 0 && told.status.revision == before.revision + 2)
                #expect(try phone.hand(to: app, at: later).status == told.status)
            }
        }

        /// The store can't give its own life modes for a while. About you is saved, over the profile that came, and nothing that came counts
        /// as read until it all is. A trip of this app's own that the file has lost meanwhile still counts.
        @Test func aReadingThatFailsFailsNoSave() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let own = Self.trip(by: .liftTrack)
                try app.save([LifeModeRecord(own)])
                _ = try phone.status(app)
                try phone.files.remove(.lifeModes)
                let typed = try ProfileEditTests.edit(app, try ProfileEditTests.open(app)) { $0.draft.experience = "experienced" }
                try phone.write(Self.inMacro(try #require(app.read?.profile)) { $0.heightCm = 171 }, .profile, at: Self.now + Self.minute)
                try phone.write([Self.trip()], .lifeModes, at: Self.now + Self.minute)
                let later = Self.now + 2 * Self.minute
                app.beforeReadOf = { $0 is LifeModeRecord.Type ? .storage("gone") : nil }
                #expect(try phone.take(into: app, at: later) == 2)
                #expect(throws: LiftCoreError.self) { try app.readSharedJSON(nowMillis: later, zoneID: Today.oslo) }
                #expect(app.sharedIsStale && app.read?.lifeModes.count == 2 && app.read?.lifeModes.contains(own) == true)
                #expect(try ProfileEditTests.edit(app, typed, save: true, at: later).done != nil)
                #expect(throws: LiftCoreError.self) { try app.readSharedJSON(nowMillis: later, zoneID: Today.oslo) }
                app.beforeReadOf = nil
                try phone.hand(to: app, at: later + Self.minute)
                #expect(try !app.sharedIsStale && Self.periods(app).count == 2 && app.read?.lifeModes.count == 2)
                try phone.handBack(at: later + Self.minute)
                let profiles = [app.read?.profile, try ProfileEditTests.stored(app), phone.files.read(.profile), phone.macro.read(.profile)]
                for profile in profiles { #expect(profile?.heightCm == 171 && profile?.experience == .experienced) }
            }
        }

        // MARK: The profile

        @Test func aDamagedProfileLeavesLiftsOwn() throws {
            try Self.phone { phone in
                let own = try #require(try phone.setUp().read?.profile)
                let url = phone.shared.appending(path: SharedKey.profile.path)
                for damage in ["{", #"{"schemaVersion":1,"writtenBy":"macroTrack","writtenAt":9e12,"payload":{}}"#] {
                    try Data(damage.utf8).write(to: url)
                    let next = try phone.open()
                    _ = try phone.status(next)
                    #expect(next.read?.profile == own && phone.files.read(.profile) == own, "\(damage)")
                }
                // From a newer app than this: left alone, and nothing is taken of it.
                let newer = Data(#"{"schemaVersion":99,"writtenBy":"macroTrack","writtenAt":9e12,"payload":{}}"#.utf8)
                try newer.write(to: url)
                let next = try phone.open()
                _ = try phone.status(next)
                #expect(try next.read?.profile == own && Data(contentsOf: url) == newer)
            }
        }

        /// Only Stadig Lift's page edits the training days, so a copy with others in it doesn't change them, here or in the file.
        @Test func aHeightChangedInMacroIsTakenUpAndTheTrainingDaysArent() throws {
            try Self.phone { phone in
                let app = try phone.setUp(Today.withBJJ)
                let own = try #require(app.read?.profile)
                try #require(!own.recurring.isEmpty)
                var theirs = own
                theirs.heightCm = 171
                theirs.schedule.daysPerWeek = 2
                theirs.recurring = []
                theirs.updatedAt = Self.date(Self.now + Self.minute)
                try phone.write(theirs, .profile, at: Self.now + Self.minute)
                let read = try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                #expect(app.read?.profile?.heightCm == 171)
                #expect(app.read?.profile?.schedule == own.schedule && app.read?.profile?.recurring == own.recurring)
                let shared = try #require(phone.files.read(.profile))
                #expect(shared.heightCm == 171 && shared.schedule == own.schedule && shared.recurring == own.recurring)
                // Kept, and settled: neither app has anything left to say.
                #expect(try app.database.all(ProfileRecord.self).map(\.profile.heightCm) == [171])
                try phone.handBack(at: Self.now + 3 * Self.minute)
                let writes = app.sharedWrites()
                #expect(try phone.hand(to: app, at: Self.now + 4 * Self.minute).status == read.status && app.sharedWrites() == writes)
                #expect(phone.macro.read(.profile)?.schedule == own.schedule)
            }
        }

        /// The days made five, Stadig Lift installed again, and a backup from before that restored: the later profile is Stadig Lift's own,
        /// which Stadig Macro kept, so its days stand, whether something else came with them or not.
        @Test(arguments: [nil, 171]) func itsOwnLaterDaysOutliveAnOldBackup(height: Double?) throws {
            try Self.phone { phone in
                var app = try phone.setUp()
                let made = try DataTests.backup(app, in: phone.folder.appending(path: "backup"))
                let later = Self.with(try ProfileEditTests.stored(app)) {
                    $0.schedule.daysPerWeek = 5
                    if let height { $0.heightCm = height }
                    $0.updatedAt = Self.date(Self.now + Self.minute)
                }
                try #require(try ProfileEditTests.stored(app).schedule.daysPerWeek != 5)
                try app.save([ProfileRecord(later)])
                _ = try phone.status(app, at: Self.now + Self.minute)
                try phone.handBack(at: Self.now + Self.minute)
                try #require(phone.macro.envelope(.profile)?.writtenBy == .liftTrack)

                app = try phone.installAgain()
                try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                try DataTests.restore(app, URL(fileURLWithPath: made.path), at: Self.now + 3 * Self.minute)
                try phone.hand(to: app, at: Self.now + 4 * Self.minute)
                try phone.handBack(at: Self.now + 5 * Self.minute)
                let profiles = [app.read?.profile, try ProfileEditTests.stored(app), phone.files.read(.profile), phone.macro.read(.profile)]
                for profile in profiles { #expect(profile?.schedule.daysPerWeek == 5 && profile?.heightCm == later.heightCm) }
            }
        }

        /// Each app has made an edit in the same millisecond: they end up with one of them, and not each with its own.
        @Test func twoEditsOfTheSameMomentEndAsOne() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let own = try #require(app.read?.profile)
                try phone.write(Self.with(own) { ($0.heightCm, $0.sex) = (171, .female) }, .profile, at: Self.now + Self.minute)
                try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                #expect(try app.read?.profile?.heightCm == 171 && ProfileEditTests.stored(app).sex == .female)
                // And that's that: it isn't taken up again, nor sent back.
                let writes = app.sharedWrites()
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                try phone.hand(to: app, at: Self.now + 3 * Self.minute)
                #expect(app.database.nextCommitFailure != nil && app.sharedWrites() == writes)
                app.database.nextCommitFailure = nil
            }
        }

        /// The profile Stadig Macro has a minute on from `own`, with `change` made to it there.
        private static func inMacro(_ own: SharedProfile, _ change: (inout SharedProfile) -> Void) -> SharedProfile {
            var theirs = own
            change(&theirs)
            theirs.updatedAt = date(now + minute)
            return theirs
        }

        /// It keeps who made it and its dates, goes back to nobody as this app's news, and once read there's nothing more to do.
        @Test func takingAProfileUpIsntAnEdit() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let theirs = Self.inMacro(try #require(app.read?.profile)) {
                    ($0.heightCm, $0.createdBy, $0.createdAt) = (171, .macroTrack, Self.date(Self.now - 40 * Self.day))
                }
                try phone.write(theirs, .profile, at: Self.now + Self.minute)
                let path = SharedKey.profile.path
                let first = try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                #expect(try app.read?.profile == theirs && ProfileEditTests.stored(app) == theirs)
                #expect(Self.bytes(phone)[path] == phone.macro.allFiles()[path], "It's the file as it came")

                let (writes, files) = (app.sharedWrites(), Self.bytes(phone))
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                let second = try phone.hand(to: app, at: Self.now + 3 * Self.minute)
                #expect(second.changed == 0 && second.status == first.status)
                #expect(app.sharedWrites() == writes && Self.bytes(phone) == files)
                #expect(app.database.nextCommitFailure != nil, "Nothing was saved either")
                app.database.nextCommitFailure = nil

                try ProfileEditTests.edit(app, try ProfileEditTests.open(app), save: true) { $0.draft.sex = "female" }
                _ = try phone.status(app)
                for profile in [try ProfileEditTests.stored(app), try #require(phone.files.read(.profile))] {
                    #expect(profile.sex == .female && profile.createdBy == .macroTrack && profile.createdAt == theirs.createdAt)
                    #expect(profile.updatedAt > theirs.updatedAt)
                }
            }
        }

        /// About you is open with changes and half a year typed: they stay, and the save puts them on the profile that came. A goal changed
        /// in both is the page's, as on iOS. A profile has one stamp and not one for each field, so which came last can't be told, and the
        /// page's is the one the person has in front of them.
        @Test func aProfileThatArrivesDuringAnEditLeavesWhatWasTyped() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                let own = try #require(app.read?.profile)
                let typed = try ProfileEditTests.edit(app, try ProfileEditTests.open(app)) {
                    ($0.draft.sex, $0.draft.goals) = ("female", ["moreMobile"])
                    $0.typing.birthYear = "199"
                }
                let theirs = Self.inMacro(own) { ($0.heightCm, $0.experience, $0.goals) = (171, .novice, [.leaner]) }
                try phone.write(theirs, .profile, at: Self.now + Self.minute)
                try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                let open = try ProfileEditTests.edit(app, typed)
                #expect(open.draft.sex == "female" && open.typing.birthYear == "199" && open.refused == ["birthYear"])
                try ProfileEditTests.edit(app, open, save: true)
                let saved = try ProfileEditTests.stored(app)
                #expect(saved.sex == .female && saved.goals == [.moreMobile] && saved.birthYear == own.birthYear)
                #expect(saved.heightCm == 171 && saved.experience == .novice)
            }
        }

        /// A height typed in metres, or damaged: it's no news of the person. The rest of the profile is, and what this app has goes in the
        /// file for it once there's a reason to write one (`days`, which only this app edits).
        @Test(arguments: ["1e300", "-5", "1.8"], [nil, 2]) func aNumberNobodyCouldHaveIsntTakenUp(height: String, days: Int?) throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try ProfileEditTests.elsewhere(app) { ($0.heightCm, $0.birthYear) = (180, 1990) }
                _ = try phone.status(app)
                let theirs = Self.inMacro(try #require(app.read?.profile)) {
                    ($0.heightCm, $0.birthYear, $0.sex) = (171, 19_990, .female)
                    if let days { $0.schedule.daysPerWeek = days }
                }
                try phone.write(theirs, .profile, at: Self.now + Self.minute)
                let url = phone.macro.directory.appending(path: SharedKey.profile.path)
                let written = try String(contentsOf: url, encoding: .utf8)
                let impossible = written.replacing("\"heightCm\":171", with: "\"heightCm\":\(height)")
                try #require(impossible != written)
                try Data(impossible.utf8).write(to: url)

                for (reading, at) in [Self.now + 2 * Self.minute, Self.now + 3 * Self.minute].enumerated() {
                    try phone.hand(to: app, at: at)
                    for profile in [app.read?.profile, try ProfileEditTests.stored(app)] {
                        #expect(profile?.heightCm == 180 && profile?.birthYear == 1990 && profile?.sex == .female, "Reading \(reading)")
                    }
                }
                let next = try phone.open()
                _ = try phone.status(next, at: Self.now + 4 * Self.minute)
                #expect(next.read?.profile?.heightCm == 180 && next.read?.profile?.birthYear == 1990)
                if days != nil { #expect(phone.files.read(.profile)?.heightCm == 180 && phone.files.read(.profile)?.birthYear == 1990) }
            }
        }

        /// Emptied in Stadig Macro, a height is gone here as well: that's an answer, and one that can't be isn't.
        @Test func aHeightTakenOutInMacroIsTakenOutHere() throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                try ProfileEditTests.elsewhere(app) { $0.heightCm = 180 }
                _ = try phone.status(app)
                try phone.write(Self.inMacro(try #require(app.read?.profile)) { $0.heightCm = nil }, .profile, at: Self.now + Self.minute)
                try phone.hand(to: app, at: Self.now + 2 * Self.minute)
                #expect(try app.read?.profile?.heightCm == nil && ProfileEditTests.stored(app).heightCm == nil)
            }
        }

        /// Until somebody is set up here the shared profile is only what setup starts from.
        @Test func beforeSetupAProfileIsNotTakenUp() throws {
            try Self.phone { phone in
                let app = try phone.open()
                try phone.write(SharedProfile(heightCm: 171, createdBy: .macroTrack, updatedAt: Self.date(Self.now)), .profile)
                let status = try phone.hand(to: app).status
                #expect(!status.onboarded && app.read?.profile == nil && app.read?.shared.profile?.heightCm == 171)
                #expect(try app.database.all(ProfileRecord.self).isEmpty && app.sharedWrites() == 0)
            }
        }

        /// With `days` in it that aren't this app's, the file is later than the store as well: this app has put its own back in it.
        @Test(arguments: [nil, 2]) func anEditHereGoesOverMacrosWithTheClockSetBack(days: Int?) throws {
            try Self.phone { phone in
                let app = try phone.setUp()
                var theirs = try #require(app.read?.profile)
                theirs.heightCm = 171
                if let days { theirs.schedule.daysPerWeek = days }
                theirs.updatedAt = Self.date(Self.now + 90 * Self.minute)
                try phone.write(theirs, .profile, at: Self.now + 90 * Self.minute)
                try phone.hand(to: app, at: Self.now + 91 * Self.minute)
                let (file, stored) = (try #require(phone.files.read(.profile)), try ProfileEditTests.stored(app))
                #expect((file.updatedAt > stored.updatedAt) == (days != nil))
                // Back an hour and a half: the page is saved at `now`.
                let page = try ProfileEditTests.open(app)
                try ProfileEditTests.edit(app, page, save: true) { $0.draft.sex = "female" }
                _ = try phone.status(app)
                let shared = try #require(phone.files.read(.profile))
                #expect(shared.sex == .female && shared.heightCm == 171 && shared == app.read?.profile)
                try phone.hand(to: app)
                #expect(app.read?.profile?.sex == .female)
            }
        }

        // MARK: A backup

        /// What comes in with a backup is Stadig Macro's to read as well, and goes out with the restore's own analysis.
        @Test func whatABackupBringsIsShared() throws {
            try Self.phone { phone in
                let app = try phone.open()
                _ = try DataTests.status(app)
                #expect(phone.files.read(.profile) == nil && app.sharedWrites() == 0)
                try DataTests.restore(app)
                let profile = try #require(phone.files.read(.profile))
                #expect(profile == app.read?.profile && profile.heightCm == 171.5)
                let trips = try #require(phone.files.read(.lifeModes))
                #expect(trips.map(\.id) == app.read?.allLifeModes.map(\.id) && !trips.isEmpty)
                #expect(phone.files.read(.calendar)?.currentBlock?.start == Day(year: 2026, month: 10, day: 5))
                #expect(phone.files.read(.summary(.liftTrack)) != nil && phone.files.read(.scores(.liftTrack))?.isEmpty == false)
                #expect(app.sharedWrites() >= 5)
                // The same again brings nothing, so there's nothing to write.
                let (before, writes) = (Self.bytes(phone), app.sharedWrites())
                try DataTests.restore(app)
                let after = Self.bytes(phone)
                #expect(after.keys.filter { after[$0] != before[$0] } == [] && app.sharedWrites() == writes)
            }
        }

        /// A new phone, where Stadig Macro was first. What was changed or deleted there since the backup was made is the later of the two.
        @Test func aBackupGivesWayToWhatMacroDidSince() throws {
            let old = try LiftApp(path: "", inMemory: true)
            try DataTests.restore(old)
            let (trip, profile) = (try #require(old.read?.allLifeModes.first), try #require(old.read?.profile))
            try Self.phone { phone in
                let app = try phone.open()
                try phone.write([trip.deleted(at: Self.date(Self.now))], .lifeModes)
                try phone.write(Self.inMacro(profile) { ($0.heightCm, $0.schedule.daysPerWeek) = (172, 2) }, .profile)
                try phone.hand(to: app)
                #expect(try DataTests.restore(app, at: Self.now + Self.minute).status?.onboarded == true)
                #expect(app.read?.allLifeModes.map(\.isDeleted) == [true] && phone.files.read(.lifeModes)?.map(\.isDeleted) == [true])
                #expect(try Self.periods(app).map(\.isDeleted) == [true])
                for profile in [app.read?.profile, try ProfileEditTests.stored(app), phone.files.read(.profile)] {
                    #expect(profile?.heightCm == 172)
                }
                // But for the training days, which only this app edits: the backup has the last ones there were.
                #expect(app.read?.profile?.schedule == profile.schedule && phone.files.read(.profile)?.schedule == profile.schedule)
            }
        }
    }
}

extension LiftApp {
    /// A store with the shared files in a folder beside it, as the app has them.
    convenience init(path: String, inMemory: Bool) throws(LiftCoreError) {
        let beside = URL(fileURLWithPath: path).deletingLastPathComponent().appending(path: "shared").path
        try self.init(path: path, sharedPath: beside, inMemory: inMemory)
    }
}
