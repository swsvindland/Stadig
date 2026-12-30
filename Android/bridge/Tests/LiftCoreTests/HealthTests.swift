import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Health Connect through the bridge, asked as Kotlin asks: a look, what it says to read, and what was read. What a night, a day's average
    /// or a workout's type is are SystemCore's and LiftEngine's rules, with tests of their own: these are what's asked for and when, what's
    /// taken of an answer, what goes again, and what the screens and Stadig Macro have of it. At noon on Wednesday 2026-12-16 in Oslo, by
    /// made-up people and an app called Sample Runner.
    @Suite("Health Connect")
    struct HealthTests: SheetSuite {
        typealias Kind = HealthStanding.Kind
        typealias Records = RecordAnswerTests

        static let minute: Int64 = 60_000
        static let hour = 60 * minute
        static let day = 24 * hour

        /// What Kotlin has between two calls: the handle, and the line it keeps for the person.
        final class Phone {
            var app: LiftApp
            var kept: String?

            init(_ app: LiftApp, kept: String? = nil) { (self.app, self.kept) = (app, kept) }

            @discardableResult
            func ask(
                _ kind: String = "look", on: Bool? = nil, force: Bool = false, availability: String? = "available",
                granted: [Kind]? = Kind.allCases, at millis: Int64 = now
            ) throws -> HealthAnswer {
                let request = HealthRequest(
                    kind: kind, on: on, force: force, availability: availability, granted: granted?.map(\.rawValue), kept: kept)
                let answer: HealthAnswer = try decoded(
                    app.healthJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
                kept = answer.keep
                return answer
            }

            @discardableResult
            func take(_ reading: HealthReading, at millis: Int64 = now) throws -> AppStatus {
                try decoded(app.takeHealthJSON(readingJSON: BridgeJSON.string(reading), nowMillis: millis, zoneID: Today.oslo))
            }

            /// A look, and what it asked for with `change` in it.
            @discardableResult
            func read(granted: [Kind] = Kind.allCases, at millis: Int64 = now, _ change: (inout HealthReading) throws -> Void) throws -> AppStatus {
                let plan = try #require(try ask(force: true, granted: granted, at: millis).read)
                var reading = HealthTests.nothing(plan.ticket)
                try change(&reading)
                return try take(reading, at: millis)
            }

            var values: HealthValues { app.health.values }
            func today(at millis: Int64 = now) throws -> TodayScreen { try Today.today(app, millis) }
        }

        static func setUp(_ answers: OnboardingAnswers = Today.answers, _ seed: (LiftApp) throws -> Void = { _ in }) throws -> Phone {
            Phone(try Today.setUp(answers, seed))
        }

        /// A reading that found nothing.
        static func nothing(_ ticket: Int) -> HealthReading {
            HealthReading(
                ticket: ticket, failed: [], wholeFromMillis: [:], weight: nil, bodyFat: nil, vo2Max: nil, restingHeartRate: nil, sleep: [],
                hrv: [], restingDays: [], steps: [], workouts: [])
        }

        static func sleep(_ from: Int64, _ to: Int64, _ stage: String = "light") -> HealthSleep {
            HealthSleep(fromMillis: from, toMillis: to, stage: stage)
        }

        /// Eight hours to 7 in the morning of `day` in December, or `hours` of them.
        static func night(_ day: Int, hours: Int64 = 8) throws -> HealthSleep {
            let end = try Today.decemberAt(day, 7)
            return sleep(end - hours * hour, end)
        }

        /// `count` steps on each of the `days` days up to today.
        static func steps(_ count: Int64, days: Int) -> [HealthSteps] {
            (0..<days).map { HealthSteps(day: Today.december(16).adding(days: -$0).iso, count: count) }
        }

        static let ran = "4F3B2A10-5C6D-4E7F-8091-A2B3C4D5E6F7"

        /// Forty minutes' run in Sample Runner, from 18:00 on `day` in December.
        static func run(_ day: Int = 14, id: String = ran, minutes: Int64 = 40, _ change: (inout HealthWorkout) -> Void = { _ in }) throws
            -> HealthWorkout
        {
            let start = try Today.decemberAt(day, 18)
            var workout = HealthWorkout(
                id: id.lowercased(), type: "running", fromMillis: start, toMillis: start + minutes * minute, pauses: [], averageHeartRate: 150,
                meters: 7200, source: "com.example.samplerunner", app: "Sample Runner")
            change(&workout)
            return workout
        }

        static func workouts(_ app: LiftApp) throws -> [ActivityLog] { try app.database.all(ActivityRecord.self).map(\.log) }

        // MARK: How things stand

        @Test func nothingIsReadBeforeALook() throws {
            let phone = try Self.setUp()
            let revision = try phone.app.statusRevision()
            #expect(try phone.today().steps == nil && phone.today().stepsWaiting == nil, "nobody knows yet")
            var reading = Self.nothing(1)
            reading.weight = HealthSample(atMillis: Self.now, value: 81)
            #expect(try phone.take(reading).revision == revision, "nothing was asked for")
            #expect(phone.values == HealthValues())
        }

        @Test func aLookSaysHowThingsStand() throws {
            let phone = try Self.setUp()
            #expect(try phone.ask(availability: nil, granted: nil).link == nil, "it couldn't be told, and never has been")
            #expect(try phone.ask(availability: "unavailable", granted: nil).link?.state == "unavailable")
            #expect(try phone.ask(availability: "missing", granted: nil).link?.state == "missing")
            var answer = try phone.ask(granted: [])
            #expect(answer.link == HealthLinkView(state: "notAsked", saves: true, notAllowed: []) && answer.read == nil)
            // The sheet came up and nothing was allowed on it.
            answer = try phone.ask("asked", force: true, granted: [])
            #expect(answer.link?.state == "refused" && answer.read == nil)
            #expect(try phone.ask(granted: []).link?.state == "refused", "it's kept that it was asked")
            answer = try phone.ask(granted: [.weight, .sleep])
            #expect(answer.link?.state == "savingOff" && answer.link?.notAllowed.first == "bodyFat")
            #expect(try phone.ask().link == HealthLinkView(state: "connected", saves: true, notAllowed: []))
            // One that can't tell leaves it as it was, and asks for nothing.
            answer = try phone.ask(force: true, granted: nil)
            #expect(answer.link?.state == "connected" && answer.read == nil)
            #expect(try phone.ask(availability: nil, granted: nil).link?.state == "connected")
        }

        /// Allowed in Health Connect's own pages, and all of it taken back there.
        @Test func allTakenBackIsTurnedDown() throws {
            let phone = try Self.setUp()
            try phone.ask()
            #expect(try phone.ask(granted: []).link?.state == "refused")
        }

        @Test func theSwitchIsKept() throws {
            let phone = try Self.setUp()
            #expect(try phone.ask("saves", on: false).link?.saves == false)
            #expect(try phone.ask().link?.saves == false)
            // Kept by Kotlin, for the next launch.
            let next = Phone(try Today.setUp(), kept: phone.kept)
            #expect(try next.ask().link?.saves == false)
            #expect(try next.ask("saves", on: true).link?.saves == true)
        }

        /// Until it's been turned here, it's as the settings have it, which can be another phone's by a backup. The sample lifter's have it off.
        @Test func theSwitchStartsAsTheSettingsHaveIt() throws {
            let phone = Phone(try PlanScreenTests.seeded())
            #expect(try phone.ask().link?.saves == false)
            #expect(try phone.ask("saves", on: true).link?.saves == true && phone.ask().link?.saves == true)
        }

        /// Connecting is asking for it to work, so it turns saving on, as on iOS: the first time, and after a disconnect. Somebody who has turned it
        /// off since and then allows more kinds has it off.
        @Test func onlyConnectingTurnsSavingOn() throws {
            let phone = try Self.setUp()
            try phone.ask("saves", on: false, granted: [])
            #expect(try phone.ask("asked", granted: [.saveWorkouts]).link?.saves == true)
            try phone.ask("saves", on: false)
            #expect(try phone.ask("asked").link?.saves == false, "the sheet came up for more")
            try phone.ask("disconnect")
            #expect(try phone.ask("asked").link?.saves == true)
            // Allowed before the word of it came, by an app that was ended under the sheet. Its settings have the switch off.
            let next = Phone(try PlanScreenTests.seeded())
            #expect(try next.ask().link?.saves == false)
            #expect(try next.ask("asked").link?.saves == true)
        }

        /// The sheet has just gone, and nobody has looked at what was allowed on it.
        @Test func aConnectCountsBeforeALook() throws {
            let phone = try Self.setUp()
            try phone.ask("disconnect")
            let answer = try phone.ask("asked", availability: nil, granted: nil)
            #expect(answer.link == nil && answer.read == nil)
            try phone.ask("saves", on: false, availability: nil, granted: nil)
            #expect(try phone.ask(force: true).link == HealthLinkView(state: "connected", saves: false, notAllowed: []))
        }

        /// Reading what somebody had disconnected is worse than not reading what they hadn't.
        @Test func aChoiceThatCantBeReadIsADisconnect() throws {
            for kept in ["", "{", "[]", #"{"disconnected":"perhaps"}"#] {
                let phone = Phone(try Today.setUp(), kept: kept)
                let answer = try phone.ask(force: true)
                #expect(answer.link?.state == "disconnected" && answer.read == nil, "\(kept)")
                #expect(try phone.ask("asked").link?.state == "connected", "and connecting mends it")
            }
            // Written by a version that had less to keep.
            #expect(try Phone(try Today.setUp(), kept: "{}").ask().link?.state == "connected")
        }

        /// The look goes before the first page is drawn, and a reading asked for before the process ended can come to the next one.
        @Test func theFirstCallClosesAnOldSession() throws {
            try Self.expectClosesAnOldSession([
                ("a look", { _ = try Phone($0).ask(at: $1) }), ("a reading", { _ = try Phone($0).take(Self.nothing(1), at: $1) }),
            ])
        }

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let phone = try Self.setUp()
            let millis = Self.now
            func send(_ json: String) -> () throws -> Void {
                { _ = try phone.app.healthJSON(requestJSON: json, nowMillis: millis, zoneID: Today.oslo) }
            }
            func take(_ change: (inout HealthReading) -> Void) -> () throws -> Void {
                var reading = Self.nothing(1)
                change(&reading)
                let json = BridgeJSON.string(reading)
                return { _ = try phone.app.takeHealthJSON(readingJSON: json, nowMillis: millis, zoneID: Today.oslo) }
            }
            try Self.expectInvalid(
                phone.app,
                [
                    ("not JSON", send("{")), ("another kind of look", send(#"{"kind":"peek","force":false}"#)),
                    ("the switch, without which way", send(#"{"kind":"saves","force":false}"#)),
                    ("another availability", send(#"{"kind":"look","force":false,"availability":"perhaps"}"#)),
                    ("another kind", send(#"{"kind":"look","force":false,"granted":["bloodPressure"]}"#)),
                    ("another kind that failed", take { $0.failed = ["bloodPressure"] }),
                    ("another kind cut short", take { $0.wholeFromMillis = ["bloodPressure": 0] }),
                ])
        }

        // MARK: What's asked for

        @Test func aPlanAsksOnlyForWhatIsAllowed() throws {
            let whole = try #require(try Self.setUp().ask().read)
            #expect(whole.newest == ["weight", "bodyFat", "vo2Max", "restingHeartRate"] && whole.known.isEmpty)
            let zone = try #require(TimeZone(identifier: Today.oslo))
            // The first night of the forty-two is the one to 4 November. It starts at noon the day before, and a sleep across that noon sooner.
            let first = Today.december(16).adding(days: -42)
            #expect(first.iso == "2026-11-04")
            #expect(whole.sleepFromMillis == first.adding(days: -2).at(hour: 12, minute: 0, timeZone: zone).wholeMilliseconds)
            #expect(whole.daysFromMillis == first.date(timeZone: zone).wholeMilliseconds)
            // By the calendar: the clocks were put back in between.
            #expect(whole.workoutsFromMillis == Self.now - 60 * Self.day - Self.hour)
            #expect(whole.stepsFrom == "2026-10-21", "eight weeks: nobody has said since when")

            let some = try #require(try Self.setUp().ask(granted: [.weight, .steps, .saveWorkouts]).read)
            #expect(some == HealthPlan(ticket: 1, newest: ["weight"], stepsFrom: "2026-10-21", known: []))
            #expect(try #require(try Self.setUp().ask(granted: [.hrv]).read).daysFromMillis == whole.daysFromMillis)
            let resting = try #require(try Self.setUp().ask(granted: [.restingHeartRate]).read)
            #expect(resting.newest == ["restingHeartRate"] && resting.daysFromMillis == whole.daysFromMillis && resting.sleepFromMillis == nil)
            // Kinds that say nothing by themselves, or are only saved.
            #expect(try Self.setUp().ask(granted: [.heartRate, .distance, .saveWorkouts, .saveBodyFat]).read == nil)
        }

        @Test func twoLooksInTenMinutesGiveOnePlan() throws {
            let phone = try Self.setUp()
            #expect(try phone.ask().read?.ticket == 1)
            #expect(try phone.ask(at: Self.now + 10 * Self.minute - 1).read == nil)
            #expect(try phone.ask(at: Self.now + 10 * Self.minute).read?.ticket == 2)
        }

        @Test func aForcedLookAlwaysDoes() throws {
            let phone = try Self.setUp()
            #expect(try phone.ask().read?.ticket == 1)
            #expect(try phone.ask(force: true, at: Self.now + 1000).read?.ticket == 2)
            #expect(try phone.ask("asked", force: true, at: Self.now + 2000).read?.ticket == 3)
        }

        /// They've just been to allow it, and shouldn't have to wait ten minutes to see it.
        @Test func whatsNewlyAllowedIsReadAtOnce() throws {
            let phone = try Self.setUp()
            try phone.ask(granted: [.weight])
            #expect(try phone.ask(granted: [.weight], at: Self.now + 1000).read == nil)
            #expect(try phone.ask(granted: [.weight, .steps], at: Self.now + 2000).read?.stepsFrom != nil)
            #expect(try phone.ask(granted: [.weight, .steps, .saveWorkouts], at: Self.now + 3000).read == nil, "that's nothing to read")
            #expect(try phone.ask(granted: [.steps], at: Self.now + 4000).read == nil)
        }

        /// What it gave went with the permission, so there's nothing to show until it has been read again.
        @Test(arguments: [1, 9]) func whatsAllowedAgainIsReadAtOnce(_ minutes: Int64) throws {
            let phone = try Self.setUp()
            try phone.read { $0.steps = Self.steps(5_000, days: 30) }
            try phone.ask(granted: Kind.allCases.filter { $0 != .steps }, at: Self.now + 1000)
            #expect(try phone.values.steps.isEmpty && phone.today().stepsWaiting == "notAllowed")
            #expect(try phone.ask(at: Self.now + minutes * Self.minute).read?.stepsFrom != nil)
        }

        /// The usual count is the one from before the phase, so that has to be read too.
        @Test func stepsAreAskedForFromBeforeThePhase() throws {
            let phone = try Self.setUp()
            var settings = try SettingsScreenTests.stored(phone.app)
            (settings.selfReportedPhase, settings.selfReportedPhaseSince) = (.cutting, Today.december(16).adding(days: -60))
            try phone.app.save([settings])
            #expect(try phone.ask().read?.stepsFrom == Today.december(16).adding(days: -88).iso)
        }

        /// As on iOS: it waits until the clock has come round again, and a pull doesn't.
        @Test func aClockSetBackWaits() throws {
            let phone = try Self.setUp()
            try phone.ask()
            #expect(try phone.ask(at: Self.now - 2 * Self.hour).read == nil)
            #expect(try phone.ask(force: true, at: Self.now - 2 * Self.hour).read != nil)
            #expect(try phone.ask(at: Self.now - 2 * Self.hour + 10 * Self.minute).read != nil)
        }

        // MARK: What's taken of it

        @Test func aNightEndsOnItsDay() throws {
            let phone = try Self.setUp()
            try phone.read { $0.sleep = [try Self.night(15), try Self.night(16, hours: 6)] }
            #expect(phone.values.sleepHours == [Today.december(15): 8, Today.december(16): 6])
            let recovery = phone.values.recovery(through: Today.december(16))
            #expect(recovery.last?.day == Today.december(16) && recovery.last?.sleepHours == 6)
        }

        @Test func awakeAndInBedDontCount() throws {
            let phone = try Self.setUp()
            let start = try Today.decemberAt(16, 0)
            try phone.read { reading in
                let stages = ["light", "awake", "deep", "awake_in_bed", "rem", "out_of_bed", "sleeping", "something new"]
                reading.sleep = stages.enumerated().map { Self.sleep(start + Int64($0) * Self.hour, start + Int64($0 + 1) * Self.hour, $1) }
            }
            #expect(phone.values.sleepHours == [Today.december(16): 4])
        }

        /// Many watches write a night as one stretch. Taking it for no sleep would tell them they never do.
        @Test func aNightWithoutStagesCountsWhole() throws {
            let phone = try Self.setUp()
            let end = try Today.decemberAt(16, 7)
            try phone.read { $0.sleep = [Self.sleep(end - 7 * Self.hour, end, "whole")] }
            #expect(phone.values.sleepHours == [Today.december(16): 7])
        }

        @Test func twoSourcesOfOneNightCountOnce() throws {
            let phone = try Self.setUp()
            let end = try Today.decemberAt(16, 7)
            try phone.read { $0.sleep = [Self.sleep(end - 8 * Self.hour, end, "whole"), Self.sleep(end - 7 * Self.hour, end + Self.hour, "deep")] }
            #expect(phone.values.sleepHours == [Today.december(16): 9])
        }

        @Test func aNightThatEndsBeforeItStartsIsLeftOut() throws {
            let phone = try Self.setUp()
            let end = try Today.decemberAt(15, 7)
            try phone.read { $0.sleep = [Self.sleep(end, end - Self.hour), Self.sleep(end, end), try Self.night(16)] }
            #expect(phone.values.sleepHours == [Today.december(16): 8])
        }

        @Test func aDaysAverageAndTheNewest() throws {
            let phone = try Self.setUp()
            let morning = try Today.decemberAt(16, 8)
            try phone.read { reading in
                reading.hrv = [HealthSample(atMillis: morning, value: 60), HealthSample(atMillis: morning + Self.hour, value: 70)]
                reading.restingDays = [
                    HealthSample(atMillis: morning, value: 52), HealthSample(atMillis: morning - Self.day, value: 54),
                    HealthSample(atMillis: morning - 2 * Self.day, value: 4_000),
                ]
                reading.restingHeartRate = HealthSample(atMillis: morning, value: 52)
                reading.vo2Max = HealthSample(atMillis: morning, value: 47.5)
                reading.weight = HealthSample(atMillis: morning, value: 81.5)
                reading.bodyFat = HealthSample(atMillis: morning, value: 17)
            }
            #expect(phone.values.hrv == [Today.december(16): 65])
            #expect(phone.values.restingDays == [Today.december(16): 52, Today.december(15): 54])
            let analysis = try #require(phone.app.read?.analysis)
            #expect(analysis.strength.bodyweightKg == 81.5, "the newest body weight there is, and not the one from setting up")
            let endurance = try ProgressScreenTests.endurance(phone.app)
            #expect(endurance.vo2Max == 47.5 && endurance.restingHeartRate == 52)
        }

        /// The 80 kg typed in setup, today, counts for more than one from yesterday, and for less than one from today.
        @Test func theLaterWeightCounts() throws {
            let phone = try Self.setUp()
            for (day, counted) in [(15, 80.0), (16, 81)] {
                try phone.read { $0.weight = HealthSample(atMillis: try Today.decemberAt(day, 8), value: 81) }
                #expect(phone.app.read?.analysis?.strength.bodyweightKg == counted, "Health Connect's of the \(day)th")
            }
        }

        /// The zones a session's heart rates are told by go by the resting rate, as on iOS.
        @Test func theZonesGoByTheRestingRate() throws {
            let phone = try Self.setUp()
            let moment = try LiftApp.Moment(nowMillis: Self.now, zoneID: Today.oslo)
            let before = phone.app.zones(try phone.app.current(moment), moment)
            try phone.read { $0.restingHeartRate = HealthSample(atMillis: Self.now, value: 48) }
            let after = phone.app.zones(try phone.app.current(moment), moment)
            #expect(before != after && after == .estimated(age: 36, resting: 48))
        }

        @Test func aBodyFatCountsForTwoWeeks() throws {
            let phone = try Self.setUp()
            try phone.read { $0.bodyFat = HealthSample(atMillis: Self.now - Self.day, value: 17) }
            func counted(_ millis: Int64) throws -> Double? {
                let moment = try LiftApp.Moment(nowMillis: millis, zoneID: Today.oslo)
                let state = try phone.app.current(moment)
                return phone.app.liftState(state, profile: try #require(state.profile), moment).bodyFatPercent
            }
            #expect(try counted(Self.now) == 17 && counted(Self.now + 12 * Self.day) == 17)
            #expect(try counted(Self.now + 13 * Self.day) == nil)
        }

        @Test func anAbsurdWeightIsLeftOut() throws {
            let phone = try Self.setUp()
            try phone.read { $0.weight = HealthSample(atMillis: Self.now - Self.day, value: 81) }
            for absurd in [7_000, 0, -80, 1e300] {
                try phone.read { reading in
                    reading.weight = HealthSample(atMillis: Self.now, value: absurd)
                    reading.bodyFat = HealthSample(atMillis: Self.now, value: absurd)
                    reading.restingHeartRate = HealthSample(atMillis: Self.now, value: absurd == 0 ? -1 : absurd)
                }
                #expect(phone.values.weight?.value == 81 && phone.values.bodyFat == nil && phone.values.restingHeartRate == nil, "\(absurd)")
            }
            // One that's gone from Health Connect is gone.
            try phone.read { _ in }
            #expect(phone.values.weight == nil)
        }

        @Test func stepsGiveAnAim() throws {
            let phone = try Self.setUp()
            let before = try phone.read { _ in }.revision
            #expect(try phone.today().steps == nil && phone.today().stepsWaiting == "week")
            let after = try phone.read { $0.steps = Self.steps(6_040, days: 30) }.revision
            let screen = try phone.today()
            let steps = try #require(screen.steps)
            let aim = try #require(phone.app.read?.analysis?.steps)
            #expect(screen.stepsWaiting == nil && after > before)
            #expect(steps.today == 6_040 && steps.aim == aim.aim && steps.target == aim.target && steps.reason == aim.reason)
            #expect(steps.week.count == 7 && steps.week.allSatisfy { $0.count == 6_040 } && steps.week.last?.day == "2026-12-15")
            #expect(steps.recent == 6_000, "to the hundred")
        }

        /// A day's steps that can't be don't stop the days that can.
        @Test func stepsPastBeliefAreHeld() throws {
            let phone = try Self.setUp()
            try phone.read { reading in
                reading.steps = [
                    HealthSteps(day: "2026-12-14", count: .max), HealthSteps(day: "2026-12-15", count: -5), HealthSteps(day: "the 16th", count: 9),
                ]
            }
            #expect(phone.values.steps == [Today.december(14): 1_000_000, Today.december(15): 0])
        }

        @Test func whatTheStepsWaitFor() throws {
            let phone = try Self.setUp()
            func waiting() throws -> String? { try phone.today().stepsWaiting }
            try phone.ask(granted: [])
            #expect(try waiting() == "connect")
            try phone.ask("asked", granted: [])
            #expect(try waiting() == "notAllowed")
            try phone.ask(granted: [.weight])
            #expect(try waiting() == "notAllowed")
            try phone.ask(granted: [.weight, .steps])
            #expect(try waiting() == nil, "they're being read")
            try phone.read(granted: [.weight, .steps]) { $0.failed = ["steps"] }
            #expect(try waiting() == nil, "and couldn't be")
            try phone.read(granted: [.weight, .steps]) { $0.steps = Self.steps(5_000, days: 2) }
            #expect(try waiting() == "week")
            try phone.ask("disconnect")
            #expect(try waiting() == "connect")
            for (availability, granted) in [("missing", nil), ("unavailable", [Kind]?.none)] {
                try phone.ask("asked", availability: availability, granted: granted)
                #expect(try waiting() == nil, "\(availability)")
            }
        }

        /// A page of the steps that has neither them nor a reason waits only while there may be either.
        @Test func whetherTheStepsMayStillCome() throws {
            let phone = try Self.setUp()
            func pending() throws -> Bool { try phone.today().stepsPending }
            #expect(try pending(), "nobody has looked")
            try phone.ask()
            #expect(try pending(), "they're being read")
            let before = try phone.ask().status.revision
            // It couldn't be read, and that's news too: the page has to hear that nothing comes.
            #expect(try phone.read { $0.failed = ["steps"] }.revision > before)
            #expect(try !pending() && phone.today().stepsWaiting == nil)
            try phone.read { $0.steps = Self.steps(5_000, days: 30) }
            #expect(try !pending() && phone.today().steps != nil)
            for (availability, granted) in [("missing", nil), ("unavailable", [Kind]?.none)] {
                try phone.ask(availability: availability, granted: granted)
                #expect(try !pending() && phone.today().steps == nil && phone.today().stepsWaiting == nil, "\(availability)")
            }
            // Where there's a reason nothing is waited for, whether it's read again or not.
            try phone.ask("asked", granted: [.weight])
            #expect(try !pending())
            let other = try Self.setUp()
            try other.ask(availability: nil, granted: nil)
            #expect(try !other.today().stepsPending, "Health Connect didn't answer")
        }

        /// Nothing has been read, and what Today says of the steps is another thing all the same: it has to be asked for again.
        @Test func anotherWaitMovesTheRevision() throws {
            let phone = try Self.setUp()
            let first = try phone.ask(granted: []).status.revision
            #expect(try phone.ask(granted: []).status.revision == first)
            #expect(try phone.ask("asked", granted: []).status.revision > first, "not to connect, but to allow them")
        }

        /// The sample lifter sleeps eight hours a night, and then five and a half. A reading every morning: the budget says so from the fifth
        /// short night on, and with the heart telling the same it gives them less to do.
        @Test func aWeekOfShortNightsReachesTheBudget() throws {
            let phone = Phone(try PlanScreenTests.seeded())
            func fatigue(after short: Int, tired: Bool = false) throws -> FatigueAssessment {
                let millis = Self.now + Int64(short) * Self.day
                try phone.read(at: millis) { reading in
                    for back in 0..<42 {
                        let end = try Today.decemberAt(16, 7) + Int64(short - back) * Self.day
                        reading.sleep.append(Self.sleep(end - (back < short ? 330 : 480) * Self.minute, end))
                        reading.hrv.append(HealthSample(atMillis: end, value: tired && back < short ? 45 : 60))
                        reading.restingDays.append(HealthSample(atMillis: end, value: tired && back < short ? 58 : 52))
                    }
                }
                return try #require(phone.app.read?.analysis).fatigue
            }
            let rested = try fatigue(after: 0)
            #expect(!rested.signals.contains { $0.contains("Sleep") })
            for short in 1...7 {
                let signals = try fatigue(after: short).signals.filter { $0.contains("Sleep") }
                #expect(signals.isEmpty == (short < 5), "after \(short)")
            }
            let worn = try fatigue(after: 7, tired: true)
            #expect(worn.signals.contains("Sleep has averaged 5.5 hours this week.") && worn.signals.contains("HRV is below your usual."))
            #expect(worn.signals.contains("Resting heart rate is up.") && worn.status >= .strained && worn.budgetFactor < rested.budgetFactor)
        }

        // MARK: What's no news

        @Test func aFailedKindKeepsWhatWasKnown() throws {
            let phone = try Self.setUp()
            try phone.read { reading in
                reading.weight = HealthSample(atMillis: Self.now, value: 81)
                reading.sleep = [try Self.night(15)]
                reading.steps = Self.steps(5_000, days: 10)
            }
            let known = phone.values
            // Failed and cut short at once, as a reading that broke off in the middle can be.
            try phone.read { reading in
                reading.failed = ["weight", "sleep", "steps"]
                reading.wholeFromMillis = ["sleep": Self.now - 3 * Self.day]
                reading.sleep = [try Self.night(16)]
            }
            #expect(phone.values == known)
        }

        /// Three weeks known, and a reading that has nine days of them: older nights stand, and of the nine days it has the last word.
        @Test func aReadingCutShortKeepsWhatCameBefore() throws {
            let phone = try Self.setUp()
            try phone.read { reading in
                reading.sleep = try (1...15).map { try Self.night($0) }
                reading.steps = Self.steps(5_000, days: 21)
                reading.weight = HealthSample(atMillis: Self.now - 20 * Self.day, value: 80)
            }
            let cut = try Today.decemberAt(7, 22, 50)
            try phone.read { reading in
                reading.wholeFromMillis = ["sleep": cut, "steps": cut, "weight": cut]
                // The night to the 8th began ten minutes before, so all that came of it is from after a waking at 5. The 12th's is gone.
                reading.sleep = [Self.sleep(try Today.decemberAt(8, 5), try Today.decemberAt(8, 7))]
                reading.sleep += try [9, 10, 11, 13, 14, 15].map { try Self.night($0, hours: 6) }
                reading.steps = Self.steps(6_000, days: 9)
            }
            let nights = phone.values.sleepHours
            #expect((1...9).allSatisfy { nights[Today.december($0)] == 8 }, "and the 9th's, which a sleep across noon could be missing from")
            #expect([10, 11, 13, 14, 15].allSatisfy { nights[Today.december($0)] == 6 } && nights[Today.december(12)] == nil)
            let steps = phone.values.steps
            #expect(steps[Today.december(7)] == 5_000 && steps[Today.december(8)] == 6_000 && steps[Today.december(1)] == 5_000)
            #expect(phone.values.weight?.value == 80, "it's from before what was read")
        }

        /// The same of what's an average of the day: the day it was cut short in is only half there.
        @Test func aHeartCutShortKeepsTheDaysBefore() throws {
            let phone = try Self.setUp()
            func mornings(_ days: some Sequence<Int>, _ value: Double) throws -> [HealthSample] {
                try days.map { HealthSample(atMillis: try Today.decemberAt($0, 8), value: value) }
            }
            try phone.read { reading in
                reading.hrv = try mornings(1...16, 60)
                reading.restingDays = try mornings(1...16, 52)
            }
            let cut = try Today.decemberAt(7, 7)
            try phone.read { reading in
                reading.wholeFromMillis = ["hrv": cut, "restingHeartRate": cut]
                reading.hrv = try mornings([7, 8, 9, 11], 45)
                reading.restingDays = try mornings([7, 8, 9, 11], 58)
            }
            for (values, was, now) in [(phone.values.hrv, 60.0, 45.0), (phone.values.restingDays, 52, 58)] {
                #expect((1...7).allSatisfy { values[Today.december($0)] == was })
                #expect([8, 9, 11].allSatisfy { values[Today.december($0)] == now } && values.count == 10)
            }
        }

        @Test func aKindTakenBackIsDropped() throws {
            let phone = try Self.setUp()
            try phone.read { reading in
                reading.weight = HealthSample(atMillis: Self.now, value: 81)
                reading.vo2Max = HealthSample(atMillis: Self.now, value: 47)
                reading.steps = Self.steps(5_000, days: 30)
            }
            let before = try phone.ask().status.revision
            let answer = try phone.ask(granted: [.weight, .sleep])
            #expect(phone.values.weight != nil && phone.values.vo2Max == nil && phone.values.steps.isEmpty)
            #expect(answer.status.revision > before)
            #expect(try phone.today().steps == nil)
        }

        @Test func eachKindGoesWithItsPermission() throws {
            let phone = try Self.setUp()
            let gone: [(Kind, (inout HealthValues) -> Void)] = [
                (.weight, { $0.weight = nil }), (.bodyFat, { $0.bodyFat = nil }), (.vo2Max, { $0.vo2Max = nil }),
                (.sleep, { $0.sleepHours = [:] }), (.hrv, { $0.hrv = [:] }), (.steps, { $0.steps = [:] }),
                (.restingHeartRate, { ($0.restingHeartRate, $0.restingDays) = (nil, [:]) }),
            ]
            for (kind, drop) in gone {
                try phone.read { reading in
                    try Self.everything(&reading)
                    reading.hrv = [HealthSample(atMillis: Self.now, value: 60)]
                    reading.restingDays = [HealthSample(atMillis: Self.now, value: 52)]
                }
                var left = phone.values
                drop(&left)
                #expect(left != phone.values, "there was none of \(kind) to go")
                try phone.ask(granted: Kind.allCases.filter { $0 != kind })
                #expect(phone.values == left, "\(kind)")
            }
        }

        /// Allowed when it was asked for, and taken back while it was read.
        @Test func aKindTakenBackMeanwhileIsntTaken() throws {
            let phone = try Self.setUp()
            let plan = try #require(try phone.ask().read)
            try phone.ask(granted: [.sleep], at: Self.now + 1000)
            var reading = Self.nothing(plan.ticket)
            reading.weight = HealthSample(atMillis: Self.now, value: 81)
            reading.sleep = [try Self.night(16)]
            try phone.take(reading, at: Self.now + 2000)
            #expect(phone.values.weight == nil && phone.values.sleepHours.count == 1)
        }

        @Test func anOldTicketIsDropped() throws {
            let phone = try Self.setUp()
            let first = try #require(try phone.ask().read)
            let second = try #require(try phone.ask(force: true).read)
            func weight(_ ticket: Int, _ kg: Double) throws {
                var reading = Self.nothing(ticket)
                reading.weight = HealthSample(atMillis: Self.now, value: kg)
                try phone.take(reading)
            }
            try weight(first.ticket, 70)
            #expect(phone.values.weight == nil)
            try weight(second.ticket, 80)
            #expect(phone.values.weight?.value == 80)
            // Handed over twice, as a call that was cut off and tried again is.
            try weight(second.ticket, 90)
            #expect(phone.values.weight?.value == 80)
        }

        @Test func nothingNewMovesNoRevision() throws {
            let phone = try Self.setUp()
            func read(at millis: Int64) throws -> Int {
                try phone.read(at: millis) { reading in
                    reading.weight = HealthSample(atMillis: Self.now, value: 81)
                    reading.sleep = [try Self.night(16)]
                    reading.steps = Self.steps(5_000, days: 30)
                    reading.workouts = [try Self.run()]
                }.revision
            }
            let first = try read(at: Self.now)
            #expect(try read(at: Self.now + Self.minute) == first)
            #expect(try phone.ask(at: Self.now + 20 * Self.minute).status.revision == first)
        }

        // MARK: Workouts

        @Test func aWorkoutIsImportedOnce() throws {
            let phone = try Self.setUp()
            let status = try phone.read { $0.workouts = [try Self.run()] }
            let log = try #require(try Self.workouts(phone.app).first)
            let start = Self.date(try Today.decemberAt(14, 18))
            #expect(log.type == .running && log.start == start && log.minutes == 40 && log.distanceMeters == 7200 && log.averageHeartRate == 150)
            #expect(log.source == .health(try #require(UUID(uuidString: Self.ran)), sourceName: "Sample Runner"))
            #expect(try phone.app.database.all(ActivityRecord.self).first?.updatedAt == start, "stamped with when it was")
            // Said to be known, as Health Connect writes ids, and once is enough whether it comes again or not.
            let plan = try #require(try phone.ask(force: true).read)
            #expect(plan.known == [Self.ran.lowercased()])
            var again = Self.nothing(plan.ticket)
            again.workouts = [try Self.run { $0.averageHeartRate = nil }]
            #expect(try phone.take(again).revision == status.revision)
            #expect(try Self.workouts(phone.app) == [log])
            #expect(try HistoryScreenTests.history(phone.app).months.flatMap(\.rows).map(\.source) == ["Sample Runner"])
        }

        @Test func aDeletedImportStaysDeleted() throws {
            try DataTests.inAFolder { folder in
                func open() throws -> LiftApp { try LiftApp(path: folder.appending(path: "lift.sqlite").path, inMemory: false) }
                let phone = Phone(try open())
                _ = try LiftAppTests.finish(phone.app, Today.answers, nowMillis: Self.now)
                try phone.read { $0.workouts = [try Self.run()] }
                let id = try #require(UUID(uuidString: Self.ran))
                #expect(try Records.ask(phone.app, "delete", "activity", id, at: Self.now + 1000).done)
                for _ in 0..<2 {
                    let plan = try #require(try phone.ask(force: true, at: Self.now + 2000).read)
                    #expect(plan.known == [Self.ran.lowercased()])
                    var reading = Self.nothing(plan.ticket)
                    reading.workouts = [try Self.run()]
                    try phone.take(reading, at: Self.now + 3000)
                    #expect(try Self.workouts(phone.app).isEmpty)
                    // And in the next process.
                    phone.app = try open()
                }
            }
        }

        @Test func itsOwnSessionsArentImported() throws {
            let phone = try Self.setUp()
            let own = ["dev.svindland.stadig.lift", "dev.svindland.stadig.lift.debug"]
            let ids = own.map { _ in UUID().uuidString.lowercased() }
            try phone.read { $0.workouts = try zip(own, ids).map { source, id in try Self.run(id: id) { $0.source = source } } }
            #expect(try Self.workouts(phone.app).isEmpty)
            // They'd take up the hundred it looks into, if they weren't said to be known.
            #expect(try phone.ask(force: true).read?.known == ids.sorted())
        }

        @Test func pausesDontCount() throws {
            func minutes(_ pauses: [(Int64, Int64)]) throws -> Int? {
                let phone = try Self.setUp()
                try phone.read { reading in
                    reading.workouts = [
                        try Self.run { run in
                            let start = run.fromMillis
                            run.pauses = pauses.map { HealthSpan(fromMillis: start + $0 * Self.minute, toMillis: start + $1 * Self.minute) }
                        }
                    ]
                }
                return try Self.workouts(phone.app).first?.minutes
            }
            #expect(try minutes([(10, 20)]) == 30)
            #expect(try minutes([(10, 20), (15, 25)]) == 25, "two that overlap")
            #expect(try minutes([(-30, 5), (35, 90)]) == 30, "past either end")
            #expect(try minutes([(20, 10), (5, 5)]) == 40, "no pause at all")
            #expect(try minutes([(0, 40)]) == 1, "it was something")
        }

        @Test func aWorkoutThatCantBeIsLeftOut() throws {
            let phone = try Self.setUp()
            let ids = (0..<2).map { _ in UUID().uuidString.lowercased() }
            try phone.read { reading in
                reading.workouts = [
                    try Self.run(id: ids[0]) { $0.toMillis = $0.fromMillis }, try Self.run(id: ids[1]) { $0.toMillis = $0.fromMillis - 1 },
                    try Self.run { $0.id = "not an id" }, try Self.run(12) { $0.toMillis = Int64.max / 1000 },
                ]
            }
            let logs = try Self.workouts(phone.app)
            #expect(logs.count == 1 && logs.first?.minutes == 1_000_000)
            #expect(try phone.ask(force: true).read?.known == (ids + ["not an id", Self.ran.lowercased()]).sorted())
        }

        @Test func intensityNeedsAHeartRateAndABirthYear() throws {
            func intensity(_ rate: Double?, _ type: String = "running", birthYear: Int? = 1990) throws -> Int? {
                let phone = try Self.setUp(Self.with(Today.answers) { $0.birthYear = birthYear })
                try phone.read { $0.workouts = [try Self.run { ($0.averageHeartRate, $0.type) = (rate, type) }] }
                return try #require(try Self.workouts(phone.app).first).intensity
            }
            let usual = ActivityLog(type: .running, start: Self.date(Self.now), minutes: 40).intensity
            #expect(try intensity(nil) == usual && intensity(150, birthYear: nil) == usual)
            #expect(try intensity(9_000) == usual, "nobody's heart beats that")
            let gentle = try #require(try intensity(100))
            let hard = try #require(try intensity(180))
            #expect(gentle < hard && hard == HealthMath.intensity(averageHeartRate: 180, maxHeartRate: HealthMath.maxHeartRate(age: 36)))
            // A type this app has no name for is still a workout.
            #expect(try intensity(nil, "something new") == ActivityLog(type: .other, start: Self.date(Self.now), minutes: 40).intensity)
        }

        /// The store is full, say: what else came is here, the workout isn't lost, and the next reading brings it.
        @Test func workoutsThatCantBeSavedComeAgain() throws {
            let phone = try Self.setUp()
            let connection = phone.app.database.connection
            try connection.exec(
                "CREATE TRIGGER stop BEFORE INSERT ON record WHEN new.kind = 'activity' BEGIN SELECT RAISE(ABORT, 'stopped'); END")
            DataTests.expectStorage {
                try phone.read { reading in
                    reading.weight = HealthSample(atMillis: Self.now, value: 81)
                    reading.workouts = [try Self.run()]
                }
            }
            #expect(phone.values.weight?.value == 81)
            try connection.exec("DROP TRIGGER stop")
            #expect(try phone.ask(force: true).read?.known.isEmpty == true)
            try phone.read { $0.workouts = [try Self.run()] }
            #expect(try Self.workouts(phone.app).count == 1)
        }

        /// Read on setup's last pages, before there's anybody to have a birth year.
        @Test func whatCameDuringSetupIsTakenAtItsEnd() throws {
            let phone = Phone(try LiftApp(path: "", inMemory: true))
            #expect(try phone.ask().read?.stepsFrom == "2026-10-21")
            try phone.read { reading in
                reading.workouts = [try Self.run { $0.averageHeartRate = 180 }]
                reading.steps = Self.steps(5_000, days: 30)
            }
            #expect(try Self.workouts(phone.app).isEmpty)
            // Read again meanwhile, and there was another.
            let other = UUID().uuidString
            try phone.read(at: Self.now + 1000) { reading in
                reading.workouts = [try Self.run { $0.averageHeartRate = 180 }, try Self.run(13, id: other)]
                reading.steps = Self.steps(5_000, days: 30)
            }
            _ = try LiftAppTests.finish(phone.app, Today.answers, nowMillis: Self.now + 2000)
            let logs = try Self.workouts(phone.app)
            let hard = HealthMath.intensity(averageHeartRate: 180, maxHeartRate: HealthMath.maxHeartRate(age: 36))
            #expect(logs.count == 2 && logs.contains { $0.id.uuidString == Self.ran && $0.intensity == hard })
            #expect(phone.app.read?.analysis?.steps != nil)
            #expect(phone.app.health.held.isEmpty)
        }

        @Test func aDisconnectDuringSetupTakesNothing() throws {
            let phone = Phone(try LiftApp(path: "", inMemory: true))
            try phone.read { $0.workouts = [try Self.run()] }
            try phone.ask(granted: [.steps])
            _ = try LiftAppTests.finish(phone.app, Today.answers, nowMillis: Self.now)
            #expect(try Self.workouts(phone.app).isEmpty, "they aren't in the log yet, and may no longer be read")
        }

        /// A backup restored on the welcome is somebody with a log of their own.
        @Test func aRestoreDuringSetupTakesNothing() throws {
            let phone = Phone(try LiftApp(path: "", inMemory: true))
            try phone.read(at: DataTests.october) { $0.workouts = [try Self.run()] }
            #expect(phone.app.health.held.count == 1)
            try DataTests.restore(phone.app)
            #expect(phone.app.health.held.isEmpty)
            _ = try phone.today(at: DataTests.october + 1000)
            #expect(try !Self.workouts(phone.app).contains { $0.id.uuidString == Self.ran })
        }

        // MARK: Letting go of it

        @Test func disconnectingDropsTheValuesAndKeepsTheWorkouts() throws {
            let phone = try Self.setUp()
            try phone.read { reading in
                reading.weight = HealthSample(atMillis: Self.now, value: 81)
                reading.steps = Self.steps(5_000, days: 30)
                reading.workouts = [try Self.run()]
            }
            let before = try phone.ask().status.revision
            let answer = try phone.ask("disconnect", force: true)
            #expect(answer.link?.state == "disconnected" && answer.read == nil && answer.status.revision > before)
            #expect(phone.values == HealthValues())
            #expect(try phone.today().steps == nil && Self.workouts(phone.app).count == 1)
            #expect(try phone.ask(force: true).read == nil, "it's kept")
            // Connected again, it's read at once, though it's a minute since.
            #expect(try phone.ask("asked", at: Self.now + Self.minute).read != nil)
        }

        /// Connecting again with no answer from the phone: they aren't disconnected any more, and nobody knows more than that.
        @Test func connectingAgainWithoutAnAnswer() throws {
            let phone = try Self.setUp()
            try phone.ask("disconnect")
            #expect(try phone.ask("asked", availability: nil, granted: nil).link == nil)
            #expect(try phone.ask().link?.state == "connected")
        }

        @Test func disconnectedMeanwhile() throws {
            let phone = try Self.setUp()
            let plan = try #require(try phone.ask().read)
            try phone.ask("disconnect")
            var reading = Self.nothing(plan.ticket)
            reading.weight = HealthSample(atMillis: Self.now, value: 81)
            reading.workouts = [try Self.run()]
            try phone.take(reading)
            #expect(try phone.values == HealthValues() && Self.workouts(phone.app).isEmpty)
            // Nor once it's connected again: it was asked for before.
            try phone.ask("asked")
            try phone.take(reading)
            #expect(try phone.values == HealthValues() && Self.workouts(phone.app).isEmpty)
        }

        @Test func aRestoreForgetsHealth() throws {
            let phone = Phone(try LiftApp(path: "", inMemory: true))
            _ = try LiftAppTests.finish(phone.app, Today.answers, nowMillis: Today.monday)
            let october = DataTests.october
            try phone.read(at: october) { reading in
                reading.weight = HealthSample(atMillis: october, value: 81)
                reading.workouts = [try Self.run { ($0.fromMillis, $0.toMillis) = (october - Self.hour, october) }]
            }
            let plan = try #require(try phone.ask(force: true, at: october).read)
            try DataTests.restore(phone.app)
            #expect(phone.values == HealthValues())
            var reading = Self.nothing(plan.ticket)
            reading.weight = HealthSample(atMillis: october, value: 81)
            try phone.take(reading, at: october)
            #expect(phone.values == HealthValues(), "asked for before the backup went in")
            // The choice is this phone's and stays, and the next look reads again.
            let answer = try phone.ask(at: october + 1000)
            #expect(answer.link?.state == "connected" && answer.read != nil)
        }

        @Test func anEraseForgetsWhatWasRead() throws {
            let phone = try Self.setUp()
            try phone.read { reading in
                reading.weight = HealthSample(atMillis: Self.now, value: 81)
                reading.workouts = [try Self.run()]
            }
            #expect(try phone.values.weight?.value == 81 && !Self.workouts(phone.app).isEmpty)
            let plan = try #require(try phone.ask(force: true).read)
            _ = try phone.app.debugErase(nowMillis: Self.now, zoneID: Today.oslo)
            #expect(try phone.values == HealthValues() && Self.workouts(phone.app).isEmpty)
            var reading = Self.nothing(plan.ticket)
            reading.weight = HealthSample(atMillis: Self.now, value: 81)
            try phone.take(reading)
            #expect(phone.values == HealthValues(), "asked for before the erase")
        }

        @Test func sampleStepsStandInUntilThereAreSome() throws {
            let phone = Phone(try PlanScreenTests.seeded())
            #expect(try phone.today().steps != nil)
            try phone.read { $0.steps = Self.steps(3_000, days: 30) }
            #expect(try phone.today().steps?.today == 3_000)
        }

        // MARK: What Stadig Macro gets

        /// A phone that shares with Stadig Macro, with two sessions done or those in `sessions`, and what's in its files at the time.
        static func sharing(
            _ answers: OnboardingAnswers = Today.answers, sessions done: [SessionRecord]? = nil,
            _ body: (Phone, _ files: () -> [String: Data]) throws -> Void
        ) throws {
            let folder = try LiftAppSharedTests.Phone()
            defer { folder.remove() }
            let phone = Phone(try folder.setUp(answers))
            var sessions = [try Today.session(14, "Upper A"), try Today.session(15, "Lower A")]
            // With a sore knee as well, short nights are enough to be strained by.
            sessions[1].feedback = SessionFeedback(jointPain: [.knee])
            try phone.app.save(done ?? sessions)
            _ = try phone.today()
            try body(phone) { LiftAppSharedTests.bytes(folder) }
        }

        /// Steps far under the aim, short nights, a body weight and a climb from another app.
        static func everything(_ reading: inout HealthReading) throws {
            // Walking less for the last two weeks than before: behind the aim, so that Lift asks for a walk.
            reading.steps = steps(9_000, days: 56).enumerated().map { $0 < 14 ? HealthSteps(day: $1.day, count: 3_000) : $1 }
            reading.sleep = try (1...16).map { try night($0, hours: $0 > 9 ? 5 : 8) }
            reading.weight = HealthSample(atMillis: now, value: 95)
            reading.bodyFat = HealthSample(atMillis: now, value: 12)
            reading.vo2Max = HealthSample(atMillis: now, value: 47)
            reading.restingHeartRate = HealthSample(atMillis: now, value: 51)
            reading.workouts = [try run(13, minutes: 90) { $0.type = "rockClimbing" }]
        }

        /// What's in the files, by the file and the place in it.
        static func places(_ files: [String: Data]) throws -> [String: Data] {
            func json(_ value: Any) throws -> Data { try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed]) }
            var places: [String: Data] = [:]
            for (name, data) in files {
                let file = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any], "\(name)")
                // The life modes are a list, which is one place.
                let whole = try #require(file["payload"], "\(name)")
                let payload = whole as? [String: Any] ?? ["payload": whole]
                for (key, value) in file where key != "payload" { places["\(name) \(key)"] = try json(value) }
                for (key, value) in payload { places["\(name) \(key)"] = try json(value) }
            }
            return places
        }

        /// Each app is allowed its own kinds in Health Connect, so one doesn't hand the other what that one wasn't allowed. What Stadig Lift
        /// makes of them itself is its own: the scores. They move, and with them when their files were written. Nothing else does.
        @Test func nothingFromHealthConnectIsPublished() throws {
            try Self.sharing { phone, files in
                let (before, plain) = (try Self.places(files()), try #require(phone.app.read?.analysis))
                try phone.read(Self.everything)
                let (after, own) = (try Self.places(files()), try #require(phone.app.read?.analysis))
                // It's in the analysis, or this would hold of itself.
                #expect(own.steps?.onTrack == false && own.fatigue.status != plain.fatigue.status && own.strength.bodyweightKg != 80)
                #expect(before.keys.sorted() == after.keys.sorted() && before["apps/liftTrack/summary.json sessions"] != nil)
                #expect(
                    before.keys.filter { before[$0] != after[$0] }.sorted() == [
                        "apps/liftTrack/scores.json stats", "apps/liftTrack/scores.json writtenAt", "apps/liftTrack/summary.json stats",
                        "apps/liftTrack/summary.json writtenAt",
                    ])
                let words = files().values.map { String(decoding: $0, as: UTF8.self) }
                #expect(words.allSatisfy { !$0.contains("Sample Runner") && !$0.contains(Self.ran) && !$0.contains("climbing") })
            }
        }

        /// A save reads what Stadig Macro handed over first, and the records are analysed and published again for both. Its trip and its height
        /// go along then, and nothing from Health Connect does: but for the scores, the files are what they'd be of the same person without it.
        @Test func nothingFromHealthConnectGoesAlongWithASave() throws {
            let folder = try LiftAppSharedTests.Phone()
            defer { folder.remove() }
            let phone = Phone(try folder.setUp())
            var sessions = [try Today.session(14, "Upper A"), try Today.session(15, "Lower A")]
            sessions[1].feedback = SessionFeedback(jointPain: [.knee])
            try phone.app.save(sessions)
            try phone.read(Self.everything)
            let page = try ProfileEditTests.edit(phone.app, try ProfileEditTests.open(phone.app)) { $0.draft.experience = "experienced" }

            let later = Self.now + 2 * Self.minute
            var theirs = try #require(phone.app.read?.profile)
            (theirs.heightCm, theirs.updatedAt) = (171, Self.date(Self.now + Self.minute))
            try folder.write(theirs, .profile, at: Self.now + Self.minute)
            try folder.write([LiftAppSharedTests.trip()], .lifeModes, at: Self.now + Self.minute)
            #expect(try folder.take(into: phone.app, at: later) == 2)
            #expect(try ProfileEditTests.edit(phone.app, page, save: true, at: later).done != nil)
            _ = try folder.status(phone.app, at: later)
            #expect(phone.app.read?.lifeModes.count == 1)
            #expect(folder.files.read(.profile)?.heightCm == 171 && folder.files.read(.profile)?.experience == .experienced)
            #expect(phone.values.weight?.value == 95 && phone.app.read?.analysis?.steps?.onTrack == false)
            let with = try Self.places(LiftAppSharedTests.bytes(folder))

            phone.app.health.forget()
            let moment = try LiftApp.Moment(nowMillis: later, zoneID: Today.oslo)
            try phone.app.analyseAgain(moment)
            #expect(phone.app.read?.analysis?.strength.bodyweightKg != 95)
            let without = try Self.places(LiftAppSharedTests.bytes(folder))
            #expect(with.keys.sorted() == without.keys.sorted())
            #expect(
                with.keys.filter { with[$0] != without[$0] }.sorted() == [
                    "apps/liftTrack/scores.json stats", "apps/liftTrack/scores.json writtenAt", "apps/liftTrack/summary.json stats",
                    "apps/liftTrack/summary.json writtenAt",
                ])
        }

        /// Nor is one that's the only one they allow. Each of these would move something in the summary but for the scores.
        @Test(arguments: [Kind.workouts, .sleep, .steps, .weight]) func noKindIsPublishedByItself(_ kind: Kind) throws {
            try Self.sharing { phone, files in
                let before = try Self.places(files())
                try phone.read(granted: [kind], Self.everything)
                let moment = try LiftApp.Moment(nowMillis: Self.now, zoneID: Today.oslo)
                let state = try phone.app.current(moment)
                let input = phone.app.liftState(state, profile: try #require(state.profile), moment)
                var whole = Analyst.summary(input, try #require(state.analysis))
                let own = LiftApp.withoutHealth(whole, of: input, sessions: input.sessions)
                whole.stats = own.stats
                #expect(whole != own, "there's nothing to leave out")
                let after = try Self.places(files())
                let moved = Set(before.keys.filter { before[$0] != after[$0] })
                #expect(
                    moved.isSubset(of: [
                        "apps/liftTrack/scores.json stats", "apps/liftTrack/scores.json writtenAt", "apps/liftTrack/summary.json stats",
                        "apps/liftTrack/summary.json writtenAt",
                    ]), "\(moved)")
            }
        }

        /// Where no score moves, not even the time of a file says that something was read.
        @Test func aReadingThatMovesNoScoreWritesNoFile() throws {
            try Self.sharing { phone, files in
                let (before, plain) = (files(), try #require(phone.app.read?.analysis))
                try phone.read(at: Self.now + Self.hour) { reading in
                    try Self.everything(&reading)
                    (reading.weight, reading.bodyFat, reading.vo2Max, reading.restingHeartRate) = (nil, nil, nil, nil)
                    reading.workouts = [try Self.run(13, minutes: 60) { $0.type = "yoga" }]
                }
                let own = try #require(phone.app.read?.analysis)
                #expect(own.steps?.onTrack == false && own.fatigue != plain.fatigue && phone.app.read?.activities.count == 1)
                #expect(files() == before)
            }
        }

        /// The scores do cross, and people are told which of them have something of Health Connect's in them: on the app's page of reasons
        /// (`health_shares`) and in what Google Play is told. These are the ones that move, and no other does for any kind.
        @Test(arguments: [
            (Kind.weight, [StatKind.strength]), (.vo2Max, [.endurance]), (.restingHeartRate, [.endurance]), (.workouts, [.endurance, .discipline]),
            (.bodyFat, []), (.sleep, []), (.hrv, []), (.steps, []),
        ]) func theScoresWithSomethingOfItInThem(_ kind: Kind, _ scores: [StatKind]) throws {
            var answers = Today.answers
            // A class on Tuesday evenings, which the other app's run was; and fewer sessions than there should be by now.
            answers.recurring = [
                RecurringAnswer(id: Today.bjjID, activity: "running", weekdays: [2], minutes: 40, intensity: 7, timeOfDay: "evening")
            ]
            try Self.sharing(answers, sessions: [try Today.session(14, "Upper A")]) { phone, files in
                var settings = try #require(phone.app.database.all(LiftSettings.self).first)
                settings.assessmentStart = Today.december(7)
                settings.updatedAt = Date(millis: Self.now)
                try phone.app.save([settings])
                try phone.app.save([
                    MeasurementRecord(BodyMeasurements(day: Today.december(14), shouldersCm: 120, waistCm: 84), updatedAt: Date(millis: Self.now))
                ])
                _ = try phone.today()
                func published() throws -> [StatKind: Double] {
                    let file = try #require(files()["apps/liftTrack/summary.json"])
                    let payload = try JSONSerialization.jsonObject(with: file) as? [String: Any]
                    let stats = try #require((payload?["payload"] as? [String: Any])?["stats"] as? [[String: Any]])
                    return Dictionary(
                        uniqueKeysWithValues: stats.compactMap { one in
                            StatKind(rawValue: one["stat"] as? String ?? "").flatMap { stat in (one["score"] as? Double).map { (stat, $0) } }
                        })
                }
                let before = try published()
                #expect(before.keys.contains(.physique) && Set(before.keys).isSuperset(of: scores), "\(before.keys)")
                try phone.read(granted: [kind]) { reading in
                    try Self.everything(&reading)
                    reading.hrv = (1...16).map { HealthSample(atMillis: Self.now - Int64($0) * Self.day, value: $0 < 5 ? 20 : 60) }
                    reading.workouts = [try Self.run(15)]
                }
                let after = try published()
                #expect(Set(before.keys.filter { before[$0] != after[$0] }) == Set(scores) && before.count == after.count, "\(before) \(after)")
            }
        }

        // MARK: The body weight a set was logged with

        /// Pull-ups with ten kilograms, at the body weight there was then.
        static func pullUps(_ day: Int, at bodyweight: Double) throws -> SessionRecord {
            var session = try Today.session(day, "Upper A")
            session.exercises[0].exerciseID = "pull-up"
            session.exercises[0].sets[0].exerciseID = "pull-up"
            (session.exercises[0].sets[0].loadKg, session.exercises[0].sets[0].bodyweightKg) = (10, bodyweight)
            return session
        }

        static func weighed(_ day: Int, _ kg: Double) -> MeasurementRecord {
            MeasurementRecord(BodyMeasurements(day: Today.december(day), weightKg: kg), updatedAt: Date(millis: now))
        }

        /// What the summary has that a body weight can be in, but for the scores.
        static func lifts(_ files: [String: Data]) throws -> [String: String] {
            try places(files).filter { ["strength", "stalls", "fatigue", "physique"].contains($0.key.split(separator: " ").last) }
                .mapValues { String(decoding: $0, as: UTF8.self) }
        }

        /// It's in the load of a pull-up, so in the strength beside the scores: a weight that was read isn't handed on by way of a set. Nor
        /// is it once Health Connect is disconnected, which leaves the sets as they are, or after a backup of theirs has been restored.
        @Test(arguments: ["connected", "disconnected", "restored"]) func aReadWeightInASetIsntPublished(_ then: String) throws {
            func published(at bodyweight: Double) throws -> [String: String] {
                var lifts: [String: String] = [:]
                // What they typed is from after the sets, so there's only the guess for those.
                var answers = Today.answers
                answers.bodyweightKg = 90
                try Self.sharing(answers, sessions: []) { phone, files in
                    try phone.read(granted: [.weight]) { $0.weight = HealthSample(atMillis: Self.now, value: 95.4) }
                    #expect(phone.app.read?.snapshot?.bodyweightKg == 95.4, "what a set is logged with")
                    try phone.app.save([Self.pullUps(14, at: bodyweight), Self.pullUps(15, at: bodyweight)])
                    _ = try phone.today()
                    if then != "connected" { try phone.ask("disconnect") }
                    if then == "restored" {
                        try DataTests.inAFolder { folder in
                            let backup = folder.appending(path: "backup.liftbackup")
                            try DataTests.contents(phone.app).write(to: backup)
                            _ = try DataTests.restore(phone.app, backup, at: Self.now + Self.minute)
                        }
                    }
                    _ = try phone.today(at: Self.now + 2 * Self.minute)
                    #expect(try phone.app.database.all(SessionRecord.self).allSatisfy { $0.sets.allSatisfy { $0.bodyweightKg == bodyweight } })
                    lifts = try Self.lifts(files())
                }
                return lifts
            }
            let guessed = try published(at: 80)
            #expect(try #require(guessed["apps/liftTrack/summary.json strength"]).contains("pull-up"))
            #expect(try published(at: 95.4) == guessed)
        }

        /// What the person typed is theirs to hand on: a set that was logged with it stays as it is, though they typed another for a day
        /// between since.
        @Test func aTypedWeightInASetIsPublished() throws {
            try Self.sharing(sessions: []) { phone, files in
                try phone.app.save([Self.weighed(10, 82), Self.weighed(12, 78)])
                try phone.app.save([Self.pullUps(14, at: 82)])
                _ = try phone.today()
                let strength = try #require(phone.app.read?.analysis?.strength)
                #expect(strength.categories.first?.exerciseID == "pull-up" && strength.categories.first.map { $0.oneRepMaxKg > 92 } == true)
                let file = try #require(Self.lifts(files())["apps/liftTrack/summary.json strength"])
                let first = ((try JSONSerialization.jsonObject(with: Data(file.utf8)) as? [String: Any])?["categories"] as? [[String: Any]])?.first
                #expect(first?["oneRepMaxKg"] as? Double == strength.categories.first?.oneRepMaxKg)
            }
        }

        /// The one they had typed by then takes its place. It's kept for the next write, so each thing it's made of changes here in turn, on a
        /// phone that goes on, and is compared with one that has it all from the start.
        @Test func aReadWeightGivesWayToTheOneTypedByThen() throws {
            var typed = [Self.weighed(10, 82)]
            // Typed as they were set up, on the 16th: after the sets.
            var answers = Today.answers
            answers.bodyweightKg = 78
            func fresh(_ sessions: [SessionRecord]) throws -> [String: String] {
                var lifts: [String: String] = [:]
                try Self.sharing(answers, sessions: []) { phone, files in
                    try phone.app.save(typed)
                    try phone.app.save(sessions)
                    _ = try phone.today()
                    lifts = try Self.lifts(files())
                }
                return lifts
            }
            try Self.sharing(answers, sessions: []) { phone, files in
                func goesOn(_ save: () throws -> Void) throws -> [String: String] {
                    try save()
                    _ = try phone.today()
                    return try Self.lifts(files())
                }
                let read = try Self.pullUps(14, at: 95.4)
                var now = try goesOn {
                    try phone.app.save(typed)
                    try phone.app.save([read])
                }
                let then1 = try fresh([Self.pullUps(14, at: 82)])
                #expect(now == then1, "\(now) \(then1)")
                // Another set, and then another weight for that day.
                let more = try Self.pullUps(15, at: 96)
                now = try goesOn { try phone.app.save([more]) }
                let then2 = try fresh([Self.pullUps(14, at: 82), Self.pullUps(15, at: 82)])
                #expect(now == then2, "\(now) \(then2)")
                typed[0].measurements.weightKg = 85
                typed[0].updatedAt = Date(millis: Self.now + Self.minute)
                now = try goesOn { try phone.app.save([typed[0]]) }
                let then3 = try fresh([Self.pullUps(14, at: 85), Self.pullUps(15, at: 85)])
                #expect(now == then3, "\(now) \(then3)")
            }
        }

        /// The tape's sheet says where a weight comes from, by whether Health Connect may give one.
        @Test func theTapeKnowsWhereAWeightComesFrom() throws {
            let phone = try Self.setUp()
            func comes() throws -> Bool { try MeasurementTests.open(phone.app).weightFromHealth }
            #expect(try !comes(), "nobody knows yet")
            try phone.ask(granted: [])
            #expect(try !comes())
            try phone.ask(granted: [.sleep, .weight])
            #expect(try comes(), "before there is one")
            #expect(try MeasurementTests.typed(phone.app, "80", "weightKg", MeasurementTests.open(phone.app).draft).weightFromHealth)
            try phone.ask(granted: Kind.allCases.filter { $0 != .weight })
            #expect(try !comes())
            try phone.ask()
            try phone.ask("disconnect")
            #expect(try !comes())
        }

        /// And here it's all there.
        @Test func liftsOwnScreensHaveIt() throws {
            let phone = try Self.setUp()
            try phone.read(Self.everything)
            let today = try phone.today()
            let steps = try #require(today.steps)
            #expect(steps.onTrack == false && (steps.short ?? 0) > 0)
            #expect(today.quests.contains { $0.id.hasSuffix("walk") }, "a walk, for the steps")
            let progress = try ProgressScreenTests.progress(phone.app)
            #expect(progress.activities == 1)
            let endurance = try ProgressScreenTests.endurance(phone.app)
            #expect(endurance.vo2Max == 47 && endurance.restingHeartRate == 51)
        }
    }
}

extension LiftApp {
    fileprivate func statusRevision() throws -> Int {
        try LiftAppTests.status(statusJSON(nowMillis: HealthTests.now, zoneID: HealthTests.Today.oslo)).revision
    }
    private typealias LiftAppTests = LiftCoreSuites.LiftAppTests
    private typealias HealthTests = LiftCoreSuites.HealthTests
}
