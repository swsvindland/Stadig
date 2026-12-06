import ExerciseLibrary
import Foundation
import ImageIO
import LiftEngine
import SystemCore
import Testing

@testable import LiftTrack

/// What the gym floor sees: where the logger's weight starts, what the Lock Screen says, and the
/// progress photos' size.
@MainActor
@Suite("Session tools")
struct SessionToolsTests {
    /// Today's first strength item, as the session has it, with its exercise.
    private func strengthItem(_ model: AppModel) throws -> (item: LiveItem, exercise: Exercise) {
        let live = LiveSession(plan: try #require(model.plan()), device: "iPhone")
        let item = try #require(
            live.items.first { $0.plan.isStrength && model.catalog.resolve($0.exerciseID).loadBasis == .external && $0.sets.count >= 2 })
        return (item, model.catalog.resolve(item.exerciseID))
    }

    @Test("The prescribed load comes first")
    func prescribedLoad() throws {
        let model = TestApp().onboarded()
        let (item, exercise) = try strengthItem(model)
        var set = item.sets[0]
        set.prescription.loadKg = 42.5
        #expect(model.startingLoad(for: set, at: 0, of: item, exercise: exercise) == 42.5)
    }

    @Test("Without one, the load this exercise was just done at, but not another exercise's from before a swap")
    func earlierSetInTheSession() throws {
        let model = TestApp().onboarded()
        var (item, exercise) = try strengthItem(model)
        item.sets[1].prescription.loadKg = nil
        item.sets[0].logged = LoggedSet(exerciseID: exercise.id, loadKg: 55, reps: 8, rating: .orange)
        #expect(model.startingLoad(for: item.sets[1], at: 1, of: item, exercise: exercise) == 55)

        item.sets[0].logged = LoggedSet(exerciseID: "some-other-exercise", loadKg: 155, reps: 8, rating: .orange)
        #expect(model.startingLoad(for: item.sets[1], at: 1, of: item, exercise: exercise) != 155)
    }

    @Test("With no history, a guess near what someone like this lifts, on a load the gym can make")
    func startingGuess() throws {
        let model = TestApp().onboarded()
        var (item, exercise) = try strengthItem(model)
        item.sets[0].prescription.loadKg = nil
        let load = model.startingLoad(for: item.sets[0], at: 0, of: item, exercise: exercise)
        #expect(load > 0)
        let increments = model.gymForToday.increments(for: exercise.equipment)
        #expect(increments.round(load, down: true) == load)
    }

    // MARK: Rest-pause and drop sets

    /// Logs the session's sets as prescribed until the one in front of you is a rest-pause or drop set.
    private func upToTheStyledSet(_ model: AppModel) throws -> (item: Int, set: Int) {
        for _ in 0..<200 {
            let live = try #require(model.live)
            let current = try #require(live.current, "the session ran out before a styled set")
            if live.items[current.item].sets[current.set].prescription.style != nil { return current }
            model.logNext(1)
        }
        throw StyledSetNotReached()
    }

    private struct StyledSetNotReached: Error {}

