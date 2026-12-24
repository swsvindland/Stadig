import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension HandPlan {
    static func checkIns(_ app: MacroApp, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroCheckInsScreen {
        try HandLog.decode(app.checkInsJSON(nowMillis: millis, zoneID: zone))
    }

    /// A tap on an answer, as Kotlin sends it: `choice` is the answer wanted, or nil to take it back.
    static func answer(
        _ app: MacroApp, _ question: String, _ choice: String?, on checkIn: String = checkInID(), action: String = UUID().uuidString,
        at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroPlanResult {
        let request = BridgeJSON.string(MacroWeekAnswer(action: action, checkIn: checkIn, question: question, choice: choice))
        return try HandLog.decode(app.answerWeekJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }
}

extension MacroCoreSuites {
    /// The week's check-in: the list under Plan, the three questions on it, and what weeks away come to. What the answers mean to a plan
    /// is NutritionEngine's (`ManagedDecisionTests`), as is what's said of them (`WeekQuestionTests`).
    @Suite("The week's check-in on Android")
    struct MacroWeekTests {
        static let now = HandLog.now
        static let sunday = HandLog.at(9, daysAgo: -6)
        static let answers = [("hunger", "aLot"), ("tiredness", "fine"), ("keepGoing", "yes")]

        private func date(_ millis: Int64) -> Date { MacroAppTests.date(millis) }

        /// Someone in a cut, whose page has just been read, which made the Monday's check-in.
        private func cutting(begun: Int = -14, path: String? = nil) throws -> MacroApp {
            let app = try HandPlan.cutting(begun: begun, path: path)
            _ = try HandPlan.checkIns(app)
            return app
        }

        private func stored(_ app: MacroApp, _ days: Int = 0) throws -> CheckIn {
            try #require(try PlanStored(app).checkIns(on: HandPlan.day(days)).last)
        }

        /// What the list has chosen for each question, on the one check-in it asks about.
        private func chosen(_ app: MacroApp, at millis: Int64 = now) throws -> [String?] {
            let asked = try HandPlan.checkIns(app, at: millis).rows.compactMap(\.questions)
            #expect(asked.count == 1)
            return try #require(asked.first).questions.map(\.chosen)
        }

        private func isOnToday(_ app: MacroApp) -> Bool { app.analysed?.analysis?.weekCheckIn != nil }

        // MARK: The list

        @Test func theLastEightAreListedNewestFirst() throws {
            var app = try HandPlan.cutting(begun: -49)
            var uneven = try stored(app, -14)
            uneven.kcal = 2_199.6
            uneven.updatedAt = date(Self.now - 1)
            try app.database.save([uneven, HandPlan.own(-6, plan: MacroTargets(kcal: 2_200, protein: 165, carbs: 230, fat: 68))])
            let page = try HandPlan.checkIns(app)
            #expect(page.rows.map(\.day) == [0, -6, -7, -14, -21, -28, -35, -42].map { HandPlan.day($0).iso } && page.more)
            #expect(page.rows.map(\.own) == [true, true, false, false, false, false, false, false], "a coach's numbers carry over")
            #expect(page.rows.dropFirst(3).first?.kcal == 2_200)
            let stored = try PlanStored(app).checkIns.suffix(8).reversed()
            #expect(page.rows.map(\.id) == stored.map(\.id.uuidString))
            #expect(page.rows.map(\.kcal) == stored.map { Int($0.kcal.rounded()) } && page.rows.map(\.reason) == stored.map(\.reason))
            let status = app.status(try HandLog.moment())
            #expect(page.revision == status.revision && page.analysis == status.analysis)
            #expect(page.maintenance == (try HandPlan.plan(app).maintenance) && page.maintenance != nil)

            app = try cutting()
            #expect(try HandPlan.checkIns(app).rows.count == 3 && !HandPlan.checkIns(app).more)
            app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(try HandPlan.checkIns(app) == MacroCheckInsScreen(revision: 0, analysis: 1, rows: [], more: false))
        }

        /// The questions are on the one that can be answered, and what was said is listed on the others.
        @Test func whatWasSaidIsOnTheOthers() throws {
            let app = try HandPlan.cutting()
            var last = try stored(app, -7)
            last.answers = WeekAnswers(hunger: .aLot, keepGoing: .yes)
            last.updatedAt = date(Self.now - 1)
            try app.database.save([last])
            _ = try HandPlan.checkIns(app)
            _ = try HandPlan.answer(app, "tiredness", "fine")
            let rows = try HandPlan.checkIns(app).rows
            #expect(rows.map(\.said) == [nil, "Hunger: A lot · Keep going: Yes", nil])
            let asked = try #require(rows.first?.questions)
            #expect(rows.dropFirst().allSatisfy { $0.questions == nil } && asked.checkIn == rows.first?.id)
            let expected = WeekQuestion.all(WeekAnswers(tiredness: .fine))
            #expect(asked.questions.map(\.id) == expected.map(\.id) && asked.questions.map(\.chosen) == [nil, "fine", nil])
            #expect(asked.questions.map(\.text) == expected.map(\.text) && asked.questions.map(\.spoken) == expected.map(\.spoken))
            #expect(asked.questions.map { $0.choices.map(\.id) } == expected.map { $0.choices.map(\.id) })
            #expect(asked.questions.map { $0.choices.map(\.label) } == expected.map { $0.choices.map(\.label) })
        }

        /// A gain doesn't ask, and nor does a cut that started today.
        @Test func onlyACutWithAWeekBehindItAsks() throws {
            let gaining = try HandPlan.gainingFast(own: false)
            let started = try HandPlan.app()
            _ = try HandPlan.start(started, try #require(try HandPlan.plan(started).recommendation).id)
            for app in [gaining, started] {
                let rows = try HandPlan.checkIns(app).rows
                let newest = try #require(rows.first)
                #expect(rows.allSatisfy { $0.questions == nil })
                let before = try PlanStored(app)
                #expect(try HandPlan.answer(app, "hunger", "aLot", on: newest.id).result == "changed")
                #expect(try PlanStored(app) == before)
            }
        }

        // MARK: Answering

        /// On the check-in at once, without waiting for an analysis, and there when the app is opened again.
        @Test func anAnswerIsThereAtOnceAndAfterARestart() throws {
            try MacroAppTests.withFolder { path in
                let app = try cutting(path: path)
                let before = try PlanStored(app)
                let analyses = app.analyses
                let revision = app.revision
                let result = try HandPlan.answer(app, "hunger", "aLot", at: Self.now + 1_000)
                #expect(result.result == "saved" && result.status.revision == revision + 1 && result.status.analysis == analyses)
                var expected = before
                expected.checkIns[expected.checkIns.count - 1].answers = WeekAnswers(hunger: .aLot)
                expected.checkIns[expected.checkIns.count - 1].updatedAt = date(Self.now + 1_000)
                #expect(try PlanStored(app) == expected, "on the check-in, and nothing else")
                #expect(try chosen(app, at: Self.now + 2_000) == ["aLot", nil, nil] && isOnToday(app))
                let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try chosen(next, at: Self.now + 3_000) == ["aLot", nil, nil])
            }
        }

        @Test func theThirdAnswerPutsItAway() throws {
            let app = try cutting()
            for (question, choice) in Self.answers {
                #expect(isOnToday(app) && app.records?.settings.checkInPutAway == nil)
                #expect(try HandPlan.answer(app, question, choice).result == "saved")
                _ = try HandPlan.checkIns(app)
            }
            #expect(!isOnToday(app) && app.records?.settings.checkInPutAway == HandPlan.day(0))
            #expect(try chosen(app) == ["aLot", "fine", "yes"], "and it can still be changed under Plan")
            // Changed there, it stays put away, with nothing more to save for that.
            let settings = try PlanStored(app).settings
            #expect(try HandPlan.answer(app, "hunger", "some").result == "saved")
            #expect(try chosen(app) == ["some", "fine", "yes"] && PlanStored(app).settings == settings && !isOnToday(app))
        }

        @Test func takingOneBackLeavesTheOthers() throws {
            let app = try cutting()
            for (question, choice) in Self.answers.dropLast() { _ = try HandPlan.answer(app, question, choice) }
            #expect(try HandPlan.answer(app, "hunger", nil).result == "saved")
            #expect(try chosen(app) == [nil, "fine", nil] && isOnToday(app))
            #expect(try HandPlan.answer(app, "hunger", nil).result == "nothing", "there's none to take back")
        }

        /// It's the answer wanted, not the chip tapped: the second tap doesn't take it back.
        @Test func anAnswerSentTwiceStays() throws {
            let app = try cutting()
            let action = UUID().uuidString
            #expect(try HandPlan.answer(app, "hunger", "aLot", action: action).result == "saved")
            let stored = try PlanStored(app)
            #expect(try HandPlan.answer(app, "hunger", "aLot", action: action).result == "saved")
            #expect(try HandPlan.answer(app, "hunger", "aLot").result == "nothing")
            #expect(try PlanStored(app) == stored && chosen(app) == ["aLot", nil, nil])
        }

        /// Its id is one answer's, and neither refusal says what the answer was: it ends in the log.
        @Test func anAnswerThereIsntIsRefusedWithoutBeingSaid() throws {
            let app = try cutting()
            let action = UUID().uuidString
            _ = try HandPlan.answer(app, "hunger", "aLot", action: action)
            let stored = try PlanStored(app)
            for (question, choice, sent) in [
                ("hunger", "allTheTime", action), ("hunger", nil, action), ("tiredness", "aLot", UUID().uuidString),
                ("mood", "aLot", UUID().uuidString), ("mood", nil, UUID().uuidString),
            ] {
                let error = #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, question, choice, action: sent) }
                let said = String(describing: error)
                #expect(!said.contains("aLot") && !said.contains("allTheTime"), "\(said)")
            }
            // The same of an answer that's half saved, tried again as another.
            _ = try HandPlan.answer(app, "tiredness", "wipedOut")
            app.breakWrites(of: MacroSettings.self)
            let third = UUID().uuidString
            #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "keepGoing", "no", action: third) }
            let error = #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "hunger", "notReally", action: third) }
            #expect(!String(describing: error).contains("notReally") && !String(describing: error).contains("keepGoing"))
            #expect(try PlanStored(app).checkIns.count == stored.checkIns.count)
        }

        /// On Sunday the week that's ending is answered on the check-in made for the next, in the zone the phone is in.
        @Test(arguments: [HandLog.newYork, "Pacific/Kiritimati"]) func onSundayTheyGoOnNextWeeks(zone: String) throws {
            let app = try cutting()
            _ = try HandPlan.answer(app, "hunger", "some")
            let sunday = zone == HandLog.newYork ? Self.sunday : HandLog.at(12, daysAgo: -5)
            #expect(try HandLog.moment(sunday, zone: zone).today == HandPlan.day(6))
            let asked = try #require(try HandPlan.checkIns(app, at: sunday, zone: zone).rows.first?.questions)
            #expect(asked.checkIn == HandPlan.checkInID(7) && asked.questions.allSatisfy { $0.chosen == nil })
            #expect(try HandPlan.answer(app, "hunger", "allTheTime", on: asked.checkIn, at: sunday, zone: zone).result == "saved")
            #expect(try stored(app, 7).answers == WeekAnswers(hunger: .allTheTime) && stored(app).answers == WeekAnswers(hunger: .some))
        }

        /// Tapped as the new one is made, whether or not the page has read it: it doesn't go on the new one instead.
        @Test(arguments: [false, true]) func lastWeeksCantBeAnsweredOnceThisWeeksIsMade(readSince: Bool) throws {
            let app = try cutting()
            if readSince { _ = try HandPlan.checkIns(app, at: Self.sunday) }
            #expect(try HandPlan.answer(app, "hunger", "aLot", at: Self.sunday).result == "changed")
            #expect(try stored(app).answers == nil && stored(app, 7).answers == nil)
            #expect(try HandPlan.answer(app, "hunger", "aLot", on: UUID().uuidString, at: Self.sunday).result == "changed")
        }

        @Test func anAnswerGoesPastACopyStampedAhead() throws {
            let app = try cutting()
            var ahead = try stored(app)
            ahead.updatedAt = date(Self.now + 2 * HandLog.hour)
            ahead.answers = WeekAnswers(tiredness: .tired)
            try app.database.save([ahead])
            #expect(try HandPlan.answer(app, "hunger", "aLot").result == "saved")
            let after = try stored(app)
            #expect(after.answers == WeekAnswers(hunger: .aLot, tiredness: .tired), "beside what the store has, not what was read before")
            #expect(after.updatedAt.wholeMilliseconds == ahead.updatedAt.wholeMilliseconds + 1)
        }

        // MARK: What an answer does to the plan

        /// "No", three weeks from the next decision: a week at maintenance from today. It's on the plan by the time the page has read
        /// itself again, which the answer's marks have it do.
        @Test func aNoIsInThePlanThePageReadsNext() throws {
            let app = try cutting(begun: -7)
            let before = try HandPlan.plan(app)
            let result = try HandPlan.answer(app, "keepGoing", "no", at: Self.now + 1_000)
            #expect(result.status.revision > before.revision)
            #expect(try PlanStored(app).plans.first?.breakWeek == nil, "not in the call: the answer doesn't wait for it")
            let after = try HandPlan.plan(app, at: Self.now + 2_000)
            #expect(try PlanStored(app).plans.first?.breakWeek == DayRange(HandPlan.day(0), HandPlan.day(6)))
            let (held, now) = (try #require(before.targets?.kcal), try #require(after.targets?.kcal))
            #expect(now > held && after.targets?.note?.hasPrefix("A week at maintenance") == true, "today's targets are up at maintenance")
            #expect(after.revision > result.status.revision && after.analysis > before.analysis)
        }

        // MARK: Failures

        /// The answer is on the check-in, and the check-in isn't put away.
        @Test(arguments: [false, true]) func aThirdAnswerThatFailedHalfWayIsPutAway(readSince: Bool) throws {
            let app = try cutting()
            for (question, choice) in Self.answers.dropLast() { _ = try HandPlan.answer(app, question, choice) }
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "keepGoing", "yes", action: action) }
            app.mend()
            #expect(try stored(app).answers?.complete == true)
            if readSince { #expect(try chosen(app) == ["aLot", "fine", "yes"] && isOnToday(app)) }
            #expect(try HandPlan.answer(app, "keepGoing", "yes", action: action, at: Self.now + 60_000).result == "saved")
            _ = try HandPlan.checkIns(app, at: Self.now + 60_000)
            #expect(!isOnToday(app) && app.records?.settings.checkInPutAway == HandPlan.day(0) && app.unfinished.isEmpty)
        }

        /// Between the tries they took one back, so there's a question still open on it.
        @Test func oneTakenBackBetweenTheTriesKeepsItOnToday() throws {
            let app = try cutting()
            for (question, choice) in Self.answers.dropLast() { _ = try HandPlan.answer(app, question, choice) }
            let action = UUID().uuidString
            app.breakWrites(of: MacroSettings.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "keepGoing", "yes", action: action) }
            app.mend()
            #expect(try HandPlan.answer(app, "hunger", nil).result == "saved")
            #expect(try HandPlan.answer(app, "keepGoing", "yes", action: action).result == "saved")
            #expect(try chosen(app) == [nil, "fine", "yes"] && isOnToday(app) && app.records?.settings.checkInPutAway == nil)
        }

        @Test func anAnswerThatFailedIsntThere() throws {
            let app = try cutting()
            let before = try PlanStored(app)
            let action = UUID().uuidString
            app.breakWrites(of: CheckIn.self)
            #expect(throws: MacroCoreError.self) { try HandPlan.answer(app, "hunger", "aLot", action: action) }
            #expect(try PlanStored(app) == before && chosen(app) == [nil, nil, nil] && app.unfinished.isEmpty)
            app.mend()
            // Tried again on Sunday, it's for a check-in that's over.
            #expect(try HandPlan.answer(app, "hunger", "aLot", action: action, at: Self.sunday).result == "changed")
            #expect(try HandPlan.answer(app, "hunger", "aLot", on: HandPlan.checkInID(7), at: Self.sunday).result == "saved")
        }

        // MARK: Weeks away

        /// One check-in on the day the app is opened, and the next on the Monday nearest a week on. The weeks between have none.
        @Test func threeWeeksAwayMakesOneCheckIn() throws {
            let app = try cutting()
            // Three weeks and three days after the Monday's.
            let thursday = HandLog.at(9, daysAgo: -24)
            let page = try HandPlan.checkIns(app, at: thursday)
            #expect(page.rows.map(\.day) == [24, 0, -7, -14].map { HandPlan.day($0).iso })
            #expect(page.rows.first?.questions?.checkIn == page.rows.first?.id, "it asks about the time away")
            let next = try #require(try HandPlan.plan(app, at: thursday).nextCheckIn)
            #expect(next.day == HandPlan.day(27).iso || next.day == HandPlan.day(28).iso, "\(next.day)")
            #expect(try HandPlan.checkIns(app, at: thursday + 2 * MacroAppTests.day).rows.count == 4)
            #expect(try HandPlan.checkIns(app, at: thursday + 3 * MacroAppTests.day).rows.first?.day == HandPlan.day(28).iso)
        }

        /// The fifth week of the cut went by with the app closed. Nothing decides it afterwards, and the cut runs on by its dates.
        @Test func aDecisionWeekThatPassedIsntDecided() throws {
            let app = try cutting()
            let phases = try PlanStored(app).plans.first?.phases
            for days in [22, 25] {
                let page = try HandPlan.plan(app, at: HandLog.at(9, daysAgo: -Int(days)))
                #expect(page.decision == nil && page.phase?.label == "Cut")
            }
            let plan = try #require(try PlanStored(app).plans.first)
            #expect(plan.decision == nil && plan.phases.map(\.end) == phases?.map(\.end))
            // Opened in that week, it would have been.
            let open = try cutting()
            #expect(try HandPlan.plan(open, at: HandLog.at(9, daysAgo: -15)).decision != nil)
        }

        @Test func readingTwiceSavesOnce() throws {
            let app = try HandPlan.cutting()
            let first = try HandPlan.checkIns(app)
            let stored = try PlanStored(app)
            #expect(stored.checkIns.count == 3)
            #expect(try HandPlan.checkIns(app, at: Self.now + 60_000) == first)
            _ = try HandPlan.plan(app, at: Self.now + 120_000)
            _ = try HandLog.settle(app, at: Self.now + 180_000)
            #expect(try PlanStored(app) == stored && app.revision == first.revision)
        }
    }
}
