import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// The sheets Today opens, sent as Kotlin sends them: opened, changed and saved. The rules are LiftEngine's, with tests of their own;
    /// these are what crosses, what's kept of the draft from one request to the next, and what lands in the store. At noon on Wednesday
    /// 2026-12-16 in Oslo, unless a test says otherwise.
    @Suite("Today's sheets")
    struct TodaySheetsTests {
        typealias Today = TodayScreenTests
        static let now = Today.december16
        static func date(_ millis: Int64) -> Date { Date(timeIntervalSince1970: Double(millis) / 1000) }

        static func decoded<Screen: Decodable>(_ json: String) throws -> Screen { try JSONDecoder().decode(Screen.self, from: Data(json.utf8)) }

        /// That each request is refused as one that says too little, and that nothing is written.
        static func expectInvalid(_ app: LiftApp, _ calls: [(String, () throws -> Void)]) throws {
            _ = try app.statusJSON(nowMillis: now, zoneID: Today.oslo)
            let before = app.revision
            for (what, call) in calls {
                let error = #expect(throws: LiftCoreError.self, "\(what)") { try call() }
                guard case .invalidRequest = error else {
                    Issue.record("\(what) was \(String(describing: error))")
                    continue
                }
            }
            #expect(app.revision == before)
        }

        // MARK: A life mode

        @discardableResult
        static func lifeMode(
            _ app: LiftApp, _ action: String = "show", period: String? = nil, choice: String? = nil, draft: LifeModeDraftView? = nil,
            moved: String? = nil, at millis: Int64 = now
        ) throws -> LifeModeScreen {
            let request = LifeModeRequest(action: action, periodID: period, choice: choice, draft: draft, moved: moved)
            return try decoded(app.lifeModeJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        /// The draft with something changed.
        static func with<Value>(_ value: Value, _ change: (inout Value) -> Void) -> Value {
            var value = value
            change(&value)
            return value
        }

        static func periods(_ app: LiftApp) throws -> [LifeModePeriod] { try app.database.all(LifeModeRecord.self).map(\.period) }

        /// An app with one period in it, and that period's sheet.
        static func opened(_ kind: LifeModeKind, _ start: Int, _ end: Int?) throws -> (app: LiftApp, stored: LifeModePeriod, sheet: LifeModeScreen) {
            let record = Today.lifeMode(kind, start, end)
            let app = try Today.setUp { try $0.save([record]) }
            return (app, record.period, try lifeMode(app, period: record.id.uuidString))
        }

        static let knee = Injury(parts: [InjuredPart(.knee, side: .left)], severity: .moderate)

        @Test func aNewVacationOpensAWeekOut() throws {
            let app = try Today.setUp()
            let before = app.revision
            let sheet = try Self.lifeMode(app, choice: "vacation")
            #expect(sheet.draft.kind == "vacation" && sheet.draft.start == "2026-12-23" && sheet.draft.end == "2026-12-29")
            #expect(sheet.until == "2026-12-29" && !sheet.draft.openEnded && !sheet.allowsOpenEnd)
            #expect(sheet.isNew && sheet.canSave && !sheet.canEnd && sheet.setAside == nil && sheet.done == nil)
            #expect(sheet.title == LifeModeKind.vacation.label)
            #expect(sheet.draft.crunch == nil && sheet.draft.injury == nil && sheet.draft.illness == nil)
            #expect(try app.revision == before && Self.periods(app).isEmpty, "opening it saves nothing")
        }

        @Test func eachKindOpensOnItsOwnPart() throws {
            let app = try Today.setUp()
            let crunch = try Self.lifeMode(app, choice: "crunch")
            #expect(crunch.draft.crunch == CrunchView(minutes: 20, equipment: "hotelGym", food: "mixed", exempt: false))
            #expect(
                crunch.draft.start == "2026-12-16" && crunch.draft.end == "2026-12-22" && !crunch.canEnd, "it isn't saved, so there's no end to it")
            let injury = try Self.lifeMode(app, choice: "injury")
            #expect(injury.draft.injury == InjuryDraftView(parts: [], severity: "mild", note: ""))
            #expect(injury.draft.openEnded && injury.allowsOpenEnd && injury.draft.end == nil && injury.until == "2026-12-22")
            let illness = try Self.lifeMode(app, choice: "illness")
            #expect(illness.draft.illness == "aboveNeck" && illness.canSave && illness.draft.openEnded)
        }

        @Test func theSheetsChoicesAreTheEngines() throws {
            let sheet = try Self.lifeMode(try Today.setUp(), choice: "injury")
            #expect(sheet.minutes == LifeModeChoice.crunchMinutes)
            #expect(sheet.equipment == EquipmentAccess.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.food == FoodControl.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.joints == Joint.allCases.map { JointOption(id: $0.rawValue, label: $0.label, paired: $0.isPaired) })
            #expect(sheet.sides == BodySide.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.severities == InjurySeverity.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.illnesses == IllnessKind.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.detail) })
        }

        @Test func movingTheStartPastTheEndTakesTheEndAlong() throws {
            let app = try Today.setUp()
            let draft = try Self.lifeMode(app, choice: "vacation").draft
            let moved = try Self.lifeMode(app, draft: Self.with(draft) { $0.start = "2026-12-31" }, moved: "start")
            #expect(moved.draft.start == "2026-12-31" && moved.draft.end == "2026-12-31" && moved.until == "2026-12-31" && moved.canSave)
        }

        @Test func movingTheEndBeforeTheStartStopsAtTheStart() throws {
            let app = try Today.setUp()
            let draft = try Self.lifeMode(app, choice: "vacation").draft
            let moved = try Self.lifeMode(app, draft: Self.with(draft) { $0.end = "2026-12-20" }, moved: "end")
            #expect(moved.draft.start == "2026-12-23" && moved.draft.end == "2026-12-23")
        }

        @Test func anInjuryNeedsAPart() throws {
            let app = try Today.setUp()
            let empty = try Self.lifeMode(app, choice: "injury")
            #expect(!empty.canSave && empty.setAside == nil)
            // Asked to save it all the same, nothing is saved and the sheet stays.
            let refused = try Self.lifeMode(app, "save", draft: empty.draft)
            #expect(try refused.done == nil && Self.periods(app).isEmpty)
            let draft = Self.with(empty.draft) { $0.injury?.parts = [InjuredPartView(joint: "knee", side: "left")] }
            let hurt = try Self.lifeMode(app, draft: draft)
            #expect(hurt.canSave && (hurt.setAside ?? 0) > 0)
            #expect(hurt.setAside == Injury(parts: [InjuredPart(.knee, side: .left)], severity: .mild).setAside(from: app.catalog).count)
            // There's one lower back, whichever side is said.
            let back = try Self.lifeMode(app, draft: Self.with(draft) { $0.injury?.parts = [InjuredPartView(joint: "lowerBack", side: "left")] })
            #expect(back.draft.injury?.parts == [InjuredPartView(joint: "lowerBack", side: "both")])
        }

        /// "Until it's better", off and on again: the end picked in between is still there, and only the switch says whether it counts.
        @Test func openEndedKeepsTheEndForLater() throws {
            let app = try Today.setUp()
            let opened = try Self.lifeMode(app, choice: "illness")
            let until = try Self.lifeMode(app, draft: Self.with(opened.draft) { $0.openEnded = false })
            #expect(!until.draft.openEnded && until.draft.end == nil && until.until == "2026-12-22" && until.canSave)
            let picked = try Self.lifeMode(app, draft: Self.with(until.draft) { $0.end = "2026-12-18" }, moved: "end")
            let open = try Self.lifeMode(app, draft: Self.with(picked.draft) { $0.openEnded = true })
            #expect(open.draft.openEnded && open.draft.end == "2026-12-18")
            #expect(try Self.lifeMode(app, "save", draft: open.draft).done != nil)
            #expect(try Self.periods(app).map(\.end) == [nil])
            // A vacation can't be: said or not, it has the end its picker shows.
            let vacation = try Self.lifeMode(app, choice: "vacation").draft
            #expect(try !Self.lifeMode(app, draft: Self.with(vacation) { $0.openEnded = true }).draft.openEnded)
        }

        @Test func savingTwiceKeepsOnePeriod() throws {
            let app = try Today.setUp()
            let opened = try Self.lifeMode(app, choice: "crunch")
            let draft = Self.with(opened.draft) {
                $0.crunch = CrunchView(minutes: 30, equipment: "homeGym", food: "eatingOut", exempt: true)
                $0.end = "2026-12-20"
            }
            let first = try #require(try Self.lifeMode(app, "save", draft: draft, at: Self.now + 1_000).done)
            #expect(first.onboarded && first.revision == app.revision)
            #expect(try Self.lifeMode(app, "save", draft: draft, at: Self.now + 1_300).done != nil)
            let saved = try #require(try Self.periods(app).first)
            #expect(try Self.periods(app).count == 1)
            let dials = CrunchDials(minutesAvailable: 30, equipment: .homeGym, food: .eatingOut, exemptFromDiscipline: true)
            #expect(saved.kind == .crunch(dials) && saved.start == Today.december(16) && saved.end == Today.december(20))
            #expect(saved.createdBy == .liftTrack && saved.updatedAt == Self.date(Self.now + 1_300) && saved.id.uuidString == draft.id)
            let banners = try Today.today(app, Self.now + 2_000).banners
            #expect(banners.map(\.id) == [draft.id] && banners.first?.crunchMinutes == 30)
            // Opened again from its banner, it's no longer new.
            let again = try Self.lifeMode(app, period: draft.id)
            #expect(!again.isNew && again.canEnd && again.draft == draft)
        }

        /// What the sheet doesn't show of a period it changes: the exercises allowed and set aside by hand, and the app that made it.
        @Test func anEditKeepsTheInjurysOverrides() throws {
            var injury = Self.knee
            injury.allowed = ["a"]
            injury.removed = ["b"]
            let stored = LifeModePeriod(kind: .injury(injury), start: Today.december(10), createdBy: .macroTrack, updatedAt: Today.noonDate)
            let app = try Today.setUp { try $0.save([LifeModeRecord(stored)]) }
            let sheet = try Self.lifeMode(app, period: stored.id.uuidString)
            #expect(sheet.draft.injury == InjuryDraftView(parts: [InjuredPartView(joint: "knee", side: "left")], severity: "moderate", note: ""))
            let draft = Self.with(sheet.draft) {
                $0.injury?.severity = "severe"
                $0.injury?.note = "Slipped"
            }
            #expect(try Self.lifeMode(app, "save", draft: draft).done != nil)
            let saved = try #require(try Self.periods(app).first)
            injury.severity = .severe
            injury.note = "Slipped"
            #expect(saved.kind == .injury(injury) && saved.createdBy == .macroTrack && saved.updatedAt == Self.date(Self.now))
        }

        @Test func endingAVacationOnItsFirstDayCallsItOff() throws {
            let (app, stored, sheet) = try Self.opened(.vacation, 16, 20)
            #expect(sheet.canEnd && !sheet.isNew)
            #expect(try Today.today(app, Self.now).banners.count == 1)
            let done = try #require(try Self.lifeMode(app, "end", draft: sheet.draft).done)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.id == stored.id && kept.deletedAt == Self.date(Self.now))
            #expect(try Today.today(app, Self.now).banners.isEmpty)
            // Tapped twice: it's off already, so the sheet closes and nothing more is written.
            #expect(try Self.lifeMode(app, "end", draft: sheet.draft, at: Self.now + 300).done == done)
        }

        @Test func endingAnInjuryOnItsFirstDayKeepsToday() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.knee), 16, nil)
            #expect(try Self.lifeMode(app, "end", draft: sheet.draft).done != nil)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.end == Today.december(16) && !kept.isDeleted)
        }

        @Test func endingOneThatStartedEarlierEndsYesterday() throws {
            let (app, _, sheet) = try Self.opened(.injury(Self.knee), 10, nil)
            // With what was changed before it, as iOS ends the period in its sheet.
            #expect(try Self.lifeMode(app, "end", draft: Self.with(sheet.draft) { $0.injury?.severity = "severe" }).done != nil)
            let kept = try #require(try Self.periods(app).first)
            #expect(kept.end == Today.december(15) && kept.updatedAt == Self.date(Self.now))
            #expect(kept.kind == .injury(Self.with(Self.knee) { $0.severity = .severe }))
        }

        @Test func oneStillToComeHasNothingToEnd() throws {
            let (app, stored, sheet) = try Self.opened(.vacation, 20, 24)
            #expect(!sheet.canEnd)
            #expect(try Self.lifeMode(app, "end", draft: sheet.draft).done == nil)
            #expect(try Self.periods(app).map(\.end) == [stored.end])
        }

        @Test func deleteLeavesATombstone() throws {
            let (app, stored, sheet) = try Self.opened(.illness(.systemic), 14, nil)
            // As it was stored: what was changed in the sheet goes with it.
            let draft = Self.with(sheet.draft) { $0.illness = "aboveNeck" }
            let done = try #require(try Self.lifeMode(app, "delete", draft: draft).done)
            #expect(try Self.periods(app) == [stored.deleted(at: Self.date(Self.now))])
            #expect(try Self.lifeMode(app, "delete", draft: draft, at: Self.now + 300).done == done)
        }

        @Test func aLifeModeRequestThatSaysTooLittleIsRefused() throws {
            let app = try Today.setUp()
            let draft = try Self.lifeMode(app, choice: "injury").draft
            func refused(_ what: String, moved: String? = nil, _ change: @escaping (inout LifeModeDraftView) -> Void) -> (String, () throws -> Void) {
                (what, { try Self.lifeMode(app, draft: Self.with(draft, change), moved: moved) })
            }
            try Self.expectInvalid(
                app,
                [
                    ("no kind", { try Self.lifeMode(app) }), ("an unknown kind", { try Self.lifeMode(app, choice: "holiday") }),
                    ("no such period", { try Self.lifeMode(app, period: UUID().uuidString) }),
                    ("not an id", { try Self.lifeMode(app, period: "one") }),
                    ("an unknown action", { try Self.lifeMode(app, "pause", draft: draft) }),
                    ("nothing to save", { try Self.lifeMode(app, "save", choice: "vacation") }),
                    refused("an unknown date", moved: "middle", { _ in }), refused("no end to move", moved: "end", { _ in }),
                    refused("a draft's id", { $0.id = "one" }), refused("a draft's day", { $0.start = "Monday" }),
                    refused("a draft's kind", { $0.kind = "holiday" }), refused("no injury", { $0.injury = nil }),
                    refused("no dials", { $0.kind = "crunch" }), refused("no illness", { $0.kind = "illness" }),
                    refused("a joint", { $0.injury?.parts = [InjuredPartView(joint: "tail", side: "both")] }),
                    refused("a severity", { $0.injury?.severity = "awful" }),
                ])
        }

        // MARK: An activity

        @discardableResult
        static func activity(
            _ app: LiftApp, save: Bool = false, declared: String? = nil, start: Int64? = nil, week: String? = nil, draft: ActivityDraftView? = nil,
            at millis: Int64 = now
        ) throws -> ActivityScreen {
            let request = ActivityRequest(save: save, declaredID: declared, startMillis: start, week: week, draft: draft)
            return try decoded(app.activityJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static func logs(_ app: LiftApp) throws -> [ActivityLog] { try app.database.all(ActivityRecord.self).map(\.log) }

        /// Set up with a class on Wednesday evenings, declared at 75 minutes and 7.
        static func withAClass() throws -> LiftApp {
            var answers = Today.answers
            answers.recurring = [
                RecurringAnswer(id: Today.bjjID, activity: "bjj", weekdays: [3], minutes: 75, intensity: 7, timeOfDay: "evening")
            ]
            return try Today.setUp(answers)
        }

        @Test func aDeclaredClassOpensAsDeclared() throws {
            let app = try Self.withAClass()
            let sheet = try Self.activity(app, declared: Today.bjjID)
            #expect(sheet.draft.type == "bjj" && sheet.draft.minutes == 75 && sheet.draft.intensity == 7)
            #expect(sheet.draft.declaredID == Today.bjjID && sheet.draft.startMillis == Self.now && sheet.martialArt)
            #expect(try sheet.done == nil && Self.logs(app).isEmpty)
            let draft = Self.with(sheet.draft) {
                $0.classType = "sparring"
                $0.rounds = 5
                $0.gassed = 3
                $0.note = "No gi"
                $0.startMillis = Self.now - 3_600_000
            }
            let done = try #require(try Self.activity(app, save: true, draft: draft, at: Self.now + 1_000).done)
            #expect(done.revision == app.revision)
            let log = try #require(try Self.logs(app).first)
            #expect(log.source == .declared(try #require(UUID(uuidString: Today.bjjID))) && log.start == Self.date(Self.now - 3_600_000))
            #expect(log.martialArts == MartialArtsDetails(classType: .sparring, sparringRounds: 5, roundsBeforeGassed: 3) && log.note == "No gi")
            #expect(try Today.today(app, Self.now + 2_000).declared.map(\.logged) == [true])
        }

        @Test func anActivitySavedTwiceIsOneLog() throws {
            let app = try Today.setUp()
            let opened = try Self.activity(app)
            #expect(opened.draft.type == "bjj" && opened.draft.minutes == 60 && opened.draft.declaredID == nil)
            // Another activity keeps the effort, as on iOS, and leaves a class's rounds behind.
            let draft = Self.with(opened.draft) {
                $0.type = "running"
                $0.rounds = 3
            }
            let shown = try Self.activity(app, draft: draft)
            #expect(shown.draft.intensity == opened.draft.intensity && !shown.martialArt)
            for millis in [0, 300] as [Int64] { #expect(try Self.activity(app, save: true, draft: draft, at: Self.now + millis).done != nil) }
            let logs = try Self.logs(app)
            #expect(logs.count == 1 && logs.first?.type == .running && logs.first?.source == .manual && logs.first?.martialArts == nil)
            #expect(logs.first?.id.uuidString == draft.id)
            #expect(try Today.today(app, Self.now + 1_000).logged.count == 1)
        }

        @Test func aStartInTheFutureIsNow() throws {
            let app = try Today.setUp()
            let sheet = try Self.activity(app, start: Self.now + 3_600_000)
            #expect(sheet.draft.startMillis == Self.now && sheet.latestStartMillis == Self.now)
            #expect(try Self.activity(app, start: Self.now - 3_600_000).draft.startMillis == Self.now - 3_600_000)
            // Moved there in the sheet, the same.
            let later = try Self.activity(app, draft: Self.with(sheet.draft) { $0.startMillis = Self.now + 60_000 }, at: Self.now + 1_000)
            #expect(later.draft.startMillis == Self.now + 1_000)
        }

        /// "Log something else" starts on the evening of the last day of the week the page shows, whatever week it is by the time it opens.
        @Test func somethingElseStartsInTheWeekItNames() throws {
            let app = try Today.setUp()
            #expect(try Self.activity(app, week: "2026-12-07").draft.startMillis == Today.decemberAt(13, 18))
            #expect(try Self.activity(app, week: "2026-11-30").draft.startMillis == Today.decemberAt(6, 18))
            // On the Sunday itself, before the evening, it's now.
            let sunday = try Today.decemberAt(13, 10)
            #expect(try Self.activity(app, week: "2026-12-07", at: sunday).draft.startMillis == sunday)
        }

        @Test func theEffortWordFollows() throws {
            let app = try Today.setUp()
            let draft = try Self.activity(app).draft
            for (intensity, word) in [(2, "easy"), (5, "moderate"), (8, "hard"), (9, "allOut")] {
                #expect(try Self.activity(app, draft: Self.with(draft) { $0.intensity = intensity }).effort == word)
            }
            // Out of range, it's kept in it.
            let wild = try Self.activity(
                app,
                draft: Self.with(draft) {
                    $0.intensity = 40
                    $0.minutes = 2
                    $0.rounds = 99
                })
            #expect(
                wild.draft.intensity == wild.intensity.upper && wild.draft.minutes == wild.minutes.lower && wild.draft.rounds == wild.rounds.upper)
        }

        @Test func gassedAfterNeedsRounds() throws {
            let app = try Today.setUp()
            let draft = try Self.activity(app).draft
            let none = try Self.activity(app, draft: Self.with(draft) { $0.gassed = 2 })
            #expect(none.gassedAfter.isEmpty && none.draft.gassed == nil)
            let three = try Self.activity(
                app,
                draft: Self.with(draft) {
                    $0.rounds = 3
                    $0.gassed = 2
                })
            #expect(three.gassedAfter == [1, 2, 3] && three.draft.gassed == 2)
        }

        @Test func theActivitysChoicesAreTheEngines() throws {
            let app = try Today.setUp()
            let sheet = try Self.activity(app)
            #expect(sheet.activities == ActivityType.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.classTypes == MartialArtsClass.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: nil) })
            #expect(sheet.minutes == Bounds(lower: 5, upper: 300, step: 5) && sheet.intensity == Bounds(lower: 1, upper: 10, step: 1))
            #expect(sheet.rounds == Bounds(lower: 0, upper: 30, step: 1))
            for type in [ActivityType.bjj, .climbing, .yoga] {
                let shown = try Self.activity(app, draft: Self.with(sheet.draft) { $0.type = type.rawValue })
                #expect(shown.credits == type.creditedStats.map(\.label), "\(type)")
            }
            #expect(sheet.credits == ["Endurance"], "never Agility, which comes from the tests alone")
        }

        @Test func anActivityRequestThatSaysTooLittleIsRefused() throws {
            let app = try Self.withAClass()
            let draft = try Self.activity(app).draft
            func refused(_ what: String, _ change: @escaping (inout ActivityDraftView) -> Void) -> (String, () throws -> Void) {
                (what, { try Self.activity(app, save: true, draft: Self.with(draft, change)) })
            }
            try Self.expectInvalid(
                app,
                [
                    ("nothing to save", { try Self.activity(app, save: true) }), ("not a class", { try Self.activity(app, declared: "bjj") }),
                    ("no such class", { try Self.activity(app, declared: UUID().uuidString) }),
                    ("not a Monday", { try Self.activity(app, week: "2026-12-09") }), refused("an id", { $0.id = "one" }),
                    refused("an activity", { $0.type = "chess" }), refused("a class type", { $0.classType = "dance" }),
                    refused("a class", { $0.declaredID = "bjj" }),
                ])
            // One taken out of the profile since the sheet opened: what was typed is still an activity.
            let gone = Self.with(draft) { $0.declaredID = UUID().uuidString }
            #expect(try Self.activity(app, save: true, draft: gone).done != nil)
            #expect(try Self.logs(app).map(\.source) == [.manual])
        }

        // MARK: The check-in

        static func request(
            save: Bool = false, _ changed: String? = nil, test: String? = nil, benchmark: String? = nil, text: String? = nil, record: Bool? = nil,
            draft: CheckInDraftView? = nil
        ) -> CheckInRequest {
            CheckInRequest(save: save, changed: changed, test: test, benchmark: benchmark, text: text, record: record, draft: draft)
        }

        @discardableResult
        static func checkIn(_ app: LiftApp, _ request: CheckInRequest = request(), at millis: Int64 = now) throws -> CheckInScreen {
            try decoded(app.checkInJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        /// The check-in on another benchmark than the one it opened on.
        static func on(_ benchmark: EnduranceBenchmark, _ app: LiftApp) throws -> CheckInDraftView {
            try checkIn(app, request("benchmark", benchmark: benchmark.rawValue, draft: checkIn(app).draft)).draft
        }

        static func typed(_ app: LiftApp, _ text: String, _ draft: CheckInDraftView, at millis: Int64 = now) throws -> CheckInScreen {
            try checkIn(app, request("value", text: text, draft: draft), at: millis)
        }

        static func saved(_ app: LiftApp, _ draft: CheckInDraftView, at millis: Int64 = now) throws -> CheckInScreen {
            try checkIn(app, request(save: true, draft: draft), at: millis)
        }

        /// The draft with a test's entry changed.
        static func entry(_ test: MobilityTest, _ draft: CheckInDraftView, _ change: (inout MobilityEntryView) -> Void) throws -> CheckInDraftView {
            let index = try #require(draft.tests.firstIndex { $0.test == test.rawValue })
            return with(draft) { change(&$0.tests[index]) }
        }

        static func view(_ test: MobilityTest, _ screen: CheckInScreen) throws -> MobilityTestView {
            try #require(screen.tests.first { $0.test == test.rawValue })
        }

        static func results(_ app: LiftApp) throws -> [MobilityResult] { try app.database.all(MobilityRecord.self).map(\.result) }
        static func benchmarks(_ app: LiftApp) throws -> [BenchmarkResult] { try app.database.all(BenchmarkRecord.self).map(\.result) }

        @Test func theCheckInOpensOnItsTestsAndTheLastBenchmark() throws {
            let app = try Today.setUp { app in
                var settings = try #require(app.read).settings
                settings.benchmark = .row2k
                settings.updatedAt = Self.date(Self.now + 1)
                try app.save([settings])
            }
            let sheet = try Self.checkIn(app)
            let six = MobilityTest.current.map(\.rawValue)
            #expect(sheet.tests.map(\.test) == six && sheet.draft.tests.map(\.test) == six)
            #expect(sheet.tests == MobilityTest.current.map { MobilityTestView(MobilityTestDraft($0)) })
            #expect(sheet.draft.benchmark == "row2k" && sheet.benchmarkMeasure == "timeSeconds")
            #expect(sheet.draft.minutes == 8 && sheet.draft.seconds == 0 && sheet.draft.benchmarkValue == nil)
            #expect(sheet.benchmarks == EnduranceBenchmark.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label, detail: $0.instructions) })
            #expect(sheet.minutes == Bounds(lower: 3, upper: 29, step: 1) && sheet.seconds == Bounds(lower: 0, upper: 59, step: 1))
            #expect(!sheet.canSave && !sheet.recorded && !sheet.benchmarkRefused && sheet.refusedNews == 0 && sheet.done == nil)
        }

        /// Every answer has an id for each test, the same ones each time, and a request that leaves one out is refused: a fresh id would be
        /// a second row at the second save.
        @Test func everyTestsIDIsCarried() throws {
            let app = try Today.setUp()
            let opened = try Self.checkIn(app).draft
            #expect(Set(opened.ids.keys) == Set(MobilityTest.current.map(\.rawValue)) && Set(opened.ids.values).count == 6)
            #expect(opened.ids.values.allSatisfy { UUID(uuidString: $0) != nil })
            let rated = try Self.checkIn(app, Self.request(draft: try Self.entry(.toeTouch, opened) { $0.rating = 2 }))
            #expect(rated.draft.ids == opened.ids && rated.draft.benchmarkID == opened.benchmarkID)
            var calls: [(String, () throws -> Void)] = []
            for test in MobilityTest.current {
                for save in [false, true] {
                    calls.append(
                        (
                            test.rawValue,
                            { try Self.checkIn(app, Self.request(save: save, draft: Self.with(rated.draft) { $0.ids[test.rawValue] = nil })) }
                        ))
                }
            }
            try Self.expectInvalid(app, calls)
            #expect(try Self.results(app).isEmpty)
        }

        /// Metres on the 12-minute bike, as Norwegian and Arabic keyboards type them.
        @Test(arguments: ["5400,5", "٥٤٠٠٫٥", "5400.5", " 5400,5 "]) func aCommaValueReadsInEveryScript(_ text: String) throws {
            let app = try Today.setUp()
            let screen = try Self.typed(app, text, try Self.on(.bike12min, app))
            #expect(screen.draft.benchmarkValue == 5400.5 && !screen.benchmarkRefused && screen.recorded && screen.canSave)
            #expect(screen.benchmarkMeasure == "distanceMeters")
            // Cleared, there's nothing to save again.
            let cleared = try Self.typed(app, "", screen.draft)
            #expect(cleared.draft.benchmarkValue == nil && !cleared.recorded && !cleared.canSave && !cleared.benchmarkRefused)
        }

        @Test func aRefusedValueKeepsTheDraft() throws {
            let app = try Today.setUp()
            let nine = try Self.typed(app, "9", try Self.on(.bike12min, app))
            let refused = try Self.typed(app, "12,5,0", nine.draft)
            #expect(refused.benchmarkRefused && refused.draft.benchmarkValue == 9 && refused.refusedNews == nine.refusedNews + 1)
            // Something else changed since, it's still to be put right; typed again, it is.
            let rated = try Self.checkIn(app, Self.request(draft: try Self.entry(.toeTouch, refused.draft) { $0.rating = 1 }))
            #expect(rated.benchmarkRefused && rated.refusedNews == refused.refusedNews)
            let put = try Self.typed(app, "12,5", rated.draft)
            #expect(!put.benchmarkRefused && put.draft.benchmarkValue == 12.5 && put.draft.tests == rated.draft.tests)
        }

        /// The session's rule (`LiftApp.Refusals`): the first Save over a refused number saves nothing and says why, and so does the second
        /// tap of a double one. The next, half a second or more later, saves what shows.
        @Test func aSaveOverARefusedNumberWaitsOnce() throws {
            let app = try Today.setUp()
            let nine = try Self.typed(app, "9", try Self.on(.bike12min, app))
            let refused = try Self.typed(app, "12,5,0", nine.draft)
            let before = app.revision
            // Save came with the number, in the queue behind it: it has just been said.
            var held = try Self.saved(app, refused.draft, at: Self.now + 20)
            #expect(held.done == nil && held.benchmarkRefused && held.refusedNews == refused.refusedNews)
            held = try Self.saved(app, refused.draft, at: Self.now + 300)
            #expect(try held.done == nil && app.revision == before && Self.benchmarks(app).isEmpty)
            let done = try Self.saved(app, refused.draft, at: Self.now + 700)
            #expect(try done.done != nil && !done.benchmarkRefused && Self.benchmarks(app).map(\.value) == [9])

            // Long after it was refused, the first Save is held too, and says it again.
            let other = try Self.typed(app, "x", try Self.typed(app, "8", try Self.on(.bike12min, app)).draft)
            let late = try Self.saved(app, other.draft, at: Self.now + 60_000)
            #expect(late.done == nil && late.refusedNews == other.refusedNews + 1)
        }

        /// What was refused belongs to the check-in it was typed in, and to the benchmark.
        @Test func aRefusalGoesWithItsNumber() throws {
            let app = try Today.setUp()
            let refused = try Self.typed(app, "x", try Self.on(.bike12min, app))
            #expect(refused.benchmarkRefused)
            #expect(try !Self.checkIn(app).benchmarkRefused, "another check-in")
            let again = try Self.typed(app, "x", try Self.on(.bike12min, app))
            let same = try Self.checkIn(app, Self.request("benchmark", benchmark: "bike12min", draft: again.draft))
            #expect(same.benchmarkRefused, "the one it was, picked again")
            let stairs = try Self.checkIn(app, Self.request("benchmark", benchmark: "stairs10min", draft: same.draft))
            #expect(!stairs.benchmarkRefused)
            let floors = try Self.typed(app, "x", stairs.draft)
            #expect(try !Self.checkIn(app, Self.request("record", record: false, draft: floors.draft)).benchmarkRefused, "said not to record it")
        }

        @Test func painWithoutAResultCantSave() throws {
            let app = try Today.setUp()
            let draft = try Self.entry(.hip9090, try Self.checkIn(app).draft) { $0.painful = true }
            let hurt = try Self.checkIn(app, Self.request(draft: draft))
            #expect(try !hurt.canSave && Self.view(.hip9090, hurt).needsResult)
            #expect(try Self.saved(app, draft).done == nil && Self.results(app).isEmpty)
            // The lowest rating is a result.
            let rated = try Self.saved(app, try Self.entry(.hip9090, draft) { $0.rating = 0 })
            #expect(rated.done != nil)
            let result = try #require(try Self.results(app).first)
            #expect(result.test == .hip9090 && result.value == 0 && result.painful && result.day == Today.december(16))
        }

        @Test func aHoldIsTimedBySwiftsClock() throws {
            let app = try Today.setUp()
            let squat = MobilityTest.deepSquatHold
            var screen = try Self.checkIn(app, Self.request("holdStart", test: squat.rawValue, draft: try Self.checkIn(app).draft))
            var view = try Self.view(squat, screen)
            #expect(view.holdStartedMillis == Self.now && view.holdEndsAtMillis == Self.now + 60_000 && !view.hasResult && !screen.canSave)
            // A second tap on Start doesn't set it back, and while it runs nothing saves, a rating beside it included.
            screen = try Self.checkIn(app, Self.request("holdStart", test: squat.rawValue, draft: screen.draft), at: Self.now + 5_000)
            #expect(try Self.view(squat, screen).holdStartedMillis == Self.now)
            let rated = try Self.entry(.toeTouch, screen.draft) { $0.rating = 1 }
            #expect(try Self.saved(app, rated, at: Self.now + 6_000).done == nil)
            // Stopped late, with the phone locked, it's the longest hold that counts.
            screen = try Self.checkIn(app, Self.request("holdStop", test: squat.rawValue, draft: rated), at: Self.now + 90_000)
            view = try Self.view(squat, screen)
            #expect(view.heldSeconds == 60 && view.holdEndsAtMillis == nil && screen.canSave)
            // Again takes it afresh.
            screen = try Self.checkIn(app, Self.request("holdStart", test: squat.rawValue, draft: screen.draft), at: Self.now + 100_000)
            #expect(try Self.view(squat, screen).heldSeconds == nil && !screen.canSave)
            screen = try Self.checkIn(app, Self.request("holdStop", test: squat.rawValue, draft: screen.draft), at: Self.now + 141_900)
            #expect(try Self.saved(app, screen.draft, at: Self.now + 150_000).done != nil)
            #expect(try Self.results(app).first { $0.test == squat }?.value == 41 && Self.results(app).count == 2)
        }

        @Test func aTimeIsMinutesAndSeconds() throws {
            let app = try Today.setUp()
            let draft = Self.with(try Self.on(.row2k, app)) {
                $0.minutes = 7
                $0.seconds = 32
            }
            // A time always reads something, so it's only kept when it's said to be.
            #expect(try !Self.checkIn(app, Self.request(draft: draft)).canSave)
            let recorded = try Self.checkIn(app, Self.request("record", record: true, draft: draft))
            #expect(recorded.recorded && recorded.canSave)
            #expect(try Self.saved(app, recorded.draft).done != nil)
            #expect(try Self.benchmarks(app).map(\.value) == [452] && Self.benchmarks(app).first?.benchmark == .row2k)
            // Out of range, it's kept in it.
            let wild = try Self.checkIn(
                app,
                Self.request(
                    draft: Self.with(draft) {
                        $0.minutes = 90
                        $0.seconds = -1
                    }))
            #expect(wild.draft.minutes == 29 && wild.draft.seconds == 0)
        }

        @Test func changingTheBenchmarkClearsItsValue() throws {
            let app = try Today.setUp()
            let floors = try Self.typed(app, "80", try Self.on(.stairs10min, app))
            // The one it was, picked again, keeps it.
            #expect(try Self.checkIn(app, Self.request("benchmark", benchmark: "stairs10min", draft: floors.draft)).draft == floors.draft)
            let bike = try Self.checkIn(app, Self.request("benchmark", benchmark: "bike12min", draft: floors.draft))
            #expect(bike.draft.benchmark == "bike12min" && bike.draft.benchmarkValue == nil && !bike.canSave)
            let rowed = try Self.checkIn(app, Self.request("record", record: true, draft: try Self.on(.row2k, app)))
            #expect(try !Self.checkIn(app, Self.request("benchmark", benchmark: "run2_4k", draft: rowed.draft)).recorded)
        }

        @Test func recordItOffClearsTheValue() throws {
            let app = try Today.setUp()
            let floors = try Self.typed(app, "80", try Self.on(.stairs10min, app))
            let off = try Self.checkIn(app, Self.request("record", record: false, draft: floors.draft))
            #expect(off.draft.benchmarkValue == nil && !off.recorded)
            // On, with nothing typed, there's still nothing to record, and the switch says so.
            #expect(try !Self.checkIn(app, Self.request("record", record: true, draft: off.draft)).recorded)
        }

        @Test func aCheckInSavedTwiceWritesTheSameRows() throws {
            let app = try Today.setUp()
            var draft = try Self.typed(app, "80", try Self.on(.stairs10min, app)).draft
            draft = try Self.entry(.toeTouch, draft) { $0.rating = 3 }
            draft = try Self.entry(.openBook, draft) { $0.rating = 1 }
            for millis in [0, 300] as [Int64] { #expect(try Self.saved(app, draft, at: Self.now + millis).done != nil) }
            let results = try Self.results(app)
            #expect(results.count == 2)
            for result in results { #expect(result.id.uuidString == draft.ids[result.test.rawValue], "\(result.test)") }
            #expect(try Self.benchmarks(app).map(\.id.uuidString) == [draft.benchmarkID])
            #expect(try app.database.all(MobilityRecord.self).allSatisfy { $0.updatedAt == Self.date(Self.now + 300) })
        }

        /// The tests are kept and the benchmark isn't. Saved again, the tests are the rows they were.
        @Test func aCheckInThatFailsPartWayCanBeSavedAgain() throws {
            let app = try Today.setUp()
            let draft = try Self.entry(.toeTouch, try Self.typed(app, "80", try Self.on(.stairs10min, app)).draft) { $0.rating = 3 }
            app.beforeSave = { type in
                if type == BenchmarkRecord.self { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }
            }
            #expect(throws: LiftCoreError.self) { try Self.saved(app, draft) }
            app.beforeSave = nil
            #expect(try Self.results(app).count == 1 && Self.benchmarks(app).isEmpty)
            #expect(try Self.saved(app, draft, at: Self.now + 5_000).done != nil)
            #expect(try Self.results(app).count == 1 && Self.benchmarks(app).map(\.value) == [80])
        }

        @Test func aNewBenchmarkIsRemembered() throws {
            let app = try Today.setUp()
            #expect(try Self.checkIn(app).draft.benchmark == "stairs10min")
            let draft = try Self.typed(app, "5400", try Self.on(.bike12min, app)).draft
            #expect(try Self.checkIn(app).draft.benchmark == "stairs10min", "only looked at")
            #expect(try Self.saved(app, draft, at: Self.now + 1_000).done != nil)
            let settings = try #require(try app.database.all(LiftSettings.self).first)
            #expect(settings.benchmark == .bike12min && settings.updatedAt == Self.date(Self.now + 1_000) && settings.onboardedAt != nil)
            #expect(try Self.checkIn(app).draft.benchmark == "bike12min")
        }

        @Test func aCheckInRequestThatSaysTooLittleIsRefused() throws {
            let app = try Today.setUp()
            let draft = try Self.checkIn(app).draft
            let squat = MobilityTest.deepSquatHold.rawValue
            let requests: [(String, CheckInRequest)] = [
                ("nothing to save", Self.request(save: true)), ("nothing to change", Self.request("record", record: true)),
                ("an unknown change", Self.request("tape", draft: draft)), ("no benchmark", Self.request("benchmark", draft: draft)),
                ("an unknown benchmark", Self.request("benchmark", benchmark: "swim", draft: draft)),
                ("no text", Self.request("value", draft: draft)),
                ("on or off", Self.request("record", draft: draft)), ("no test", Self.request("holdStart", draft: draft)),
                ("a rated test isn't held", Self.request("holdStop", test: "toeTouch", draft: draft)),
                ("a retired test", Self.request("holdStart", test: "kneeToWall", draft: draft)),
                ("a test missing", Self.request(draft: Self.with(draft) { $0.tests.removeLast() })),
                ("a rating there isn't", Self.request(draft: try Self.entry(.toeTouch, draft) { $0.rating = 5 })),
                ("a benchmark's id", Self.request(draft: Self.with(draft) { $0.benchmarkID = "one" })),
                ("a test's id", Self.request(draft: Self.with(draft) { $0.ids[squat] = "one" })),
                ("a draft's benchmark", Self.request(draft: Self.with(draft) { $0.benchmark = "swim" })),
            ]
            try Self.expectInvalid(app, requests.map { what, request in (what, { try Self.checkIn(app, request) }) })
        }
    }
}
