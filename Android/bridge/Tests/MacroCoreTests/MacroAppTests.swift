import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// Stadig Macro's app model through the bridge: the status of a new store, finishing setup (once, and again after a
    /// failure), what reading the store saves by itself, and the ways a call is refused.
    @Suite("Macro app")
    struct MacroAppTests {
        /// Monday, December 14, 2026 at 09:00 in New York.
        static let now: Int64 = 1_797_256_800_000
        static let newYork = "America/New_York"
        static let monday = Day(year: 2026, month: 12, day: 14)
        static let day: Int64 = 86_400_000

        static func date(_ millis: Int64) -> Date { Date(timeIntervalSince1970: TimeInterval(millis) / 1000) }

        /// Everything setup asks, with a weight.
        static let answers = MacroOnboardingAnswers(
            goals: ["leaner"], weightUnit: "kg", sex: "male", birthYear: 1990, heightText: "180", daysPerWeek: 4, experience: "intermediate",
            weightText: "82")

        static func status(_ app: MacroApp, _ nowMillis: Int64 = now, zone: String = newYork) throws -> MacroAppStatus {
            try JSONDecoder().decode(MacroAppStatus.self, from: Data(app.statusJSON(nowMillis: nowMillis, zoneID: zone).utf8))
        }

        @discardableResult
        static func finish(
            _ app: MacroApp, _ answers: MacroOnboardingAnswers = answers, _ nowMillis: Int64 = now, zone: String = newYork,
            own: MacroTargetNumbers? = nil
        ) throws -> MacroAppStatus {
            let request = BridgeJSON.string(MacroOnboardingFinish(answers: answers, own: own))
            let json = try app.completeOnboarding(requestJSON: request, nowMillis: nowMillis, zoneID: zone)
            return try JSONDecoder().decode(MacroAppStatus.self, from: Data(json.utf8))
        }

        /// `body` with a file path in a folder of its own.
        static func withFolder<Result>(_ body: (String) throws -> Result) throws -> Result {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MacroAppTests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            return try body(folder.appendingPathComponent("macro.sqlite").path)
        }

        /// The next save of `type` fails at its commit, as on a full disk.
        private func failSaving<Record: StoredRecord>(_ type: Record.Type, of app: MacroApp) {
            app.beforeSave = { [unowned app] saved in
                if saved == type { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
        }

        // MARK: The status and opening

        @Test func aNewStoreIsNotSetUp() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(
                try app.statusJSON(nowMillis: Self.now, zoneID: Self.newYork)
                    == #"{"analysis":1,"onboarded":false,"revision":0,"supplements":false,"today":"2026-12-14"}"#)
            // The same moment, where it's already the next day.
            #expect(
                try app.statusJSON(nowMillis: Self.now, zoneID: "Pacific/Kiritimati")
                    == #"{"analysis":2,"onboarded":false,"revision":0,"supplements":false,"today":"2026-12-15"}"#)
        }

        @Test func anUnknownZoneIsRefused() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let refused = MacroCoreError.unknownTimeZone("Mars/Olympus")
            #expect(throws: refused) { try app.statusJSON(nowMillis: Self.now, zoneID: "Mars/Olympus") }
            #expect(throws: refused) { try Self.finish(app, zone: "Mars/Olympus") }
            #expect(try app.database.all(ProfileRecord.self).isEmpty)
        }

        @Test func aFileFromANewerVersionIsLeftAsItIs() throws {
            try Self.withFolder { path in
                do {
                    let newer = try SQLiteConnection(path: path)
                    try newer.exec("PRAGMA user_version = \(RecordDatabase.fileVersion + 1)")
                    newer.close()
                }
                let before = try Data(contentsOf: URL(fileURLWithPath: path))
                #expect(throws: MacroCoreError.newerData) { try MacroApp(path: path, catalogPath: "", inMemory: false) }
                #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == before)
            }
        }

        @Test func aPathThatCantBeMadeIsAStorageError() {
            let error = #expect(throws: MacroCoreError.self) { try MacroApp(path: "/nonexistent/dir/macro.sqlite", catalogPath: "", inMemory: false) }
            guard case .storage = error else {
                Issue.record("Expected .storage, got \(String(describing: error))")
                return
            }
        }

        // MARK: Finishing setup

        @Test func finishingSavesTheThree() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let status = try Self.finish(app)
            #expect(status.onboarded && status.today == "2026-12-14")
            #expect(status.revision > 0)

            let profiles = try app.database.all(ProfileRecord.self)
            let profile = try #require(profiles.first).profile
            #expect(profiles.count == 1)
            #expect(profile.goals == [.leaner] && profile.sex == .male && profile.birthYear == 1990 && profile.heightCm == 180)
            #expect(profile.schedule.daysPerWeek == 4 && profile.experience == .intermediate)
            #expect(profile.units == UnitPreference(weight: .kg, length: .cm))
            #expect(profile.createdBy == .macroTrack && profile.createdAt == Self.date(Self.now) && profile.updatedAt == Self.date(Self.now))
            let settings = try app.database.all(MacroSettings.self)
            #expect(settings.count == 1)
            #expect(settings.first?.assessmentStart == Self.monday && settings.first?.onboardedAt == Self.date(Self.now))
            let weighIns = try app.database.all(WeighIn.self)
            #expect(weighIns.count == 1)
            #expect(weighIns.first?.kg == 82 && weighIns.first?.date == Self.date(Self.now))

            // A later call says the same, and the records are read.
            #expect(try Self.status(app) == status)
            #expect(app.analysed?.analysis?.assessment?.day == 1)
        }

        /// The picker showed 1990, so that's the year saved; a height or a weight nobody typed isn't made up.
        @Test func whatTheScreenShowedIsWhatIsSaved() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            var answers = Self.answers
            answers.birthYear = nil
            answers.heightText = ""
            answers.weightText = ""
            answers.daysPerWeek = 0
            #expect(try Self.finish(app, answers).onboarded)
            let profile = try #require(try app.database.all(ProfileRecord.self).first).profile
            #expect(profile.birthYear == 1990 && profile.heightCm == nil && profile.schedule.daysPerWeek == 0)
            #expect(try app.database.all(WeighIn.self).isEmpty)
        }

        @Test func finishingTwiceSavesOnce() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let first = try Self.finish(app)
            let again = try Self.finish(app, Self.answers, Self.now + 2 * Self.day)
            #expect(again.onboarded && again.revision == first.revision && again.today == "2026-12-16")
            #expect(try app.database.all(ProfileRecord.self).count == 1)
            #expect(try app.database.all(MacroSettings.self).map(\.assessmentStart) == [Self.monday])
            #expect(try app.database.all(WeighIn.self).count == 1)
        }

        @Test func aFinishThatFailedCarriesOn() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            failSaving(MacroSettings.self, of: app)
            let error = #expect(throws: MacroCoreError.self) { try Self.finish(app) }
            guard case .storage = error else {
                Issue.record("Expected .storage, got \(String(describing: error))")
                return
            }
            #expect(try app.database.all(MacroSettings.self).isEmpty)
            #expect(try !Self.status(app).onboarded)

            app.beforeSave = nil
            #expect(try Self.finish(app, Self.answers, Self.now + 60_000).onboarded)
            #expect(try app.database.all(ProfileRecord.self).count == 1)
            #expect(try app.database.all(MacroSettings.self).count == 1)
            #expect(try app.database.all(WeighIn.self).count == 1)
        }

        /// The store has settings later than the clock says it is, which has been set back since: setup's go in over them all the same.
        @Test func aFinishWithTheClockSetBackIsKept() throws {
            // Over ones from before now, they're stamped now.
            for (theirs, stamped) in [(Self.day, Self.day + 1), (-Self.day, 0)] {
                let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
                var settings = MacroSettings()
                settings.updatedAt = Self.date(Self.now + theirs)
                try app.database.save([settings])
                #expect(try Self.finish(app).onboarded)
                let kept = try app.database.all(MacroSettings.self)
                #expect(kept.map(\.onboardedAt) == [Self.date(Self.now)] && kept.map(\.updatedAt) == [Self.date(Self.now + stamped)])
            }
        }

        /// The store keeps settings only a newer version of the app can read, whatever this one's stamp: without its own the person
        /// hasn't set up, and has to be told so.
        @Test func aFinishWhoseSettingsWerePassedOverFails() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let row = BackupRecord(
                kind: MacroSettings.kind, uuid: MacroSettings.singletonID, updatedAt: Self.date(Self.now - Self.day),
                schemaVersion: MacroSettings.schemaVersion + 1, payload: Data(#"{"plates":1}"#.utf8), deleted: false)
            let file = BackupFile(app: .macroTrack, created: row.updatedAt, records: [row])
            try app.database.importBackup(SystemJSON.encoder().encode(file), app: .macroTrack)
            #expect(throws: MacroCoreError.self) { try Self.finish(app) }
            #expect(try !Self.status(app).onboarded)
        }

        /// The settings say onboarded before the weigh-in is saved: a screen that left setup then would never save it.
        @Test func aWeighInThatFailedKeepsSetupOpen() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            failSaving(WeighIn.self, of: app)
            #expect(throws: MacroCoreError.self) { try Self.finish(app) }
            #expect(try app.database.all(MacroSettings.self).count == 1)
            #expect(try !Self.status(app).onboarded, "setup isn't finished until its weigh-in is in")

            app.beforeSave = nil
            #expect(try Self.finish(app, Self.answers, Self.now + 60_000).onboarded)
            #expect(try app.database.all(WeighIn.self).map(\.kg) == [82])
            #expect(try app.database.all(MacroSettings.self).map(\.onboardedAt) == [Self.date(Self.now)], "kept, not started again")
        }

        /// The weigh-in failed with the profile already in, and the person went back and changed their answers: what they said
        /// last is what's saved.
        @Test func answersChangedAfterAHalfDoneFinishAreSaved() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            failSaving(WeighIn.self, of: app)
            #expect(throws: MacroCoreError.self) { try Self.finish(app) }

            app.beforeSave = nil
            var changed = Self.answers
            changed.goals = ["stronger", "healthier"]
            changed.sex = "female"
            changed.weightText = "64"
            #expect(try Self.finish(app, changed, Self.now + 60_000).onboarded)
            func profiles() throws -> [SharedProfile] { try app.database.all(ProfileRecord.self).map(\.profile) }
            #expect(try profiles().map(\.goals) == [[.stronger, .healthier]])
            #expect(try profiles().map(\.sex) == [.female])
            #expect(try app.database.all(WeighIn.self).map(\.kg) == [64])
            #expect(try app.database.all(MacroSettings.self).map(\.onboardedAt) == [Self.date(Self.now)], "kept, not started again")

            // Setup is done now: a finish that comes late changes nothing.
            try Self.finish(app, Self.answers, Self.now + 120_000)
            #expect(try profiles().map(\.goals) == [[.stronger, .healthier]])
        }

        /// The same with the clock set back an hour between the two: what this setup saved before is later than now, and what the
        /// person has typed since still goes in over it.
        @Test func answersChangedWithTheClockSetBackAreSaved() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            app.beforeRead = { .storage("disk I/O error") }
            #expect(throws: MacroCoreError.self) { try Self.finish(app) }

            app.beforeRead = nil
            var changed = Self.answers
            changed.goals = ["stronger", "healthier"]
            changed.heightText = "171"
            changed.weightText = "64"
            #expect(try Self.finish(app, changed, Self.now - 3_600_000).onboarded)
            let profile = try #require(try app.database.all(ProfileRecord.self).first)
            #expect(profile.profile.goals == [.stronger, .healthier] && profile.profile.heightCm == 171)
            #expect(profile.updatedAt == Self.date(Self.now + 1) && profile.profile.updatedAt == profile.updatedAt)
            #expect(try app.database.all(WeighIn.self).map(\.kg) == [64])
        }

        /// A profile deleted at a time that's still to come, by a clock set back since: setup's is new, and not to be taken for it.
        @Test func aProfileOverALaterDeletionIsSaved() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try app.database.save([ProfileRecord(SharedProfile(createdBy: .macroTrack, updatedAt: Self.date(Self.now)))])
            try app.database.delete(ProfileRecord.self, ids: [ProfileRecord.singletonID], now: Self.date(Self.now + Self.day))
            #expect(try Self.finish(app).onboarded)
            #expect(try app.database.all(ProfileRecord.self).map(\.profile.goals) == [[.leaner]])
        }

        /// Everything saved, and only the read after it failed: the finish hasn't returned, so the person is still in setup, and
        /// what they change there before trying again is what's saved.
        @Test func answersChangedAfterAFinishWhoseReadFailedAreSaved() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            app.beforeRead = { .storage("disk I/O error") }
            #expect(throws: MacroCoreError.storage("disk I/O error")) { try Self.finish(app) }

            app.beforeRead = nil
            #expect(try !Self.status(app).onboarded, "setup stays up for its retry")
            var changed = Self.answers
            changed.goals = ["stronger", "healthier"]
            changed.weightText = "64"
            #expect(try Self.finish(app, changed, Self.now + 60_000).onboarded)
            #expect(try app.database.all(ProfileRecord.self).map(\.profile.goals) == [[.stronger, .healthier]])
            #expect(try app.database.all(WeighIn.self).map(\.kg) == [64], "one weigh-in, put right")
            #expect(try app.database.all(MacroSettings.self).map(\.onboardedAt) == [Self.date(Self.now)], "kept, not started again")

            // Setup is done now: a finish that comes late changes nothing.
            try Self.finish(app, Self.answers, Self.now + 120_000)
            #expect(try app.database.all(ProfileRecord.self).map(\.profile.goals) == [[.stronger, .healthier]])
            #expect(try app.database.all(WeighIn.self).map(\.kg) == [64])
        }

        /// A store that says so is onboarded, whoever set it up: only this handle's own unfinished setup isn't.
        @Test func aStoreSetUpBeforeReadsAsOnboarded() throws {
            try Self.withFolder { path in
                try Self.finish(try MacroApp(path: path, catalogPath: "", inMemory: false))
                let app = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try Self.status(app) == MacroAppStatus(onboarded: true, revision: 0, analysis: 1, today: "2026-12-14", supplements: false))
            }
        }

        /// The zone the call names, not the process's (New York here): the assessment starts on that day, and a weigh-in from
        /// earlier the same day there stands.
        @Test func setupReadsItsDayInTheZoneGiven() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            // 00:30 on the 15th on Kiritimati, 05:30 on the 14th in New York. Six hours before is the 14th on Kiritimati.
            let halfPast = Self.now - 12_600_000
            try app.database.save([WeighIn(date: Self.date(halfPast - 6 * 3_600_000), kg: 81, updatedAt: Self.date(halfPast))])
            #expect(try Self.finish(app, Self.answers, halfPast, zone: "Pacific/Kiritimati").today == "2026-12-15")
            #expect(try app.database.all(MacroSettings.self).map(\.assessmentStart) == [Self.monday.adding(days: 1)])
            #expect(Set(try app.database.all(WeighIn.self).map(\.kg)) == [81, 82], "yesterday's isn't today's")

            // Ten minutes before is the 15th there, and the 14th in New York.
            let other = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try other.database.save([WeighIn(date: Self.date(halfPast - 600_000), kg: 81, updatedAt: Self.date(halfPast))])
            try Self.finish(other, Self.answers, halfPast, zone: "Pacific/Kiritimati")
            #expect(try other.database.all(WeighIn.self).map(\.kg) == [81])
        }

        /// Kotlin logs the words, and an answer is nobody's business there.
        @Test func anAnswerThatCantBeReadIsNamedByItsPlace() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            func refused(_ year: String, _ words: String) {
                let json = BridgeJSON.string(MacroOnboardingFinish(answers: Self.answers, own: nil))
                    .replacing(#""birthYear":1990"#, with: #""birthYear":\#(year)"#)
                #expect(throws: MacroCoreError.invalidRequest(words)) {
                    try app.completeOnboarding(requestJSON: json, nowMillis: Self.now, zoneID: Self.newYork)
                }
            }
            refused(#""long ago""#, "typeMismatch(Int) at answers.birthYear")
            // Swift gives no place for a number that doesn't fit its field, only the number.
            refused("1990.5", "dataCorrupted")
        }

        @Test func answersSetupWouldntTakeSaveNothing() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            func refused(_ json: String) {
                let error = #expect(throws: MacroCoreError.self) {
                    try app.completeOnboarding(requestJSON: json, nowMillis: Self.now, zoneID: Self.newYork)
                }
                guard case .invalidRequest = error else {
                    Issue.record("Expected .invalidRequest, got \(String(describing: error))")
                    return
                }
            }
            refused("{}")
            var answers = Self.answers
            answers.goals = ["thinner"]
            refused(BridgeJSON.string(MacroOnboardingFinish(answers: answers, own: nil)))
            // What setup's own button wouldn't take: no goal, and a weight nobody has.
            answers.goals = []
            refused(BridgeJSON.string(MacroOnboardingFinish(answers: answers, own: nil)))
            answers = Self.answers
            answers.weightText = "8"
            refused(BridgeJSON.string(MacroOnboardingFinish(answers: answers, own: nil)))
            #expect(try app.database.all(ProfileRecord.self).isEmpty && app.revision == 0)
        }

        // MARK: What a reading saves

        /// Tuesday, December 15 at 09:00 in New York, eight days after the steady eater's last check-in.
        static let tuesday = now + day

        /// The check-in is the one iOS's `AppModel` saves from the same records on the same day, field for field.
        @Test func readingTwiceSavesTheCheckInOnce() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: Self.monday.adding(days: 1))
            let plans = try app.database.all(PhasePlan.self)

            #expect(
                try Self.status(app, Self.tuesday)
                    == MacroAppStatus(onboarded: true, revision: 1, analysis: 1, today: "2026-12-15", supplements: false))
            let saved = MacroReading.checkIns(try app.database.all(CheckIn.self))
            #expect(saved == [SteadyEater.lastWeek, SteadyEater.thisWeek])
            #expect(try app.database.all(PhasePlan.self) == plans)
            // What was saved is what is read: nothing more is due.
            #expect(app.records?.checkIns == saved && app.analysed?.analysis?.dueCheckIn == nil)

            #expect(try Self.status(app, Self.tuesday + 60_000).revision == 1)
            #expect(MacroReading.checkIns(try app.database.all(CheckIn.self)) == saved)
        }

        /// The check-in is stamped at the start of its day, so a deletion made since keeps it out: it's saved again from the clock.
        @Test func aCheckInDeletedTodayIsMadeAgain() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: Self.monday.adding(days: 1))
            let due = SteadyEater.thisWeek
            try app.database.save([due])
            try app.database.delete(CheckIn.self, ids: [due.id], now: Self.date(Self.tuesday - 3_600_000))

            #expect(try Self.status(app, Self.tuesday).revision == 1, "one step, though it was saved twice")
            var made = due
            made.updatedAt = Self.date(Self.tuesday)
            #expect(try app.database.get(CheckIn.self, id: due.id) == made)
        }

        /// The deletion is from a clock a day ahead, so the save from this one's is passed over too. The person goes on without that
        /// day's check-in, and the day after has its own.
        @Test func aCheckInDeletedByAClockAheadWaitsForIt() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: Self.monday.adding(days: 1))
            let due = SteadyEater.thisWeek
            try app.database.save([due])
            try app.database.delete(CheckIn.self, ids: [due.id], now: Self.date(Self.tuesday + Self.day))

            #expect(try Self.status(app, Self.tuesday).onboarded)
            #expect(try app.database.get(CheckIn.self, id: due.id) == nil && app.records?.checkIns.contains { $0.id == due.id } == false)
            _ = try Self.status(app, Self.tuesday + Self.day)
            #expect(app.records?.checkIns.last?.day == due.day.adding(days: 1))
        }

        /// A managed cut in its fifth week, at the week's check-in: both change, in one step, and as iOS's `AppModel` has them.
        @Test func aManagedPlansChangeIsSavedWithTheCheckIn() throws {
            try Self.withFolder { path in
                let app = try MacroApp(path: path, catalogPath: "", inMemory: false)
                try SteadyEater.seed(app.database, today: Self.monday, managed: true)
                #expect(try Self.status(app).revision == 1)
                #expect(try app.database.all(CheckIn.self).count == 2)
                let plan = try #require(try app.database.all(PhasePlan.self).first)
                #expect(plan.decision == SteadyEater.decision)
                let stamped = plan.updatedAt.timeIntervalSince(SteadyEater.cut.start.date())
                #expect(abs(stamped - 0.001) < 0.000_1, "from the copy it was made from, not the clock")
                #expect(app.records?.plan == plan && app.analysed?.analysis?.managedUpdate == nil)

                // The next reading finds nothing to save, on this handle and on one opened after it.
                #expect(try Self.status(app, Self.now + 60_000).revision == 1)
                let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try Self.status(next, Self.now + 120_000).revision == 0)
            }
        }

        /// The check-in is saved and the plan's change isn't: the next call reads what did land, and saves only the rest.
        @Test func aReadingThatFailedHalfWayIsFinishedByTheNext() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: Self.monday, managed: true)
            failSaving(PhasePlan.self, of: app)
            #expect(throws: MacroCoreError.self) { try Self.status(app) }
            let checkIns = try app.database.all(CheckIn.self)
            #expect(checkIns.count == 2 && app.revision == 1)
            #expect(try app.database.all(PhasePlan.self).first?.decision == nil)

            app.beforeSave = nil
            #expect(try Self.status(app, Self.now + 60_000).revision == 2)
            #expect(try app.database.all(CheckIn.self) == checkIns)
            #expect(try app.database.all(PhasePlan.self).first?.decision == SteadyEater.decision)
        }

        /// A read that fails before anything is saved leaves the handle as it was, and the next call reads.
        @Test func aReadThatFailedIsTriedAgain() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: Self.monday.adding(days: 1))
            app.beforeRead = { .storage("disk I/O error") }
            #expect(throws: MacroCoreError.storage("disk I/O error")) { try Self.status(app, Self.tuesday) }
            #expect(app.revision == 0)
            app.beforeRead = nil
            #expect(try Self.status(app, Self.tuesday).revision == 1)
        }

        /// A plan saved before phases ended on Sundays goes onto the weeks before it's analysed, in the same step as the check-in.
        @Test func aPlanFromMidweekMovesOntoTheWeeks() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: Self.monday)
            // A Wednesday: eight weeks from it end on a Tuesday.
            let begun = Day(year: 2026, month: 11, day: 4)
            var plan = try #require(try app.database.all(PhasePlan.self).first)
            plan.phases = [PlannedPhase(kind: .cut, weeks: 8, start: begun)]
            plan.updatedAt = plan.updatedAt.addingTimeInterval(1)
            try app.database.save([plan])

            #expect(try Self.status(app).revision == 1)
            let moved = try #require(try app.database.all(PhasePlan.self).first)
            #expect(moved.id == plan.id && moved.phases == plan.onWeeks(today: Self.monday)?.phases)
            #expect(moved.phases.first?.end.weekday == .sunday)
            #expect(app.records?.plan == moved && app.analysed?.analysis?.plan == moved)
            #expect(try Self.status(app, Self.now + 60_000).revision == 1)
        }

        /// Before setup is done a reading saves nothing, whatever else the store holds.
        @Test func nothingIsSavedBeforeSetup() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: Self.monday.adding(days: 1), onboarded: false)
            #expect(
                try Self.status(app, Self.tuesday)
                    == MacroAppStatus(onboarded: false, revision: 0, analysis: 1, today: "2026-12-15", supplements: false))
            #expect(try app.database.all(CheckIn.self) == [SteadyEater.lastWeek])
        }

        // MARK: Check-ins, a day at a time

        /// Today's check-in and tomorrow's as two devices made them, each under an id of its own but the last, and the person's own
        /// targets, which take the place of all three.
        private func replacing(_ app: MacroApp) throws -> (old: [CheckIn], new: CheckInSaves) {
            let tomorrow = Self.monday.adding(days: 1)
            let old = [(UUID(), Self.monday, 0), (UUID(), tomorrow, 0), (CheckIn.id(for: tomorrow), tomorrow, 1)].map { id, day, later in
                CheckIn(
                    id: id, day: day, expenditure: 2_600, kcal: 2_300, protein: 170, carbs: 250, fat: 70, status: .updated, reason: "",
                    updatedAt: Self.date(Self.now + later))
            }
            try app.database.save(old)
            var own = OwnTargets.record(.grams(protein: 180, carbs: 210, fat: 60), on: Self.monday, expenditure: 2_600, plan: nil)
            // The engine stamps it with the clock on the wall, which these days aren't by.
            own.updatedAt = Self.date(Self.now)
            let new = CheckInSaves.own(own, stored: old)
            try #require(new.saves.count == 2 && Set(new.deletes) == [old[0].id, old[1].id])
            return (old, new)
        }

        @Test func eachDaysCheckInReplacesTheOthersOfItsDay() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let (_, new) = try replacing(app)
            let outcomes = try app.save(new, .init(nowMillis: Self.now, zoneID: Self.newYork))
            #expect(outcomes == Dictionary(uniqueKeysWithValues: new.saves.map { ($0.id, .written) }))
            let stored = try app.database.all(CheckIn.self)
            #expect(Set(stored.map(\.id)) == Set(new.saves.map(\.id)) && stored.allSatisfy(\.isOwn))
            #expect(try app.database.deletedIDs(CheckIn.self) == Set(new.deletes))
        }

        @Test func aFailureOnOneDayLeavesItAndTheNextAsTheyWere() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let (old, new) = try replacing(app)
            failSaving(CheckIn.self, of: app)
            #expect(throws: MacroCoreError.self) { try app.save(new, .init(nowMillis: Self.now, zoneID: Self.newYork)) }
            let stored = try app.database.all(CheckIn.self)
            #expect(Set(stored.map(\.id)) == Set(old.map(\.id)), "today keeps its own, and tomorrow's wait for today's")
            #expect(stored.allSatisfy { !$0.isOwn })
        }

        /// The store passes over a save older than its deletion of the same id, and says nothing: what the save was to replace is
        /// all the day has then.
        @Test func aCheckInTheStoreRefusesReplacesNothing() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let (old, new) = try replacing(app)
            // Another device made today's under the day's id and deleted it, by a clock a day ahead.
            var theirs = old[0]
            theirs.id = CheckIn.id(for: Self.monday)
            try app.database.save([theirs])
            try app.database.delete(CheckIn.self, ids: [theirs.id], now: Self.date(Self.now + Self.day))

            let outcomes = try app.save(new, .init(nowMillis: Self.now, zoneID: Self.newYork))
            #expect(outcomes == [new.saves[0].id: .notNewer, new.saves[1].id: .written], "whoever saved it can say so")
            let stored = try app.database.all(CheckIn.self)
            #expect(stored.filter { $0.day == Self.monday }.map(\.id) == [old[0].id])
            // Tomorrow's was taken, and has replaced both of its own.
            #expect(stored.filter { $0.day != Self.monday }.map(\.id) == [new.saves[1].id])
        }

        /// A copy of the day's own that is newer than the save is there to be read afterwards, though the save wrote nothing: it's
        /// what the store says it did that counts.
        @Test func aCheckInOlderThanTheStoresOwnReplacesNothing() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let (old, new) = try replacing(app)
            var theirs = old[0]
            theirs.id = CheckIn.id(for: Self.monday)
            theirs.updatedAt = Self.date(Self.now + Self.day)
            try app.database.save([theirs])

            let outcomes = try app.save(new, .init(nowMillis: Self.now, zoneID: Self.newYork))
            #expect(outcomes == [new.saves[0].id: .notNewer, new.saves[1].id: .written], "whoever saved it can say so")
            let stored = try app.database.all(CheckIn.self)
            #expect(Set(stored.filter { $0.day == Self.monday }.map(\.id)) == [old[0].id, theirs.id])
            #expect(stored.first { $0.id == theirs.id } == theirs)
            #expect(stored.filter { $0.day != Self.monday }.map(\.id) == [new.saves[1].id])
        }

        // MARK: When it's analysed again

        @Test func theDayMovingAnalysesAgain() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try Self.finish(app)
            #expect(app.analysed?.day == Self.monday && app.analysed?.analysis?.assessment?.day == 1)
            #expect(try Self.status(app, Self.now + Self.day).today == "2026-12-15")
            #expect(app.analysed?.day == Self.monday.adding(days: 1) && app.analysed?.analysis?.assessment?.day == 2)
            // And back, when the clock is put right or the person flies west over midnight.
            #expect(try Self.status(app).today == "2026-12-14")
            #expect(app.analysed?.day == Self.monday && app.analysed?.analysis?.assessment?.day == 1)
        }

        /// The same day in another zone has its 4 AM at another moment, so the analysis is for the zone too.
        @Test func anotherZoneAnalysesAgain() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try Self.finish(app)
            #expect(app.analysed?.zone.identifier == Self.newYork)
            #expect(try Self.status(app, zone: "America/Los_Angeles").today == "2026-12-14")
            #expect(app.analysed?.zone.identifier == "America/Los_Angeles" && app.analysed?.day == Self.monday)
        }

        /// Food logged for later counts from its time, not before, and nothing is saved for it.
        @Test func foodLoggedForLaterCountsOnceItsTimeHasCome() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try Self.finish(app)
            let lunch = Self.now + 3 * 3_600_000
            try app.database.save([
                FoodEntry(
                    date: Self.date(lunch), name: "Lunch", amountLabel: "1", nutrients: Nutrients(kcal: 700, protein: 40, carbs: 80, fat: 24),
                    source: .search, updatedAt: Self.date(Self.now))
            ])
            // A handle that reads the store with it in.
            app.records = nil
            let revision = try Self.status(app).revision
            #expect(app.records?.foodLog.eaten.isEmpty == true && app.records?.foodLog.upcoming.count == 1)
            _ = try Self.status(app, lunch - 1_000)
            #expect(app.records?.foodLog.eaten.isEmpty == true)
            #expect(try Self.status(app, lunch).revision == revision)
            #expect(app.records?.foodLog.eaten.map(\.name) == ["Lunch"] && app.records?.foodLog.upcoming.isEmpty == true)
        }
    }
}