    @Test("A styled set is logged once, with its parts, and saved")
    func loggingAStyledSet() throws {
        let app = TestApp()
        let model = app.hardWeek()
        model.start(try #require(model.plan()))
        let (item, set) = try upToTheStyledSet(model)
        let prescription = try #require(model.live?.items[item].sets[set].prescription)
        let planned = try #require(prescription.parts)
        #expect(!planned.isEmpty)

        // The dock fills every part in as planned; the last came out one short, and the first set is rated.
        let draft = SetDraft()
        draft.prepare(item: item, set: set, model: model)
        #expect(draft.parts == planned)
        #expect(!draft.partsEdited)
        draft.styledParts?.set(reps: planned[planned.count - 1].reps - 1, of: planned.count - 1)
        #expect(draft.partsEdited)
        draft.log(item: item, set: set, rating: .orange, model: model)

        let live = try #require(model.live)
        let logged = try #require(live.items[item].sets[set].logged)
        #expect(logged.style == prescription.style)
        #expect(logged.loadKg == prescription.loadKg)
        #expect(logged.reps == prescription.targetReps)
        #expect(logged.rating == .orange)
        var expected = planned
        expected[expected.count - 1].reps -= 1
        #expect(logged.parts == expected)
        // One set in the session's list, and Undo takes the whole of it back.
        #expect(live.items[item].sets.filter { $0.logged?.id == logged.id }.count == 1)
        #expect(live.undoableSet?.logged.id == logged.id)

        for _ in 0..<200 where model.live?.current != nil { model.logNext(1) }
        model.finish(feedback: nil)
        let record = try #require(model.finished)
        let saved = try #require(record.exercises.flatMap(\.sets).first { $0.id == logged.id })
        #expect(saved.style == logged.style)
        #expect(saved.parts == expected)
        // It counts as the two sets it stands in for.
        let styled = record.workSets.filter { !($0.parts ?? []).isEmpty }.count
        #expect(styled >= 1)
        #expect(SessionTally(record, plannedMinutes: nil, plannedSets: nil, earlier: []).sets == record.workSets.count + styled)
        // And it's there after a relaunch.
        let reopened = try #require(app.model().sessions.first { $0.id == record.id })
        #expect(reopened.exercises.flatMap(\.sets).first { $0.id == logged.id }?.parts == expected)
    }

    @Test("Straight sets instead turns it back into two sets")
    func straightSetsInstead() throws {
        let model = TestApp().hardWeek()
        model.start(try #require(model.plan()))
        let live = try #require(model.live)
        let index = try #require(live.items.indices.first { live.canStraightenSets(item: $0) })
        let styled = try #require(live.items[index].sets.first { $0.prescription.style != nil }).prescription
        let before = live.items[index].sets.filter { $0.prescription.kind != .warmup }.count

        model.update { $0.straightSets(item: index) }

        let after = try #require(model.live).items[index]
        let work = after.sets.filter { $0.prescription.kind != .warmup }
        #expect(work.count == before + 1)
        #expect(work.allSatisfy { $0.isOpen && $0.prescription.style == nil && $0.prescription.parts == nil })
        for set in work.suffix(2) {
            #expect(set.prescription.loadKg == styled.loadKg)
            #expect(set.prescription.targetReps == styled.targetReps)
        }
        #expect(model.live?.canStraightenSets(item: index) == false)
    }

    @Test("The draft's drops follow the weight until one is changed by hand")
    func draftDropsFollowTheWeight() throws {
        let model = TestApp().hardWeek()
        model.start(try #require(model.plan()))
        // The DEBUG launch argument's own seeding: the last accessory a drop set, everything before it skipped.
        SampleData.styledSet(model, style: .dropSet)
        let (item, set) = try #require(model.live?.current)
        let prescription = try #require(model.live?.items[item].sets[set].prescription)
        #expect(prescription.style == .dropSet)

        let draft = SetDraft()
        draft.prepare(item: item, set: set, model: model)
        #expect(!draft.parts.isEmpty)
        #expect(draft.parts == prescription.parts)
        // Every drop's reps are a guess until changed: "about 8".
        #expect(draft.parts.indices.allSatisfy { draft.styledParts?.isGuess($0) == true })

        // 10 kg lighter, below where the first drop was planned: the drops come off it, never the same or heavier.
        let first = try #require(draft.parts.first?.loadKg)
        draft.load -= 10
        #expect(draft.load <= first)
        #expect(!draft.parts.isEmpty)
        #expect(draft.parts.allSatisfy { $0.loadKg < draft.load })
        #expect(!draft.partsEdited)

        // A drop changed by hand: it's no longer a guess, and a new weight leaves the drops alone.
        // Read before the write: the draft's parts are read from the same property the write holds.
        let more = draft.parts[0].reps + 1
        draft.styledParts?.set(reps: more, of: 0)
        #expect(draft.partsEdited)
        #expect(draft.styledParts?.isGuess(0) == false)
        let edited = draft.parts
        draft.load += 5
        #expect(draft.parts == edited)

        draft.log(item: item, set: set, rating: .orange, model: model)
        #expect(model.live?.items[item].sets[set].logged?.parts == edited)
    }

    #if os(iOS)
    @Test("The Lock Screen names the exercise and the set, warm-ups apart from work sets")
    func liveActivityContent() throws {
        let model = TestApp().onboarded()
        var live = LiveSession(plan: try #require(model.plan()), device: "iPhone")
        let environment = try #require(model.environment)
        // Through to the first strength item.
        while let (i, s) = live.current, !live.items[i].plan.isStrength {
            live.log(item: i, set: s, reps: 1, loadKg: nil, rating: nil, seconds: 30, environment: environment)
            live.endRest()
        }
        let (i, s) = try #require(live.current)
        let item = live.items[i]
        let state = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg)
        #expect(state.exercise == model.catalog.resolve(item.exerciseID).name)
        let work = item.sets.filter { $0.prescription.kind != .warmup }.count
        if item.sets[s].prescription.kind == .warmup {
            #expect(state.detail.hasPrefix("Warm-up · "))
        } else {
            #expect(state.detail.hasPrefix("Set 1 of \(work) · "))
        }
        #expect(state.restEndsAt == nil)

        // A rest shows until its time is up, with when it began for its ruler to drain from.
        live.startRest(after: i, environment: environment)
        let rest = try #require(live.rest)
        let resting = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg)
        #expect(resting.restEndsAt == rest.endsAt)
        #expect(resting.restStartedAt == rest.started)
        let after = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg, now: rest.endsAt.addingTimeInterval(1))
        #expect(after.restEndsAt == nil)
        #expect(after.restStartedAt == nil)

        // Everything done or skipped: finish.
        for index in live.items.indices { live.skip(item: index) }
        let done = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg)
        #expect(done.exercise == "Finish session")
        #expect(done.detail.isEmpty)
    }
    #endif

    // MARK: Photos

    /// A flat-coloured JPEG of the given size, drawn with Core Graphics so it's the same on every platform.
    private func jpeg(width: Int, height: Int) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.7, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        return try #require(ImageData.jpeg(image, quality: 0.9))
    }

    private func decoded(_ data: Data) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    @Test("A progress photo is kept at most 1400 pixels on its long side, whichever way up")
    func photoDownscale() async throws {
        for (width, height) in [(4000, 3000), (3000, 4000)] {
            let stored = try #require(await ProgressPhotos.jpeg(from: jpeg(width: width, height: height)))
            let image = try decoded(stored)
            #expect(max(image.width, image.height) == 1400)
            #expect((image.width > image.height) == (width > height))
            // A 12 MP original stored at full size would be megabytes; this syncs light.
            #expect(stored.count < 400_000)
        }
    }

    @Test("A small photo isn't enlarged, and data that isn't an image is refused")
    func photoEdges() async throws {
        let small = try #require(await ProgressPhotos.jpeg(from: jpeg(width: 800, height: 600)))
        let image = try decoded(small)
        #expect(image.width == 800)
        #expect(await ProgressPhotos.jpeg(from: Data("not an image".utf8)) == nil)
    }
}
