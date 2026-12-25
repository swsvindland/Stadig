import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Stadig Lift's app model through the bridge: the status of a new store, finishing onboarding into the assessment
    /// block (once, and again after a failure), and the ways a call is refused. The same calls run on Android in
    /// LiftAppDeviceTest.
    @Suite("Lift app")
    struct LiftAppTests {
        /// 2026-12-12 12:00 UTC.
        static let noon: Int64 = 1_797_076_800_000
        static let oslo = "Europe/Oslo"
        static let noonDate = Date(timeIntervalSince1970: 1_797_076_800)
        static let december12 = Day(year: 2026, month: 12, day: 12)

        /// A person who has answered every question onboarding asks, with a weight on the tape.
        static let answers = OnboardingAnswers(
            goals: ["stronger"], focus: [], daysPerWeek: 3, minutesPerSession: 45, preferredDays: [], equipment: "fullGym",
            weightUnit: "kg", lengthUnit: "cm", rooms: [], experience: "novice", recurring: [], sex: "male", birthYear: 1990,
            heightCm: 180, bodyweightKg: 80, waistCm: nil, shouldersCm: nil, phase: nil)

        static func json(_ value: some Encodable) -> String { BridgeJSON.string(value) }

        static func status(_ json: String) throws -> AppStatus {
            try JSONDecoder().decode(AppStatus.self, from: Data(json.utf8))
        }

        static func finish(_ app: LiftApp, _ answers: OnboardingAnswers = answers, nowMillis: Int64 = noon) throws -> AppStatus {
            try status(app.completeOnboarding(answersJSON: json(answers), nowMillis: nowMillis, zoneID: oslo))
        }

        /// `body` with a file path in a folder of its own.
        private func withFolder<Result>(_ body: (String) throws -> Result) throws -> Result {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("LiftAppTests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            return try body(folder.appendingPathComponent("lift.sqlite").path)
        }

        @Test func aNewStoreIsNotOnboarded() throws {
            let app = try LiftApp(path: "", inMemory: true)
            #expect(try app.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo) == #"{"onboarded":false,"revision":0,"today":"2026-12-12"}"#)
        }

        @Test func finishingOnboardingStartsTheAssessment() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let status = try Self.finish(app)
            #expect(status.onboarded)
            #expect(status.revision > 0)
            #expect(status.today == "2026-12-12")

            let blocks = try app.database.all(Mesocycle.self)
            #expect(blocks.count == 1)
            let block = try #require(blocks.first)
            #expect(block.block.kind == .assessment)
            #expect(block.block.start == Self.december12)
            #expect(block.createdAt == Self.noonDate)

            let settings = try #require(try app.database.get(LiftSettings.self, id: LiftSettings.singletonID))
            #expect(settings.onboardedAt == Self.noonDate)
            #expect(settings.assessmentStart == Self.december12)
            // The status a later call gives is the same one, and the handle's own reading agrees.
            #expect(try Self.status(app.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo)) == status)
            #expect(app.read?.analysis?.mesocycle?.id == block.id)
        }

        @Test func theRecordsAreStampedWithTheMomentGiven() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try Self.finish(app)
            let profile = try #require(try app.database.all(ProfileRecord.self).first).profile
            #expect(profile.createdAt == Self.noonDate)
            #expect(profile.updatedAt == Self.noonDate)
            #expect(profile.createdBy == .liftTrack)
            #expect(profile.birthYear == 1990)
            #expect(profile.heightCm == 180)
            let gym = try #require(try app.database.all(Gym.self).first)
            #expect(gym.updatedAt == Self.noonDate)
            let tape = try #require(try app.database.all(MeasurementRecord.self).first)
            #expect(tape.updatedAt == Self.noonDate)
            #expect(tape.measurements.weightKg == 80)
            #expect(tape.measurements.day == Self.december12)
        }

        @Test func finishingTwiceMakesOneBlock() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let first = try Self.finish(app)
            // A double tap, or a retry after an answer that didn't arrive: the same answers again, a little later.
            let second = try Self.finish(app, nowMillis: Self.noon + 60_000)
            #expect(try app.database.all(Mesocycle.self).count == 1)
            #expect(try app.database.all(ProfileRecord.self).count == 1)
            #expect(try app.database.all(MeasurementRecord.self).count == 1)
            #expect(try app.database.all(Gym.self).count == 1)
            #expect(try app.database.all(LiftSettings.self).count == 1)
            // Nothing was written the second time.
            #expect(second.revision == first.revision)
        }

        @Test func aFailedFinishCanBeRetriedIntoABlock() throws {
            let app = try LiftApp(path: "", inMemory: true)
            // The block's commit fails: the person is set up, and has no block.
            app.beforeSave = { type in
                if type == Mesocycle.self { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
            let error = #expect(throws: LiftCoreError.self) { try Self.finish(app) }
            guard case .storage = error else {
                Issue.record("Expected .storage, got \(String(describing: error))")
                return
            }
            #expect(try app.database.all(Mesocycle.self).isEmpty)
            #expect(try app.database.all(LiftSettings.self).count == 1)

            // Again, with the store working: the block comes, and nothing else is saved twice.
            app.beforeSave = nil
            let status = try Self.finish(app, nowMillis: Self.noon + 60_000)
            #expect(status.onboarded)
            #expect(try app.database.all(Mesocycle.self).count == 1)
            #expect(try app.database.all(ProfileRecord.self).count == 1)
            #expect(try app.database.all(MeasurementRecord.self).count == 1)
            #expect(try app.database.all(Gym.self).count == 1)
            #expect(try app.database.all(LiftSettings.self).count == 1)
        }

        @Test func aFinishThatFailedBetweenTheGymAndTheSettingsKeepsOneGym() throws {
            let app = try LiftApp(path: "", inMemory: true)
            app.beforeSave = { type in
                if type == LiftSettings.self { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
            #expect(throws: LiftCoreError.self) { try Self.finish(app) }
            #expect(try app.database.all(Gym.self).count == 1)
            #expect(try app.database.all(LiftSettings.self).isEmpty)
            let gymID = try #require(try app.database.all(Gym.self).first).id

            app.beforeSave = nil
            let status = try Self.finish(app, nowMillis: Self.noon + 60_000)
            #expect(status.onboarded)
            let gyms = try app.database.all(Gym.self)
            #expect(gyms.count == 1)
            #expect(gyms.first?.id == gymID)
            #expect(try app.database.get(LiftSettings.self, id: LiftSettings.singletonID)?.gymID == gymID)
            #expect(try app.database.all(Mesocycle.self).count == 1)
            #expect(try app.database.all(ProfileRecord.self).count == 1)
            #expect(try app.database.all(MeasurementRecord.self).count == 1)
        }

        /// A finish that fails as `failing` is to be saved. The store works again after it.
        static func fail(_ app: LiftApp, at failing: String, _ answers: OnboardingAnswers = answers) {
            app.beforeSave = { type in
                if type.kind == failing { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
            #expect(throws: LiftCoreError.self) { try finish(app, answers) }
            app.beforeSave = nil
        }

        /// Wherever a finish can fail once it has saved something.
        static let halfway = [MeasurementRecord.kind, Gym.kind, LiftSettings.kind, Mesocycle.kind]

        /// The person went back and put something right before trying again: what they finish with is what's kept, as after a relaunch.
        @Test(arguments: halfway) func aCorrectionAfterAFinishThatFailedIsKept(failing: String) throws {
            let app = try LiftApp(path: "", inMemory: true)
            Self.fail(app, at: failing)
            var answers = Self.answers
            (answers.bodyweightKg, answers.equipment, answers.heightCm, answers.daysPerWeek) = (82, "homeGym", 185, 4)
            #expect(try Self.finish(app, answers, nowMillis: Self.noon + 60_000).onboarded)
            #expect(try app.database.all(MeasurementRecord.self).map(\.measurements.weightKg) == [82])
            let profiles = try app.database.all(ProfileRecord.self).map(\.profile)
            #expect(profiles.map(\.equipment) == [.homeGym] && profiles.map(\.heightCm) == [185])
            #expect(try app.database.all(Gym.self).map(\.apparatus) == [Gym.preset(.homeGym, unit: .kg).apparatus])
            // The block is planned from what was put right.
            #expect(try app.database.all(Mesocycle.self).map(\.days.count) == [4])
        }

        /// A waist that was given, and taken back before trying again, isn't one the person said: the day has what it had before setup.
        @Test(arguments: halfway.dropFirst()) func aWaistClearedAfterAFinishThatFailedGoes(failing: String) throws {
            let earlier = BodyMeasurements(day: Self.december12, waistCm: 91, hipsCm: 96)
            for stored in [nil, earlier] {
                let app = try LiftApp(path: "", inMemory: true)
                if let stored { try app.database.save([MeasurementRecord(stored, updatedAt: Self.noonDate.addingTimeInterval(-3600))]) }
                var answers = Self.answers
                answers.waistCm = 84
                Self.fail(app, at: failing, answers)
                #expect(try app.database.all(MeasurementRecord.self).map(\.measurements.waistCm) == [84])

                answers.waistCm = nil
                #expect(try Self.finish(app, answers, nowMillis: Self.noon + 60_000).onboarded)
                let kept = try app.database.all(MeasurementRecord.self).map(\.measurements)
                #expect(kept.map(\.waistCm) == [stored?.waistCm] && kept.map(\.hipsCm) == [stored?.hipsCm] && kept.map(\.weightKg) == [80])
            }
        }

        /// The same with nothing given at all: a measurement setup made goes, and one that was there is as it was.
        @Test func aMeasurementClearedAfterAFinishThatFailedGoes() throws {
            let earlier = BodyMeasurements(day: Self.december12, weightKg: 79, hipsCm: 96)
            for stored in [nil, earlier] {
                let app = try LiftApp(path: "", inMemory: true)
                if let stored { try app.database.save([MeasurementRecord(stored, updatedAt: Self.noonDate.addingTimeInterval(-3600))]) }
                Self.fail(app, at: Mesocycle.kind)
                var answers = Self.answers
                (answers.bodyweightKg, answers.waistCm, answers.shouldersCm) = (nil, nil, nil)
                #expect(try Self.finish(app, answers, nowMillis: Self.noon + 60_000).onboarded)
                #expect(try app.database.all(MeasurementRecord.self).map(\.measurements) == [stored].compactMap(\.self))
            }
        }

        /// Two of the day in the store before setup: it goes over the later one, which is the day's latest, and leaves the other.
        @Test func setupGoesOverTheDaysLatestMeasurement() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let morning = BodyMeasurements(day: Self.december12, waistCm: 91, hipsCm: 96)
            let evening = BodyMeasurements(day: Self.december12, neckCm: 40, waistCm: 90)
            for (measurements, hours) in [(morning, 3.0), (evening, 1)] {
                try app.database.save([MeasurementRecord(measurements, updatedAt: Self.noonDate.addingTimeInterval(-3600 * hours))])
            }
            var answers = Self.answers
            answers.waistCm = 84
            #expect(try Self.finish(app, answers).onboarded)
            let kept = try app.database.all(MeasurementRecord.self).map(\.measurements)
            #expect(kept.map(\.id) == [evening.id, morning.id] && kept.map(\.waistCm) == [84, 91] && kept.map(\.neckCm) == [40, nil])
        }

        /// A weight and the rest of a day's tape, in the store before setup (from the family, or a finish that was cut off): setup sets what it
        /// asked for and leaves the rest.
        @Test func setupLeavesTheRestOfTheDaysMeasurementAlone() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let stored = BodyMeasurements(day: Self.december12, weightKg: 79, bodyFatPercent: 18, hipsCm: 96, note: "Before breakfast")
            try app.database.save([MeasurementRecord(stored, updatedAt: Self.noonDate.addingTimeInterval(-3600))])
            #expect(try Self.finish(app).onboarded)
            var kept = stored
            kept.weightKg = 80
            #expect(try app.database.all(MeasurementRecord.self).map(\.measurements) == [kept])
        }

        /// The app was closed on a finish that had saved the profile and the weight, or the gym too: sent again on a new handle, it goes over
        /// what the first try kept.
        @Test func aFinishSentAgainAfterARelaunchKeepsOneOfEach() throws {
            for failing in [Gym.kind, LiftSettings.kind] {
                try withFolder { path in
                    let app = try LiftApp(path: path, inMemory: false)
                    app.beforeSave = { type in
                        if type.kind == failing { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
                    }
                    #expect(throws: LiftCoreError.self) { try Self.finish(app) }

                    var answers = Self.answers
                    (answers.bodyweightKg, answers.equipment) = (82, "homeGym")
                    let reopened = try LiftApp(path: path, inMemory: false)
                    #expect(try Self.finish(reopened, answers, nowMillis: Self.noon + 60_000).onboarded)
                    let weights = try reopened.database.all(MeasurementRecord.self).map(\.measurements.weightKg)
                    #expect(weights == [82], "Cut off at the \(failing)")
                    let gyms = try reopened.database.all(Gym.self)
                    #expect(gyms.count == 1, "Cut off at the \(failing)")
                    #expect(gyms.first?.apparatus == Gym.preset(.homeGym, unit: .kg).apparatus)
                    #expect(reopened.read?.settings.gymID == gyms.first?.id)
                    let counts = [
                        try reopened.database.all(ProfileRecord.self).count, try reopened.database.all(LiftSettings.self).count,
                        try reopened.database.all(Mesocycle.self).count,
                    ]
                    #expect(counts == [1, 1, 1], "Cut off at the \(failing)")
                }
            }
        }

        /// The first try was yesterday's: its weight was right then, and today's is today's.
        @Test func aFinishSentAgainTheNextDayKeepsBothWeights() throws {
            try withFolder { path in
                let app = try LiftApp(path: path, inMemory: false)
                app.beforeSave = { type in
                    if type.kind == Gym.kind { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
                }
                #expect(throws: LiftCoreError.self) { try Self.finish(app) }
                let reopened = try LiftApp(path: path, inMemory: false)
                #expect(try Self.finish(reopened, nowMillis: Self.noon + 86_400_000).onboarded)
                #expect(reopened.read?.measurements.map(\.day) == [Self.december12, Self.december12.adding(days: 1)])
            }
        }

        @Test func theStatusIsNotOnboardedWhileAFinishIsHalfDone() throws {
            let app = try LiftApp(path: "", inMemory: true)
            app.beforeSave = { type in
                if type == Mesocycle.self { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
            #expect(throws: LiftCoreError.self) { try Self.finish(app) }
            // Settings are saved, the block isn't: a refresh now must not leave onboarding before the retry.
            #expect(try Self.status(app.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo)).onboarded == false)
            app.beforeSave = nil
            #expect(try Self.finish(app).onboarded)
            #expect(try Self.status(app.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo)).onboarded)
        }

        /// The block is the last thing a finish saves: a store that can't be read after it has all of it, so the finish is answered as
        /// done, and isn't asked for again over what the person has changed since.
        @Test func aFinishIsDoneOnceItsBlockIsSaved() throws {
            let app = try LiftApp(path: "", inMemory: true)
            var unreadable = false
            app.beforeSave = { type in if type == Mesocycle.self { unreadable = true } }
            app.beforeRead = { unreadable ? .storage("read failed") : nil }
            let status = try Self.finish(app)
            #expect(status.onboarded)
            #expect(try app.database.all(Mesocycle.self).count == 1)
            // The next screen is what says the store can't be read, and reads it when it can.
            #expect(throws: LiftCoreError.storage("read failed")) { try app.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo) }
            unreadable = false
            #expect(try Self.status(app.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo)) == status)
            #expect(app.read?.mesocycles.count == 1)
        }

        /// A block that's there before setup is finished, as from another device: none is made, and the finish is over all the same.
        /// Arriving again, it leaves what the person has changed since.
        @Test func aFinishWithABlockThereAlreadyIsOverToo() throws {
            let other = try LiftApp(path: "", inMemory: true)
            _ = try Self.finish(other)
            let app = try LiftApp(path: "", inMemory: true)
            try app.database.save(try other.database.all(Mesocycle.self))
            let first = try Self.finish(app)
            #expect(first.onboarded)

            var profile = try #require(app.read?.profile)
            profile.heightCm = 185
            profile.updatedAt = Self.noonDate.addingTimeInterval(60)
            try app.save([ProfileRecord(profile)])
            let second = try Self.finish(app, nowMillis: Self.noon + 120_000)
            #expect(second.onboarded && second.revision == first.revision + 1, "the change to the profile alone")
            #expect(try app.database.all(ProfileRecord.self).map(\.profile.heightCm) == [185])
            #expect(try app.database.all(Mesocycle.self).count == 1)
        }

        @Test func aRetryPlansFromTheRecordsThatWereSaved() throws {
            let app = try LiftApp(path: "", inMemory: true)
            // The settings and the gym commit, then the read after them fails.
            var failNextRead = false
            app.beforeSave = { type in if type == LiftSettings.self { failNextRead = true } }
            app.beforeRead = {
                defer { failNextRead = false }
                return failNextRead ? .storage("read failed") : nil
            }
            #expect(throws: LiftCoreError.storage("read failed")) { try Self.finish(app) }

            app.beforeSave = nil
            #expect(try Self.finish(app).onboarded)
            let gym = try #require(try app.database.all(Gym.self).first)
            #expect(app.read?.gym.id == gym.id)
            #expect(app.read?.settings.onboardedAt == Self.noonDate)
            #expect(try app.database.all(Mesocycle.self).count == 1)
            #expect(try app.database.all(Gym.self).count == 1)
        }

        @Test func aFinishThatFailedAtTheStartIsRetriedFromTheStart() throws {
            let app = try LiftApp(path: "", inMemory: true)
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: LiftCoreError.self) { try Self.finish(app) }
            #expect(try Self.status(app.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo)).onboarded == false)

            let status = try Self.finish(app)
            #expect(status.onboarded)
            #expect(try app.database.all(Mesocycle.self).count == 1)
            #expect(try app.database.all(ProfileRecord.self).count == 1)
            #expect(try app.database.all(MeasurementRecord.self).count == 1)
        }

        /// A finish that was cut off left its profile, and the clock has been set back since.
        @Test func aFinishGoesOverAProfileFromAheadOfTheClock() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let ahead = Self.noonDate.addingTimeInterval(60)
            try app.database.save([ProfileRecord(SharedProfile(createdBy: .liftTrack, createdAt: ahead, updatedAt: ahead))])
            #expect(try Self.finish(app).onboarded)
            let stored = try #require(app.database.all(ProfileRecord.self).first)
            #expect(stored.profile.goals == app.read?.profile?.goals && !stored.profile.goals.isEmpty)
            #expect(stored.updatedAt > ahead && stored.profile.updatedAt == stored.updatedAt)
        }

        /// The same record saved twice before the store is read again, the second time by a clock that's behind the first.
        @Test func aSecondSaveBeatsThisHandlesFirst() throws {
            let app = try LiftApp(path: "", inMemory: true)
            var settings = LiftSettings(id: LiftSettings.singletonID, updatedAt: Self.noonDate.addingTimeInterval(60))
            try app.save([settings])
            settings.autoPrioritise = false
            settings.updatedAt = Self.noonDate
            try app.save([settings])
            #expect(try app.database.all(LiftSettings.self).map(\.autoPrioritise) == [false])
        }

        @Test func aStoreSetUpBeforeGetsNoSecondBlock() throws {
            let app = try LiftApp(path: "", inMemory: true)
            // Another device finished first: its settings are here, and its block has not arrived yet.
            let earlier = Date(timeIntervalSince1970: 1_797_000_000)
            try app.database.save([LiftSettings(id: LiftSettings.singletonID, onboardedAt: earlier, updatedAt: earlier)])
            let status = try Self.finish(app)
            #expect(status.onboarded)
            #expect(try app.database.all(Mesocycle.self).isEmpty)
        }

        /// The app was closed before the finish was answered, and what was sent then arrives again: the person is set up, and may have
        /// changed their profile since.
        @Test func aFinishThatArrivesAfterSetupChangesNothing() throws {
            try withFolder { path in
                let app = try LiftApp(path: path, inMemory: false)
                _ = try Self.finish(app)
                var profile = try #require(app.read?.profile)
                profile.goals = [.leaner]
                profile.updatedAt = Self.noonDate.addingTimeInterval(60)
                try app.save([ProfileRecord(profile)])
                let stored = try app.database.exportBackup(app: .liftTrack, created: Self.noonDate)

                let reopened = try LiftApp(path: path, inMemory: false)
                let status = try Self.finish(reopened, nowMillis: Self.noon + 120_000)
                #expect(status.onboarded && status.revision == 0)
                #expect(try reopened.database.exportBackup(app: .liftTrack, created: Self.noonDate) == stored)
            }
        }

        @Test func aNewerFileIsNewerData() throws {
            try withFolder { path in
                // What a newer Stadig Lift would leave: a file at a version this one doesn't know.
                let newer = try SQLiteConnection(path: path)
                try newer.exec("PRAGMA user_version = 2")
                newer.close()
                let before = try Data(contentsOf: URL(fileURLWithPath: path))
                #expect(throws: LiftCoreError.newerData) { try LiftApp(path: path, inMemory: false) }
                #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == before)
                // Nor is anything of SQLite's own left beside it.
                let folder = URL(fileURLWithPath: path).deletingLastPathComponent().path
                #expect(try FileManager.default.contentsOfDirectory(atPath: folder) == [URL(fileURLWithPath: path).lastPathComponent])
            }
        }

        @Test func anUnopenablePathIsStorage() throws {
            try withFolder { path in
                // Under a file, where nobody can make a folder: whoever runs the tests may be let make one anywhere else.
                try Data("a file".utf8).write(to: URL(fileURLWithPath: path))
                let error = #expect(throws: LiftCoreError.self) { try LiftApp(path: path + "/dir/lift.sqlite", inMemory: false) }
                guard case .storage(let message) = error else {
                    Issue.record("Expected .storage, got \(String(describing: error))")
                    return
                }
                #expect(!message.isEmpty)
            }
        }

        @Test func aFileKeepsWhatWasFinished() throws {
            try withFolder { path in
                let status = try Self.finish(LiftApp(path: path, inMemory: false))
                let reopened = try LiftApp(path: path, inMemory: false)
                // A new handle starts counting its own writes, and reads the same person.
                let again = try Self.status(reopened.statusJSON(nowMillis: Self.noon, zoneID: Self.oslo))
                #expect(again == AppStatus(onboarded: true, revision: 0, summary: nil, today: status.today))
            }
        }

        @Test func badJSONIsAnInvalidRequest() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let calls: [() throws -> String] = [
                { try app.completeOnboarding(answersJSON: "{", nowMillis: Self.noon, zoneID: Self.oslo) },
                { try app.onboardingJSON(requestJSON: "{", nowMillis: Self.noon, zoneID: Self.oslo) },
            ]
            for call in calls {
                let error = #expect(throws: LiftCoreError.self) { try call() }
                guard case .invalidRequest(let words) = error else {
                    Issue.record("Expected .invalidRequest, got \(String(describing: error))")
                    return
                }
                #expect(!words.isEmpty)
            }
            #expect(try app.database.all(ProfileRecord.self).isEmpty)
        }

        /// Kotlin logs the words, and an answer is nobody's business there.
        @Test func anAnswerThatCantBeReadIsNamedByItsPlace() throws {
            let app = try LiftApp(path: "", inMemory: true)
            func refused(_ minutes: String, _ words: String) {
                let json = Self.json(Self.answers).replacing(#""minutesPerSession":45"#, with: #""minutesPerSession":\#(minutes)"#)
                #expect(throws: LiftCoreError.invalidRequest(words)) {
                    try app.completeOnboarding(answersJSON: json, nowMillis: Self.noon, zoneID: Self.oslo)
                }
            }
            refused(#""long""#, "typeMismatch(Int) at minutesPerSession")
            // Swift gives no place for a number that doesn't fit its field, only the number.
            refused("45.5", "dataCorrupted")
        }

        @Test func anUnknownNameIsAnInvalidRequest() throws {
            let app = try LiftApp(path: "", inMemory: true)
            var unknown = Self.answers
            unknown.goals = ["richer"]
            #expect(throws: LiftCoreError.invalidRequest("Unknown goal 'richer'")) { try Self.finish(app, unknown) }
            // Nothing was saved from answers that could not be read.
            #expect(try app.database.all(ProfileRecord.self).isEmpty)

            let step = OnboardingRequest(step: "dinner", move: 0, answers: nil, typed: nil, healthAvailable: false, localeID: "en-US")
            #expect(throws: LiftCoreError.invalidRequest("Unknown step 'dinner'")) {
                try app.onboardingJSON(requestJSON: Self.json(step), nowMillis: Self.noon, zoneID: Self.oslo)
            }
        }

        @Test func anUnknownZoneIsRefused() throws {
            let app = try LiftApp(path: "", inMemory: true)
            #expect(throws: LiftCoreError.unknownTimeZone("Mars/Base")) { try app.statusJSON(nowMillis: Self.noon, zoneID: "Mars/Base") }
            #expect(throws: LiftCoreError.unknownTimeZone("Mars/Base")) {
                try app.completeOnboarding(answersJSON: Self.json(Self.answers), nowMillis: Self.noon, zoneID: "Mars/Base")
            }
        }

        @Test func theDayFollowsTheZone() throws {
            let app = try LiftApp(path: "", inMemory: true)
            // 2026-12-12 23:30 UTC: already the 13th in Oslo, still the 12th in Los Angeles.
            let late: Int64 = 1_797_118_200_000
            #expect(try Self.status(app.statusJSON(nowMillis: late, zoneID: "Europe/Oslo")).today == "2026-12-13")
            #expect(try Self.status(app.statusJSON(nowMillis: late, zoneID: "America/Los_Angeles")).today == "2026-12-12")
        }

        @Test func theBlockStartsOnTheDayInTheZonePassed() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let late: Int64 = 1_797_118_200_000
            _ = try app.completeOnboarding(answersJSON: Self.json(Self.answers), nowMillis: late, zoneID: "America/Los_Angeles")
            let block = try #require(try app.database.all(Mesocycle.self).first)
            #expect(block.block.start == Self.december12)
        }

        @Test func theAnalysisIsDoneAgainWhenTheDayMovesOn() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try Self.finish(app)
            #expect(app.read?.analysedOn == Self.december12)
            // Later the same day: the analysis is kept.
            _ = try app.statusJSON(nowMillis: Self.noon + 3_600_000, zoneID: Self.oslo)
            #expect(app.read?.analysedOn == Self.december12)
            // Midnight in Oslo has passed.
            let next = try Self.status(app.statusJSON(nowMillis: Self.noon + 86_400_000, zoneID: Self.oslo))
            #expect(next.today == "2026-12-13")
            #expect(app.read?.analysedOn == Day(year: 2026, month: 12, day: 13))
        }

        @Test func twoMomentsOnTheSameDayGiveTheSameAnalysis() throws {
            // Two handles set up the same person eight hours apart: nothing in the analysis reads the wall clock.
            struct Seen: Equatable {
                var dayName: String?
                var doneThisWeek: Int?
                var phase: PhaseKind?
                var loadingWeeks: Int?
                var start: Day?
            }
            func analysed(at millis: Int64) throws -> Seen {
                let app = try LiftApp(path: "", inMemory: true)
                _ = try Self.finish(app, nowMillis: millis)
                let analysis = try #require(try app.current(LiftApp.Moment(nowMillis: millis, zoneID: Self.oslo)).analysis)
                return Seen(
                    dayName: analysis.next?.day.name, doneThisWeek: analysis.next?.doneThisWeek, phase: analysis.phase.kind,
                    loadingWeeks: analysis.block?.loadingWeeks, start: analysis.block?.start)
            }
            let morning = try analysed(at: Self.noon - 4 * 3_600_000)
            let evening = try analysed(at: Self.noon + 4 * 3_600_000)
            #expect(morning == evening)
            #expect(morning.dayName != nil)
            // Years from the real date, so a clock read somewhere in the analysis would show.
            let later: Int64 = 1_938_000_000_000
            let early = try analysed(at: later)
            let afterwards = try analysed(at: later + 4 * 3_600_000)
            #expect(early == afterwards)
            #expect(early.start == Day(Date(timeIntervalSince1970: 1_938_000_000), timeZone: TimeZone(identifier: Self.oslo) ?? .gmt))
        }
    }
}