/// `WeekCheckInAppTests`' person in Apps/MacroTrack/Tests, record for record: the steady eater (`seedSteadyEater`) since October 5,
/// 2,600 kcal and 84 kg a day, in a 12-week cut from November 16 with last Monday's check-in. Days are New York's.
enum SteadyEater {
    static let since = Day(year: 2026, month: 10, day: 5)

    static let cut = PlannedPhase(
        id: PlannedPhase.stableID(start: Day(year: 2026, month: 11, day: 16)), kind: .cut, weeks: 12,
        start: Day(year: 2026, month: 11, day: 16))

    static let lastWeek = CheckIn(
        id: CheckIn.id(for: Day(year: 2026, month: 12, day: 7)), day: Day(year: 2026, month: 12, day: 7), expenditure: 2_600,
        kcal: 2_450, protein: 165, carbs: 280, fat: 78, status: .updated, reason: "Maintenance holding at about 2,600 kcal.",
        madeFor: PhaseStamp(cut), updatedAt: Day(year: 2026, month: 12, day: 7).date())

    /// What iOS's `AppModel` saved from these records on Tuesday, December 15: a step down from last week's, stamped at the start
    /// of its day.
    static let thisWeek = CheckIn(
        id: CheckIn.id(for: Day(year: 2026, month: 12, day: 15)), day: Day(year: 2026, month: 12, day: 15), expenditure: 2_600,
        kcal: 2_300, protein: 170, carbs: 250, fat: 70, status: .updated, reason: "Maintenance holding at about 2600 kcal.",
        madeFor: PhaseStamp(cut), updatedAt: Day(year: 2026, month: 12, day: 15).date())

