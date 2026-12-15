import ExerciseLibrary
import Foundation
import LiftEngine
import SwiftUI
import SystemCore
import Testing

@testable import LiftTrack

/// A cardio piece through the app: what it asks for, its clock and numbers in the session's draft, the log that's kept,
/// and what the next session asks because of it.
@MainActor
@Suite("Cardio")
struct CardioTests {
    private static let stairs = "stairmaster-zone-2"

    /// An hour's program with twenty minutes on the stairs every day, done once last week by a version that logged only
    /// the minutes.
    private func model(_ app: TestApp = TestApp()) throws -> AppModel {
        let model = app.onboarded()
        var block = try #require(model.currentMesocycle)
        let spec = try #require(model.catalog.resolve(Self.stairs).conditioning)
        for d in block.days.indices {
            for b in block.days[d].blocks.indices where block.days[d].blocks[b].kind == .conditioning {
                block.days[d].blocks[b].minutes = 20
                block.days[d].blocks[b].slots[0].exerciseID = Self.stairs
                block.days[d].blocks[b].slots[0].seconds = 20 * 60
                block.days[d].blocks[b].slots[0].conditioning = ConditioningPlan(
                    minutes: 20, zones: spec.zones, style: spec.style, workSeconds: spec.workSeconds, restSeconds: spec.restSeconds)
            }
        }
        model.save(block)
        let start = Day.today.adding(days: -7).date().addingTimeInterval(12 * 3600)
        model.keep(
            SessionRecord(
                start: start, end: start.addingTimeInterval(3600), title: "Before", planned: false,
                conditioning: [ConditioningLog(exerciseID: Self.stairs, minutes: 20, zone: 2)]))
        return model
    }

    /// The running session in front of its cardio, with the draft the dock has for it.
    private func atTheCardio(_ model: AppModel) throws -> (item: Int, draft: SetDraft) {
        model.start(try #require(model.plan()))
        model.update { live in
            for index in live.items.indices where live.items[index].plan.conditioning == nil { live.skip(item: index, now: Date()) }
            live.endRest(now: Date())
        }
        let current = try #require(model.live?.current)
        let draft = SetDraft()
        draft.prepare(item: current.item, set: current.set, model: model)
        return (current.item, draft)
    }

    private func nextTarget(_ model: AppModel) throws -> CardioTarget {
        let plan = try #require(model.plan())
        return try #require(plan.items.compactMap(\.conditioning?.target).first)
    }

    @Test("Minutes alone ask for a baseline, and its numbers for a target to beat")
    func baselineThenProgress() throws {
        let model = try model()
        let (item, draft) = try atTheCardio(model)
        #expect(model.live?.items[item].plan.conditioning?.target?.kind == .baseline)

        // Twenty minutes on the clock: the time is filled in, and the two numbers are asked for.
        let end = Date()
        draft.startCardio(item: item, model: model, now: end.addingTimeInterval(-20 * 60))
        draft.finishCardio(item: item, model: model, now: end)
        let blank = try #require(draft.cardio)
        #expect(blank.stage == .confirming && blank.needsNumbers && blank.number(.minutes) == "20")
        #expect(blank.value(.intensity) == nil && blank.value(.amount) == nil)

        let level = draft.cardio?.type("7", .intensity)
        let floors = draft.cardio?.type("80", .amount)
        #expect(level == true && floors == true)
        draft.rateCardio(.orange, item: item, model: model, now: end.addingTimeInterval(20))
        let log = try #require(model.live?.items[item].conditioning)
        #expect(log.numbers == CardioNumbers(intensity: 7, amount: 80) && log.rating == .orange && log.minutes == 20)
        #expect(
            Format.cardioDone(log, exercise: model.catalog.resolve(Self.stairs), distance: model.units.distance)
                == "Done: level 7 · 80 floors · 20 min")

        model.finish(feedback: nil)
        let target = try nextTarget(model)
        let asked = try #require(target.numbers)
        #expect(target.kind == .progress)
        #expect(asked.amount > 80 || asked.intensity > 7)

        let state = try #require(model.state)
        let cardio = try #require(Export.tables(state).first { $0.name == "cardio" })
        let rows = cardio.rows.map { Dictionary(uniqueKeysWithValues: zip(cardio.header, $0)) }
        #expect(rows.count == 2)
        #expect(rows.contains { $0["exercise_id"] == Self.stairs && $0["intensity"] == "7" && $0["amount"] == "80" && $0["rating"] == "Just right" })
    }

