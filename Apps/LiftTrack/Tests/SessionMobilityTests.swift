import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// A session's mobility test through the app model: taken, saved with the session, counted in Agility
/// and gone with it, and what each screen shows of it.
@MainActor
@Suite("A session's mobility test")
struct SessionMobilityTests {
    /// Today's session started, everything before its test skipped.
    private func atTheTest(_ model: AppModel) throws -> (item: Int, test: MobilityTest) {
        model.start(try #require(model.plan()))
        let live = try #require(model.live)
        let index = try #require(live.items.firstIndex { $0.mobilityTest != nil }, "an hour's session has a test")
        for item in 0..<index { model.update { $0.skip(item: item) } }
        try #require(model.live?.current?.item == index)
        return (index, try #require(live.items[index].mobilityTest))
    }

    @Test("logged in a session, it counts in Agility, shows with the session and goes when the session does")
    func countsAndGoes() throws {
        let app = TestApp()
        let model = app.onboarded()
        #expect(model.analysis?.agility.score == nil)
        let (item, test) = try atTheTest(model)
        let value: Double = test.measure == .seconds ? 30 : 2
        model.update { $0.logMobility(item: item, value: value, painful: false) }
        #expect(model.live?.items[item].isDone == true)
        model.finish(feedback: nil)

        let record = try #require(model.sessions.last)
        #expect(record.tests.map(\.test) == [test] && record.tests.first?.value == value && record.tests.first?.day == model.today)
        #expect(model.analysis?.agility.counted[test]?.value == value)
        #expect(model.mobility.isEmpty, "kept once, with the session")
        let published = try #require(app.shared.read(.summary(.liftTrack)))
        #expect(published.mobility.map(\.test) == [test])
        // A relaunch reads it back.
        #expect(app.model().analysis?.agility.counted[test]?.value == value)

        model.delete(session: record.id)
        #expect(model.analysis?.agility.counted[test] == nil)
    }

    @Test("skipped, it records nothing")
    func skipped() throws {
        let model = TestApp().onboarded()
        _ = try atTheTest(model)
        model.skipMobility()
        #expect(model.live?.items.allSatisfy { $0.mobility == nil } == true)
        #expect(model.analysis?.agility.score == nil)
    }

    @Test("the dock's draft is the test in front, kept while the same set is on screen and after Undo")
    func draft() throws {
        let model = TestApp().onboarded()
        let (item, test) = try atTheTest(model)
        let draft = SetDraft()
        draft.prepare(item: item, set: 0, model: model)
        #expect(draft.testDraft == MobilityTestDraft(test))
        if test.measure == .seconds {
            draft.testDraft.clock.start(now: Date(timeIntervalSinceNow: -20))
            draft.testDraft.clock.stop(now: Date())
        } else {
            draft.testDraft.rating = 1
        }
        draft.testDraft.painful = true
        let taken = draft.testDraft
        draft.prepare(item: item, set: 0, model: model)
        #expect(draft.testDraft == taken)
        model.update { $0.logMobility(item: item, value: taken.value ?? 0, painful: taken.painful) }
        draft.prepare(item: item + 1, set: 0, model: model)
        draft.undo(model: model)
        draft.prepare(item: item, set: 0, model: model)
        #expect(draft.testDraft == taken && model.live?.items[item].mobility == nil && model.live?.current?.item == item)
    }

    #if os(iOS)
    @Test("the Lock Screen names it, with no sets and reps")
    func lockScreen() throws {
        let model = TestApp().onboarded()
        let (_, test) = try atTheTest(model)
        let live = try #require(model.live)
        let content = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg)
        #expect(content.exercise == test.label && content.detail == "Mobility test")
    }
    #endif

    @Test("Plan's day has the mobility the session will")
    func planAgrees() throws {
        let model = TestApp().onboarded()
        let next = try #require(model.analysis?.next)
        let shown = try #require(model.inSessionOrder(next.day, minutes: next.mesocycle.minutesPerSession).blocks.first { $0.kind == .cooldown })
        let planned = try #require(model.plan()).items.filter { $0.block == .cooldown }
        #expect(shown.slots.map(\.exerciseID) == planned.map(\.exerciseID))
        #expect(shown.slots.filter { MobilityTest(exerciseID: $0.exerciseID) != nil }.count == 1)
    }

    @Test("a result says its pain, and why one that hurt can't be saved without a result")
    func words() {
        let day = Day(year: 2026, month: 12, day: 14)
        #expect(Format.mobility(MobilityResult(test: .hip9090, day: day, value: 3)) == "Clean")
        #expect(Format.mobility(MobilityResult(test: .deepSquatHold, day: day, value: 35, painful: true)) == "35 s · it hurt")
        #expect(Format.painNeedsResult(.toeTouch).contains("Knees") && Format.painNeedsResult(.deepSquatHold).contains("second"))
    }
}