    /// What iOS's `AppModel` decided on Monday, December 14, with the cut Stadig Macro's to run: its fifth week, without Stadig Lift.
    static let decision = PlanDecision(
        deload: DayRange(Day(year: 2026, month: 12, day: 14), Day(year: 2026, month: 12, day: 20)), outcome: .carryOn, cause: .none,
        reason: "After this week: another block of cutting.")

    static func seed(_ database: RecordDatabase, today: Day, managed: Bool = false, onboarded: Bool = true) throws {
        let begun = since.date()
        try database.save([
            ProfileRecord(
                SharedProfile(
                    goals: [.leaner], schedule: TrainingSchedule(daysPerWeek: 4), experience: .intermediate, sex: .male, birthYear: 1990,
                    heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack, createdAt: begun, updatedAt: begun))
        ])
        if onboarded {
            try database.save([
                MacroSettings(id: MacroSettings.singletonID, onboardedAt: begun, assessmentStart: since, updatedAt: begun)
            ])
        }
        let eaten = DayRange(since, today.adding(days: -1)).days
        try database.save(
            eaten.map {
                let noon = $0.at(hour: 12, minute: 0)
                return FoodEntry(
                    date: noon, name: "The day's food", amountLabel: "1", nutrients: Nutrients(kcal: 2_600, protein: 160, carbs: 320, fat: 80),
                    source: .search, updatedAt: noon)
            })
        try database.save(eaten.map { DayStatus(day: $0, state: .complete, updatedAt: $0.at(hour: 12, minute: 0)) })
        try database.save(
            DayRange(since, today).days.map { WeighIn(date: $0.at(hour: 7, minute: 0), kg: 84, updatedAt: $0.at(hour: 7, minute: 0)) })
        let start = cut.start.date()
        try database.save([
            PhasePlan(
                phases: [cut], headline: "Cut", reasons: [], confidence: nil, arc: "", created: start, updatedAt: start,
                managed: managed ? true : nil, goals: managed ? [.leaner] : nil)
        ])
        try database.save([lastWeek])
    }
}