    /// Level 7 and 80 floors, rated just right, a minute after Done.
    private func logTheBaseline(_ model: AppModel, _ item: Int, _ draft: SetDraft, done: Date = Date()) {
        draft.finishCardio(item: item, model: model, now: done)
        _ = draft.cardio?.type("7", .intensity)
        _ = draft.cardio?.type("80", .amount)
        draft.rateCardio(.orange, item: item, model: model, now: done.addingTimeInterval(60))
    }

    @Test("Didn't finish asks how far, and logs the amount it got to")
    func didntFinish() throws {
        let model = try model()
        let (first, baseline) = try atTheCardio(model)
        logTheBaseline(model, first, baseline)
        model.finish(feedback: nil)

        model.start(try #require(model.plan()))
        let item = try #require(model.live?.items.firstIndex { $0.plan.conditioning != nil })
        let asked = try #require(model.live?.items[item].plan.conditioning?.target?.numbers)
        let draft = SetDraft()
        draft.prepare(item: item, set: 0, model: model)
        let done = Date()
        draft.finishCardio(item: item, model: model, now: done)
        // The amount is still the one asked for, so it can't be what was done.
        draft.rateCardio(.red, item: item, model: model, now: done.addingTimeInterval(10))
        #expect(draft.cardio?.stage == .howFar && model.live?.items[item].conditioning == nil)
        _ = draft.cardio?.type("60", .amount)
        draft.logHowFar(item: item, model: model, now: done.addingTimeInterval(20))
        let log = try #require(model.live?.items[item].conditioning)
        #expect(log.rating == .red && log.numbers?.amount == 60 && log.asked == asked)
    }

    /// Through the sheet's own save. The numbers are the ones on the screen, and what was measured stays.
    @Test("A finished piece is put right, and the next one works from that")
    func correcting() throws {
        let model = try model()
        let (item, draft) = try atTheCardio(model)
        #expect(model.live?.canCorrectConditioning(item: item) == false)
        logTheBaseline(model, item, draft)
        let live = try #require(model.live)
        #expect(live.canCorrectConditioning(item: item))

        var correction = try #require(
            CardioDraft.correcting(live.items[item], exercise: model.catalog.resolve(Self.stairs), distance: model.units.distance))
        #expect(correction.rated == .orange)
        let typed = correction.type("95", .amount)
        #expect(typed)
        model.correctCardio(correction, rating: .green, item: item)
        let log = try #require(model.live?.items[item].conditioning)
        #expect(log.numbers == CardioNumbers(intensity: 7, amount: 95) && log.rating == .green && log.minutes == 20)

        model.finish(feedback: nil)
        let asked = try #require(try nextTarget(model).numbers)
        #expect(asked.amount > 95 || asked.intensity > 7)
    }

