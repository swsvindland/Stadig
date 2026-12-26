import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// What Stadig Lift does with Stadig Macro's plan, its fast and the profile it set up, once they're in the shared folder. What a phase
    /// does to a block is SystemCore's and LiftEngine's, with tests of their own; these are that it reaches the screens, for as long as it
    /// counts and no longer. At noon on Wednesday 2026-12-16 in Oslo, unless a test says otherwise.
    @Suite("Stadig Macro's plan in Stadig Lift")
    struct SharedPlanTests: SheetSuite {
        typealias Shared = LiftAppSharedTests
        typealias Plan = PlanScreenTests
        typealias Next = NextBlockTests
        static let minute: Int64 = 60_000
        static let day: Int64 = 86_400_000
        /// A minute after setup, for a block that's started: two made at one instant are in the order of their random ids.
        static let soon = now + minute

        static func phase(_ kind: PhaseKind, from start: Day, weeks: Int) -> NutritionPhase {
            NutritionPhase(kind: kind, plannedWeeks: weeks, start: start, source: .macroTrack)
        }

        /// Three weeks into a cut of eleven, to 14 February.
        static let cut = phase(.cut, from: Day(year: 2026, month: 11, day: 30), weeks: 11)

        /// Stadig Macro shares a plan, touched at `millis`, and Stadig Lift comes to the front.
        static func share(
            _ phone: Shared.Phone, _ app: LiftApp, _ phase: NutritionPhase?, then upcoming: [NutritionPhase] = [], fast: PublishedFast? = nil,
            at millis: Int64 = now
        ) throws {
            let summary = NutritionSummary(
                phase: phase, upcoming: upcoming, maintenanceKcal: 2_600, days: [], fast: fast, updated: date(millis))
            try phone.write(summary, .nutrition, at: millis)
            try phone.hand(to: app, at: millis)
        }

        static func onboarding(_ app: LiftApp, _ step: String = "welcome", move: Int = 0, _ answers: OnboardingAnswers? = nil) throws
            -> OnboardingScreen
        {
            let request = OnboardingRequest(step: step, move: move, answers: answers, typed: nil, healthAvailable: false, localeID: "en-US")
            return try decoded(app.onboardingJSON(requestJSON: BridgeJSON.string(request), nowMillis: now, zoneID: Today.oslo))
        }

        /// Setup's steps from its first request to its end, each reached by Continue, and the last screen.
        static func walk(_ app: LiftApp) throws -> (steps: [String], last: OnboardingScreen) {
            var screen = try onboarding(app)
            var steps = [screen.step]
            while !screen.isLast, steps.count < 20 {
                if screen.answers.goals.isEmpty { screen.answers.goals = ["stronger"] }
                screen = try onboarding(app, screen.step, move: 1, screen.answers)
                #expect(screen.position == steps.count)
                steps.append(screen.step)
            }
            return (steps, screen)
        }

        static let made = Day(year: 2026, month: 11, day: 20)

        /// Somebody who set up Stadig Macro in November, in kilograms on a phone set to American English.
        static func profile() throws -> SharedProfile {
            let zone = try #require(TimeZone(identifier: Today.oslo))
            return SharedProfile(
                goals: [.leaner, .stronger], schedule: TrainingSchedule(daysPerWeek: 3, minutesPerSession: 60), experience: .intermediate,
                sex: .female, birthYear: 1992, heightCm: 168, units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack,
                createdAt: made.date(timeZone: zone), updatedAt: made.date(timeZone: zone))
        }

        /// How many sets the block planned next has, over all its weeks.
        static func sets(_ app: LiftApp, at millis: Int64 = now) throws -> Int {
            _ = try Next.ask(app, at: millis)
            return try #require(app.preview).block.days.flatMap(\.strengthSlots).flatMap(\.sets).reduce(0, +)
        }

        // MARK: Setup

        @Test func setupReusesMacrosProfile() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                try phone.write(Self.profile(), .profile)
                try phone.hand(to: app)
                let first = try Self.onboarding(app)
                #expect(first.reusedProfile && first.count == 4)
                let answers = first.answers
                #expect(answers.goals == ["leaner", "stronger"] && answers.daysPerWeek == 3 && answers.minutesPerSession == 60)
                #expect(answers.sex == "female" && answers.birthYear == 1992 && answers.heightCm == 168 && answers.weightUnit == "kg")
                let (steps, last) = try Self.walk(app)
                #expect(steps == ["welcome", "focus", "equipment", "phase", "ready"])
                #expect(last.position == last.count && last.reusedProfile && last.answers == answers)
            }
        }

        @Test func setupLeavesThePhaseToMacro() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                #expect(try Self.walk(app).steps.contains("phase"))
                try Self.share(phone, app, Self.cut)
                let (steps, _) = try Self.walk(app)
                #expect(steps == ["welcome", "goals", "focus", "schedule", "equipment", "experience", "outside", "body", "ready"])
            }
        }

        @Test func alsoWhileMacroIsLearning() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                try phone.write(Self.profile(), .profile)
                try Self.share(phone, app, nil)
                #expect(try Self.walk(app).steps == ["welcome", "focus", "equipment", "ready"])
            }
        }

        @Test func finishingKeepsWhoMadeTheProfile() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                try phone.write(Self.profile(), .profile)
                try phone.hand(to: app)
                let answers = Self.with(try Self.walk(app).last.answers) { $0.equipment = "homeGym" }
                #expect(try LiftAppTests.finish(app, answers, nowMillis: Self.now).onboarded)
                let saved = try ProfileEditTests.stored(app)
                #expect(try saved.createdBy == .macroTrack && saved.createdAt == Self.profile().createdAt)
                #expect(saved.updatedAt == Self.date(Self.now))
                #expect(saved.goals == [.leaner, .stronger] && saved.heightCm == 168 && saved.equipment.rawValue == "homeGym")
                #expect(phone.files.read(.profile) == saved)
                #expect(try app.database.all(ProfileRecord.self).count == 1)
            }
        }

        /// While its question is on screen, or before it: there's a way on, and it isn't asked.
        @Test func aPlanArrivingMidSetupDropsThePhase() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                let first = try Self.onboarding(app)
                #expect(first.count == 9)
                try Self.share(phone, app, Self.cut)
                let phase = try Self.onboarding(app, "phase", Today.answers)
                #expect(phase.count == 8 && phase.position == 7 && !phase.isLast)
                #expect(try Self.onboarding(app, "phase", move: 1, Today.answers).step == "ready")
                #expect(try Self.onboarding(app, "body", move: 1, Today.answers).step == "ready")
            }
        }

        @Test func aProfileArrivingMidSetupChangesNothing() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                let first = try Self.onboarding(app)
                try phone.write(Self.profile(), .profile)
                try phone.hand(to: app)
                let goals = try Self.onboarding(app, "goals", move: 1, Today.answers)
                #expect(goals.step == "focus" && goals.count == first.count && !goals.reusedProfile && goals.answers == Today.answers)
                #expect(try Self.onboarding(app, "body", move: 1, Today.answers).step == "phase")
                // What was answered here is the later word on the person, wherever the profile began.
                _ = try LiftAppTests.finish(app, Today.answers, nowMillis: Self.now)
                #expect(try ProfileEditTests.stored(app).heightCm == 180 && phone.files.read(.profile)?.heightCm == 180)
            }
        }

        /// Shown the questions once more, from the start: a setup that was closed on its way isn't one to reuse, though its profile may
        /// have been saved and shared.
        @Test func aSetupCutOffHereIsAskedAgain() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                let own = Self.with(try Self.profile()) { $0.createdBy = .liftTrack }
                try app.save([ProfileRecord(own)])
                _ = try phone.status(app)
                #expect(phone.files.read(.profile) == own)
                let next = try phone.open()
                #expect(try !Self.onboarding(next).reusedProfile)
            }
        }

        /// Its own profile from before it was installed again, which the family's folder still has.
        @Test func aProfileOfItsOwnFromBeforeIsReused() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                try phone.write(Self.with(try Self.profile()) { $0.createdBy = .liftTrack }, .profile)
                try phone.hand(to: app)
                #expect(try Self.onboarding(app).reusedProfile)
            }
        }

        @Test func aReusedProfileKeepsOnlyWhatCouldBe() throws {
            try Shared.phone { phone in
                let app = try phone.open()
                try phone.write(Self.with(try Self.profile()) { $0.birthYear = 19_920 }, .profile)
                let url = phone.macro.directory.appending(path: SharedKey.profile.path)
                let written = try String(contentsOf: url, encoding: .utf8)
                let impossible = written.replacing("\"heightCm\":168", with: "\"heightCm\":1e300")
                try #require(impossible != written)
                try Data(impossible.utf8).write(to: url)
                try phone.hand(to: app)
                let (_, last) = try Self.walk(app)
                #expect(last.reusedProfile && last.answers.birthYear == nil && last.answers.heightCm == nil && last.answers.sex == "female")
                _ = try LiftAppTests.finish(app, last.answers, nowMillis: Self.now)
                let saved = try ProfileEditTests.stored(app)
                #expect(saved.birthYear == nil && saved.heightCm == nil && saved.sex == .female)
            }
        }

        // MARK: Blocks

        @Test func theNextBlockFollowsMacrosPhase() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = nil })
                #expect(try Next.ask(app).kind == "question")
                try Self.share(phone, app, Self.cut)
                let shown = try Next.ask(app)
                #expect(shown.kind == "plan" && shown.reason == "Stadig Macro has set your phase: cut.")
                #expect(app.preview?.block.phase.kind == .cut && app.preview?.block.block.kind == .standard)
            }
        }

        @Test func theNextBlockFollowsMacrosPhaseWhileLearning() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "cutting" })
                try Self.share(phone, app, nil)
                let shown = try Next.ask(app)
                #expect(
                    shown.reason
                        == "Stadig Macro is still learning your maintenance, so this block is general strength and size that works in any phase. Volume adjusts at the next boundary."
                )
                #expect(shown.kind == "plan" && app.preview?.block.block.kind == .neutral)
            }
        }

        @Test func aBlockEndsWithMacrosPhase() throws {
            try Shared.phone { phone in
                let app = try phone.setUp()
                let bulk = Self.phase(.leanBulk, from: Day(year: 2026, month: 11, day: 23), weeks: 8)
                try Self.share(phone, app, bulk, then: [Self.phase(.cut, from: Day(year: 2027, month: 1, day: 18), weeks: 6)])
                let shown = try Next.ask(app)
                #expect(app.preview?.block.block.end == Day(year: 2027, month: 1, day: 17) && bulk.end == app.preview?.block.block.end)
                let reasons = try #require(app.preview).block.rationale.reasons
                #expect(reasons.contains { $0.hasPrefix("This block ends with Stadig Macro's lean bulk, 5 weeks from its start") })
                #expect(shown.plan != nil)
            }
        }

        @Test func aNewPhasePutsTheBlockOutOfStep() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "maintaining" })
                try Plan.addTrainingBlock(app, from: Today.december(16))
                #expect(try Plan.plan(app).replan == nil)
                try Self.share(phone, app, Self.cut)
                #expect(try Plan.plan(app).replan?.reasons == ["Planned for maintenance; Stadig Macro has you on a cut now."])
                #expect(try Today.today(app, Self.now).replan != nil)

                let plan = try #require(Next.ask(app, replan: true, at: Self.soon).plan)
                _ = try Next.ask(app, "start", replan: true, plan: plan.previewID, at: Self.soon)
                #expect(try Plan.plan(app).replan == nil)
                #expect(try Plan.block(app).phase.kind == .cut)
            }
        }

        @Test func aPhaseEndingInsideTheBlockSaysWhichWeek() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "bulking" })
                try Plan.addTrainingBlock(app, from: Today.december(16))
                try Plan.edit(app) {
                    $0.block = BlockScheduler.aligned(
                        TrainingBlock(id: $0.block.id, kind: .standard, start: $0.block.start, loadingWeeks: 7))
                }
                try Self.share(phone, app, Self.phase(.leanBulk, from: Day(year: 2026, month: 11, day: 23), weeks: 8))
                let ends = "Stadig Macro's lean bulk ends in week 5 of this block's 8, with loading still to go."
                let said = try Plan.plan(app).replan?.reasons
                #expect(said == [ends])
            }
        }

        @Test func aFreshCutHoldsVolume() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "maintaining" })
                let usual = try Self.sets(app)
                try Self.share(phone, app, Self.cut)
                #expect(app.read?.analysis?.phase.effects.volumeTolerance == 0.85)
                #expect(try Self.sets(app) < usual)
            }
        }

        // MARK: A plan that no longer counts

        @Test func withNoPlanThePersonsAnswerCounts() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "cutting" })
                #expect(app.read?.analysis?.phase.kind == .cut && app.read?.analysis?.phase.source == .selfReported)
                try Self.share(phone, app, Self.phase(.leanBulk, from: Self.made, weeks: 20))
                #expect(app.read?.analysis?.phase.kind == .leanBulk)
            }
        }

        @Test func withNeitherMaintenanceIsAssumed() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = nil })
                #expect(app.read?.analysis?.phase == .assumedMaintenance)
            }
        }

        @Test func aPlanOverFourWeeksOldIsNoPlan() throws {
            try Shared.phone { phone in
                let app = try phone.setUp()
                try Self.share(phone, app, Self.cut)
                // It's counted in the person's days: late on the 28th, and a minute into the 29th.
                let lastMinute = try Today.decemberAt(16, 23, 59) + 28 * Self.day
                _ = try phone.status(app, at: lastMinute)
                #expect(app.read?.nutrition?.phase == Self.cut)
                _ = try phone.status(app, at: lastMinute + Self.minute)
                #expect(app.read?.nutrition == nil && app.read?.shared.plan?.phase == Self.cut)
            }
        }

        @Test func itsPhaseIsAskedForAgain() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = nil })
                try Self.share(phone, app, Self.cut)
                #expect(try Next.ask(app, at: Self.now + 28 * Self.day).kind == "plan")
                #expect(try Next.ask(app, at: Self.now + 29 * Self.day).kind == "question")
            }
        }

        @Test func noReplanIsOfferedBecauseAPlanGrewOld() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "bulking" })
                try Self.share(phone, app, Self.cut)
                let plan = try #require(Next.ask(app, at: Self.soon).plan)
                _ = try Next.ask(app, "start", plan: plan.previewID, at: Self.soon)
                for days in [0, 28, 29] {
                    #expect(try Plan.plan(app, at: Self.now + Int64(days) * Self.day).replan == nil, "Day \(days)")
                    #expect(try Plan.block(app).block.kind == .standard, "and it's of that block, not the assessment")
                }
                #expect(app.read?.nutrition == nil && app.read?.analysis?.phase.kind == .leanBulk)
            }
        }

        @Test func anOldCutDoesNotHoldVolume() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "maintaining" })
                let later = Self.now + 29 * Self.day
                let usual = try Self.sets(app, at: later)
                try Self.share(phone, app, Self.cut)
                #expect(try Self.sets(app, at: later) == usual)
                #expect(app.read?.analysis?.phase.effects.volumeTolerance == 1)
            }
        }

        @Test(arguments: ["damaged", "newer"]) func aPlanThatCantBeReadIsNoPlan(_ kind: String) throws {
            let app = try Today.setUp(Self.with(Today.answers) { $0.phase = nil })
            try TodayAnswersTests.debug(app) { $0.macro = "cut" }
            #expect(app.read?.nutrition?.phase?.kind == .cut)
            try TodayAnswersTests.debug(app) { $0.macro = kind }
            #expect(app.read?.nutrition == nil && app.read?.shared.plan == nil)
            #expect(try Next.ask(app).kind == "question" && SettingsScreenTests.settings(app).macroPhase == nil)
        }

        /// Numbers no plan has, which a file can: every screen that goes by them answers.
        @Test func aPlanOfImpossibleNumbersStopsNothing() throws {
            try Shared.phone { phone in
                let app = try phone.setUp()
                for number in [1e300, -1e300, -5] {
                    let phase = NutritionPhase(
                        kind: .cut, ratePerWeek: number, plannedWeeks: number > 0 ? .max : .min, start: Self.cut.start, source: .macroTrack)
                    let after = NutritionPhase(
                        kind: .leanBulk, ratePerWeek: number, plannedWeeks: .max, start: Day(year: 9_999, month: 12, day: 31), source: .macroTrack)
                    let fast = PublishedFast(start: Self.date(Self.now - 30 * 60 * Self.minute), goalHours: number)
                    let summary = NutritionSummary(
                        phase: phase, upcoming: [after], maintenanceKcal: number, days: [], fast: fast, updated: Self.date(Self.now))
                    try phone.write(summary, .nutrition)
                    try phone.hand(to: app)
                    #expect(app.read?.nutrition?.phase?.kind == .cut, "\(number)")
                    #expect(try Next.ask(app).kind == "plan" && Today.today(app, Self.now).week.isEmpty == false, "\(number)")
                    #expect(try Plan.plan(app).block != nil && SettingsScreenTests.settings(app).macroPhase == "Cut", "\(number)")
                }
            }
        }

        // MARK: A fast

        /// At noon on Thursday the 17th, a day the answers train on.
        static let thursday = now + day

        static func fast(hours: Int64, goal: Double = 48, at millis: Int64 = thursday) -> PublishedFast {
            PublishedFast(start: date(millis - hours * 60 * minute), goalHours: goal)
        }

        static func word(_ app: LiftApp, at millis: Int64 = thursday) throws -> ActionView? {
            try Today.today(app, millis).actions.first { $0.kind == "fasting" }
        }

        @Test func aLongFastIsSaid() throws {
            try Shared.phone { phone in
                let app = try phone.setUp()
                try Self.share(phone, app, nil, fast: Self.fast(hours: 23), at: Self.thursday)
                #expect(try app.read?.analysis?.next?.scheduledToday == true && Self.word(app) == nil)
                try Self.share(phone, app, nil, fast: Self.fast(hours: 30), at: Self.thursday)
                let word = try #require(try Self.word(app))
                #expect(word.title == "Lifting on a long fast")
                #expect(word.detail.hasPrefix("You're 30 hours into a fast (Stadig Macro)."))
            }
        }

        @Test func notInADeloadNorAfterTraining() throws {
            try Shared.phone { phone in
                let app = try phone.setUp()
                try Self.share(phone, app, nil, fast: Self.fast(hours: 30), at: Self.thursday)
                let evening = Self.thursday + 9 * 60 * Self.minute
                #expect(try Self.word(app, at: evening) != nil)
                try app.save([try Today.session(17, "Upper A")])
                #expect(try Self.word(app, at: evening) == nil)
            }
            try Shared.phone { phone in
                let app = try phone.setUp()
                try Plan.addTrainingBlock(app, from: Today.december(16))
                var said: [Bool: Int] = [:]
                // A week of loading, then the deload's, each day thirty hours into a fast of its own.
                let block = try #require(app.read?.analysis?.block)
                let days = try #require((0..<70).first { block.week(of: Today.december(16).adding(days: $0)) == .deload })
                for offset in (days - 7)..<(days + 7) {
                    let at = Self.now + Int64(offset) * Self.day
                    try Self.share(phone, app, nil, fast: Self.fast(hours: 30, at: at), at: at)
                    guard app.read?.analysis?.next?.scheduledToday == true else { continue }
                    said[offset >= days, default: 0] += try Self.word(app, at: at) == nil ? 0 : 1
                }
                #expect(said == [false: 4, true: 0])
            }
        }

        @Test func aFastLeftRunningStopsBeingSaid() throws {
            try Shared.phone { phone in
                let app = try phone.setUp()
                try Self.share(phone, app, nil, fast: Self.fast(hours: 192, goal: 168), at: Self.thursday)
                #expect(try Self.word(app) != nil)
                try Self.share(phone, app, nil, fast: Self.fast(hours: 193, goal: 168), at: Self.thursday)
                #expect(try Self.word(app) == nil && app.read?.nutrition != nil)
            }
        }

        @Test(arguments: ["1e300", "-1e300"]) func aFastWithNoRealStartSaysNothing(_ start: String) throws {
            try Shared.phone { phone in
                let app = try phone.setUp()
                let fast = Self.fast(hours: 30)
                try phone.write(
                    NutritionSummary(phase: nil, maintenanceKcal: nil, days: [], fast: fast, updated: Self.date(Self.thursday)), .nutrition,
                    at: Self.thursday)
                let url = phone.macro.directory.appending(path: SharedKey.nutrition.path)
                let written = try String(contentsOf: url, encoding: .utf8)
                let impossible = written.replacing("\"start\":\(fast.start.wholeMilliseconds)", with: "\"start\":\(start)")
                try #require(impossible != written)
                try Data(impossible.utf8).write(to: url)
                try phone.hand(to: app, at: Self.thursday)
                #expect(try app.read?.shared.plan != nil && app.read?.nutrition?.fast == nil && Self.word(app) == nil)
            }
        }

        // MARK: Settings

        @Test func settingsNamesMacrosPhase() throws {
            try Shared.phone { phone in
                let app = try phone.setUp(Self.with(Today.answers) { $0.phase = "bulking" })
                #expect(try SettingsScreenTests.settings(app).macroPhase == nil)
                try Self.share(phone, app, Self.cut)
                let named = try SettingsScreenTests.settings(app)
                // The person's own answer stays under it, for the day Stadig Macro's doesn't count.
                #expect(named.macroPhase == "Cut" && named.phase == "bulking")
                for (days, label) in [(28, "Cut"), (29, nil)] as [(Int64, String?)] {
                    #expect(try SettingsScreenTests.settings(app, at: Self.now + days * Self.day).macroPhase == label, "Day \(days)")
                }
                try Self.share(phone, app, nil, at: Self.now + Self.minute)
                #expect(try SettingsScreenTests.settings(app).macroPhase == nil, "still learning, as on iOS the question is there")
            }
        }

        // MARK: The debug launches

        @Test func theSeedsAreInAFolderOfTheirOwn() throws {
            for seed in LiftApp.MacroSeed.allCases {
                let app = try Today.setUp()
                try TodayAnswersTests.debug(app) { $0.macro = seed.rawValue }
                let nutrition = app.read?.nutrition
                switch seed {
                case .cut: #expect(nutrition?.phase?.start == Day(year: 2026, month: 11, day: 25) && nutrition?.phase?.kind == .cut)
                case .plan: #expect(nutrition?.plan.map(\.kind) == [.cut, .maintenance])
                case .learning: #expect(nutrition != nil && nutrition?.phase == nil && nutrition?.fast == nil)
                case .fast: #expect(nutrition?.fast?.hours(at: Self.date(Self.now)) == 30)
                case .scores: #expect(app.read?.shared.macroScores?.points(.vitality).count == 43 && nutrition == nil)
                case .old: #expect(nutrition == nil && app.read?.shared.plan?.phase?.kind == .cut)
                case .damaged, .newer: #expect(nutrition == nil && app.read?.shared.plan == nil)
                }
            }
            // Over a real store there's nothing of the kind, whatever the launch asks.
            try Shared.phone { phone in
                let app = try phone.setUp()
                let before = Shared.bytes(phone)
                try TodayAnswersTests.debug(app) { ($0.macro, $0.sharedProfile) = ("cut", true) }
                #expect(app.read?.nutrition == nil && Shared.bytes(phone) == before)
            }
        }

        @Test func theSharedProfileIsForSetup() throws {
            let app = try LiftApp(path: "", inMemory: true)
            try TodayAnswersTests.debug(app) { $0.sharedProfile = true }
            #expect(try Self.onboarding(app).reusedProfile)
            // Over a real store the folder stays as it was, for the profile Stadig Macro may yet make.
            try Shared.phone { phone in
                let app = try phone.open()
                let before = Shared.bytes(phone)
                try TodayAnswersTests.debug(app) { $0.sharedProfile = true }
                #expect(try !Self.onboarding(app).reusedProfile && Shared.bytes(phone) == before)
            }
        }
    }
}
