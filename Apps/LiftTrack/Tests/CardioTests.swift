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
    private func model() throws -> AppModel {
        let model = TestApp().onboarded()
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
        draft.cardio?.start(now: end.addingTimeInterval(-20 * 60))
        draft.cardio?.finish(now: end)
        let blank = try #require(draft.cardio)
        #expect(blank.stage == .confirming && blank.needsNumbers && blank.number(.minutes) == "20")
        #expect(blank.value(.intensity) == nil && blank.value(.amount) == nil)

        let level = draft.cardio?.type("7", .intensity)
        let floors = draft.cardio?.type("80", .amount)
        #expect(level == true && floors == true)
        draft.rateCardio(.orange, item: item, model: model)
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

    @Test("Didn't finish asks how far, and logs the amount it got to")
    func didntFinish() throws {
        let model = try model()
        let (first, baseline) = try atTheCardio(model)
        baseline.cardio?.finish(now: Date())
        _ = baseline.cardio?.type("7", .intensity)
        _ = baseline.cardio?.type("80", .amount)
        baseline.rateCardio(.orange, item: first, model: model)
        model.finish(feedback: nil)

        model.start(try #require(model.plan()))
        let item = try #require(model.live?.items.firstIndex { $0.plan.conditioning != nil })
        let asked = try #require(model.live?.items[item].plan.conditioning?.target?.numbers)
        let draft = SetDraft()
        draft.prepare(item: item, set: 0, model: model)
        draft.cardio?.finish(now: Date())
        // The amount is still the one asked for, so it can't be what was done.
        draft.rateCardio(.red, item: item, model: model)
        #expect(draft.cardio?.stage == .howFar && model.live?.items[item].conditioning == nil)
        _ = draft.cardio?.type("60", .amount)
        draft.logHowFar(item: item, model: model)
        let log = try #require(model.live?.items[item].conditioning)
        #expect(log.rating == .red && log.numbers?.amount == 60 && log.asked == asked)
    }

    @Test("A finished piece is put right, and the next one works from that")
    func correcting() throws {
        let model = try model()
        let (item, draft) = try atTheCardio(model)
        #expect(model.live?.canCorrectConditioning(item: item) == false)
        draft.cardio?.finish(now: Date())
        _ = draft.cardio?.type("7", .intensity)
        _ = draft.cardio?.type("80", .amount)
        draft.rateCardio(.orange, item: item, model: model)
        let live = try #require(model.live)
        #expect(live.canCorrectConditioning(item: item))

        var correction = try #require(
            CardioDraft.correcting(live.items[item], exercise: model.catalog.resolve(Self.stairs), distance: model.units.distance))
        #expect(correction.rated == .orange)
        let typed = correction.type("95", .amount)
        let corrected = correction.rate(.orange)
        let logged = try #require(corrected)
        #expect(typed)
        model.update { $0.correctConditioning(item: item, minutes: logged.minutes, result: logged.result) }
        #expect(model.live?.items[item].conditioning?.numbers?.amount == 95)

        model.finish(feedback: nil)
        let asked = try #require(try nextTarget(model).numbers)
        #expect(asked.amount > 95 || asked.intensity > 7)
    }

    #if os(iOS)
    /// The numbers scroll so the ratings under them don't leave the screen: an incline piece has the most to fill in.
    @Test("Confirming fits a small phone at the largest text size")
    func confirmingFits() throws {
        let model = TestApp().onboarded()
        let exercise = model.catalog.resolve("treadmill-incline-walk")
        let plan = CardioProgression.plan(for: exercise, slice: 20, window: 10...20, easy: false, logs: [], distance: .km)
        var entry = CardioDraft(setID: UUID(), plan: plan, exercise: exercise, distance: .km)
        entry.finish(now: Date())
        #expect(entry.stage == .confirming && entry.fields.count == 4 && entry.needsNumbers)
        let draft = SetDraft()
        draft.cardio = entry
        let dock = CardioControls(itemIndex: 0, setID: entry.setID, plan: plan).sessionDock()
            .environment(model).environment(draft).dynamicTypeSize(.accessibility5)
        let height = UIHostingController(rootView: dock).sizeThatFits(in: CGSize(width: 359, height: 5000)).height
        // An 812-point phone less its safe areas and the session's bar.
        #expect(height > 300 && height < 620)
    }
    #endif
}