    #if os(iOS)
    /// It's one set of its minutes, which says nothing on the machine: the words are the engine's (`LiveItem.upNow`), and have
    /// no target after them to be set large.
    @Test("The Lock Screen says what a cardio piece asks for")
    func lockScreen() throws {
        let model = try model()
        let (item, _) = try atTheCardio(model)
        let live = try #require(model.live)
        let plan = try #require(live.items[item].plan.conditioning)
        let content = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg)
        #expect(content.detail == "\(plan.minutes) minutes at a level you can hold" && content.short == "\(plan.minutes) min")
        #expect(SetLine(content.detail).label == content.detail && SetLine(content.detail).target == nil)
    }
    #endif

    // MARK: The clock

    @Test("The clock goes on with the session minimised, and after the app was killed")
    func stillRunning() throws {
        let app = TestApp()
        let model = try model(app)
        let (item, draft) = try atTheCardio(model)
        let start = Date().addingTimeInterval(-600)
        draft.startCardio(item: item, model: model, now: start)

        // The session's screen opened again makes a new draft; a relaunch, a new model too.
        for reopened in [model, app.model()] {
            let again = SetDraft()
            again.prepare(item: item, set: 0, model: reopened)
            let cardio = try #require(again.cardio)
            #expect(cardio.stage == .running && abs(cardio.started?.timeIntervalSince(start) ?? 99) < 0.01)
        }

        // Left at "How did it go?", it's the time it was at Done.
        draft.finishCardio(item: item, model: model, now: start.addingTimeInterval(480))
        let after = SetDraft()
        after.prepare(item: item, set: 0, model: app.model())
        #expect(after.cardio?.stage == .confirming && after.cardio?.number(.minutes) == "8")
        // Logged, there's none to come back to.
        draft.rateCardio(.orange, item: item, model: model, now: start.addingTimeInterval(500))
        #expect(model.live?.items[item].cardioStarted == nil && model.live?.items[item].conditioning?.seconds == 480)
    }

    /// All there was of the session, left at "How did it go?": finished from there, or closed at the next launch after six
    /// hours. Nobody said how it went, so the next session asks what this one did.
    @Test("A piece that's done and not rated is kept when the session ends", arguments: [false, true])
    func endedWithoutARating(_ leftOpen: Bool) throws {
        let app = TestApp()
        let model = try model(app)
        let (item, draft) = try atTheCardio(model)
        let asked = try #require(model.live?.items[item].plan.conditioning?.target)
        let start = Date().addingTimeInterval(leftOpen ? -8 * 3600 : -1800)
        let done = start.addingTimeInterval(900)
        model.update { $0.startedAt = start.addingTimeInterval(-60) }
        draft.startCardio(item: item, model: model, now: start)
        draft.finishCardio(item: item, model: model, now: done)
        let after = leftOpen ? app.model() : model
        if !leftOpen { model.finish(feedback: nil) }

        #expect(after.live == nil)
        let record = try #require(after.finished)
        #expect(after.sessions.contains { $0.id == record.id })
        if leftOpen { #expect(abs(record.end.timeIntervalSince(done)) < 0.01) }
        let log = try #require(record.conditioning.first)
        #expect(record.conditioning.count == 1 && log.minutes == 15 && log.numbers == nil && log.rating == nil)
        #expect(try nextTarget(after).numbers == asked.numbers && nextTarget(after).kind == asked.kind)
    }

    @Test("Start tapped twice is still running, and Keep going takes back a Done")
    func startTwiceAndKeepGoing() throws {
        let model = try model()
        let (item, draft) = try atTheCardio(model)
        let start = Date().addingTimeInterval(-1200)
        draft.startCardio(item: item, model: model, now: start)
        // The second tap lands on Done, which comes up where Start was.
        draft.finishCardio(item: item, model: model, now: start.addingTimeInterval(0.2))
        #expect(draft.cardio?.stage == .running && model.live?.items[item].cardioEnded == nil)

        draft.finishCardio(item: item, model: model, now: start.addingTimeInterval(300))
        #expect(draft.cardio?.stage == .confirming && model.live?.items[item].cardioEnded != nil)
        draft.keepCardioGoing(item: item, model: model, now: start.addingTimeInterval(310))
        #expect(draft.cardio?.stage == .running && model.live?.items[item].cardioStarted == start && model.live?.items[item].cardioEnded == nil)
        draft.finishCardio(item: item, model: model, now: start.addingTimeInterval(900))
        #expect(draft.cardio?.number(.minutes) == "15")
    }

    @Test("A set of something else puts a running clock away, here and on the screen")
    func somethingElseMeanwhile() throws {
        let model = try model()
        let (item, draft) = try atTheCardio(model)
        let start = Date().addingTimeInterval(-1200)
        draft.startCardio(item: item, model: model, now: start)
        let lift = try #require(model.live?.items.firstIndex { $0.plan.isStrength })
        let environment = try #require(model.environment)
        model.update {
            $0.log(item: lift, set: 0, reps: 5, loadKg: 60, rating: .orange, environment: environment, now: start.addingTimeInterval(600))
        }
        // What the logger does when it comes up again, or sees the clock change.
        draft.prepare(item: item, set: 0, model: model)
        #expect(model.live?.items[item].cardioStarted == nil && draft.cardio?.stage == .ready)
    }

    @Test("Five minutes with the numbers isn't five minutes of cardio, and only the clock's heart rate counts")
    func heartRateAndTheWait() throws {
        let model = try model()
        let (item, draft) = try atTheCardio(model)
        let start = Date().addingTimeInterval(-1800)
        let done = start.addingTimeInterval(900)
        let zones = model.heartRateZones
        func measured(_ bpm: Double, at date: Date) { model.update { $0.record(heartRate: bpm, zones: zones, now: date) } }
        measured(90, at: start.addingTimeInterval(-60))
        draft.startCardio(item: item, model: model, now: start)
        measured(140, at: start.addingTimeInterval(300))
        draft.finishCardio(item: item, model: model, now: done)
        measured(100, at: done.addingTimeInterval(120))
        draft.rateCardio(.orange, item: item, model: model, now: done.addingTimeInterval(300))

        let live = try #require(model.live)
        let log = try #require(live.items[item].conditioning)
        #expect(log.averageHeartRate == 140 && log.minutes == 15)
        #expect(Array(log.zoneMinutes.keys) == [zones.zone(for: 140)])
        #expect(live.items[item].sets[0].logged?.date == done && live.updatedAt == done.addingTimeInterval(300))
    }

    @Test("A second tap logs nothing")
    func aSecondTap() throws {
        let model = try model()
        let (item, draft) = try atTheCardio(model)
        let done = Date()
        // Done tapped twice: the second lands on a rating.
        draft.finishCardio(item: item, model: model, now: done)
        draft.rateCardio(.orange, item: item, model: model, now: done.addingTimeInterval(0.2))
        #expect(model.live?.items[item].conditioning == nil && draft.cardio?.stage == .confirming)
        draft.rateCardio(.orange, item: item, model: model, now: done.addingTimeInterval(3))
        #expect(model.live?.items[item].conditioning?.rating == .orange)
    }

    /// The entry still on the screen when the Watch skips its piece, or swaps the machine: the session would take either, the
    /// second with the old machine's numbers on the new one.
    @Test("A rating for a piece that's gone meanwhile logs nothing")
    func aRatingTooLate() throws {
        for swapped in [false, true] {
            let model = try model()
            let (item, draft) = try atTheCardio(model)
            let done = Date()
            draft.finishCardio(item: item, model: model, now: done)
            _ = draft.cardio?.type("7", .intensity)
            _ = draft.cardio?.type("80", .amount)
            if swapped {
                let environment = try #require(model.environment)
                let bike = model.catalog.resolve("bike-zone-2")
                model.update { $0.swap(item: item, to: bike, environment: environment, now: done.addingTimeInterval(5)) }
            } else {
                model.update { $0.skip(item: item, now: done.addingTimeInterval(5)) }
            }
            let gone = try #require(model.live)
            draft.rateCardio(.orange, item: item, model: model, now: done.addingTimeInterval(10))
            #expect(model.live == gone && gone.items[item].conditioning == nil, "swapped: \(swapped)")
        }
    }

    // MARK: The sizes

    #if os(iOS)
    private static let sizes: [DynamicTypeSize] = [
        .large, .xxxLarge, .accessibility1, .accessibility2, .accessibility3, .accessibility4, .accessibility5,
    ]

    private func height(_ view: some View, width: CGFloat, _ size: DynamicTypeSize) -> CGFloat {
        UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: CGSize(width: width, height: 5000)).height
    }

    /// A first time on every machine, whose line about what to note is the dock's longest, at each text size. An incline
    /// piece has the most to fill in, and its numbers scroll so the ratings under them don't leave the screen.
    @Test("The dock fits a small phone at every text size")
    func dockFits() throws {
        let model = TestApp().onboarded()
        for exercise in model.catalog.all where exercise.conditioning?.progression != nil {
            let plan = CardioProgression.plan(for: exercise, slice: 20, window: 10...20, easy: false, logs: [], distance: .km)
            let start = Date()
            let ready = CardioDraft(setID: UUID(), plan: plan, exercise: exercise, distance: .km)
            var running = ready
            running.start(now: start)
            var confirming = running
            confirming.finish(now: start.addingTimeInterval(900))
            #expect(confirming.stage == .confirming && confirming.needsNumbers)
            for entry in [ready, running, confirming] {
                let draft = SetDraft()
                draft.cardio = entry
                let dock = CardioControls(itemIndex: 0, setID: entry.setID, plan: plan).sessionDock().environment(model).environment(draft)
                for size in Self.sizes {
                    let height = height(dock, width: 359, size)
                    // An 812-point phone less its safe areas and the session's bar.
                    #expect(height > 100 && height < 620, "\(exercise.id), \(entry.stage), \(size)")
                }
            }
            // The first number is whole under the question, where they scroll.
            for size in Self.sizes where size.isAccessibilitySize {
                let first = VStack(alignment: .leading, spacing: 12) {
                    SectionEyebrow("How did it go?")
                    CardioField(draft: .constant(confirming), field: .intensity, screen: "test")
                }
                #expect(height(first, width: 327, size) < CardioControls.scrollHeight, "\(exercise.id), \(size)")
            }
        }
    }

    @Test("The correction opens tall enough to show how it went")
    func correctionShowsTheRatings() throws {
        let model = TestApp().onboarded()
        for exercise in model.catalog.all where exercise.conditioning?.progression != nil {
            let plan = CardioProgression.plan(for: exercise, slice: 20, window: 10...20, easy: false, logs: [], distance: .km)
            var entry = CardioDraft(setID: UUID(), plan: plan, exercise: exercise, distance: .km)
            entry.finish(now: Date())
            let form = CorrectCardioForm(name: exercise.name, draft: .constant(entry), rating: .constant(.orange))
            let bars = VStack(spacing: 0) {
                SheetBar(label: "Cancel", identifier: "test.cancel") {}
                SheetFoot { Button("Save") {}.primaryAction() }
            }
            #expect(height(form, width: 375, .large) + height(bars, width: 375, .large) <= CorrectCardioSheet.height, "\(exercise.id)")
        }
    }
    #endif
}
