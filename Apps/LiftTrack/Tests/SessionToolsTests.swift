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

    /// The `-sessionAt drop-set` seeding's drop set, with the gym's steps for its exercise.
    private func seededDropSet(_ model: AppModel) throws -> (item: Int, set: Int, increments: GymIncrements) {
        model.start(try #require(model.plan()))
        // The DEBUG launch argument's own seeding: the last accessory a drop set, everything before it skipped.
        SampleData.styledSet(model, style: .dropSet)
        let live = try #require(model.live)
        let (item, set) = try #require(live.current)
        #expect(live.items[item].sets[set].prescription.style == .dropSet)
        return (item, set, model.gymForToday.increments(for: model.catalog.resolve(live.items[item].exerciseID)))
    }

    @Test("The draft's drops follow the weight, keeping what was changed by hand")
    func draftDropsFollowTheWeight() throws {
        let model = TestApp().hardWeek()
        let (item, set, increments) = try seededDropSet(model)
        let prescription = try #require(model.live?.items[item].sets[set].prescription)
        let drops = { (top: Double) in SetStyles.dropLoads(from: top, increments: increments) }

        let draft = SetDraft()
        draft.prepare(item: item, set: set, model: model)
        #expect(!draft.parts.isEmpty)
        #expect(draft.parts == prescription.parts)
        // Every drop's reps are a guess until changed: "about 8".
        #expect(draft.parts.indices.allSatisfy { draft.styledParts?.isGuess($0) == true })

        // Pinned up the stack, whatever weight the seeding found, so a lighter one still has drops under it.
        let top = increments.round(40, down: false)
        draft.load = top
        #expect(draft.parts.map(\.loadKg) == drops(top))
        #expect(draft.parts.count == 2)

        // Lighter than the first drop: the drops come off the new weight, never the same or heavier.
        draft.load = increments.step(draft.parts[0].loadKg, direction: -1)
        #expect(!draft.parts.isEmpty && draft.parts.allSatisfy { $0.loadKg < draft.load })
        #expect(draft.parts.map(\.loadKg) == drops(draft.load))
        #expect(!draft.partsEdited)

        // A drop's reps changed by hand are no longer a guess, and stay through a new weight, while the
        // drops' weights still follow it. Read before the write: the draft's parts are read from the
        // same property the write holds.
        draft.load = top
        let more = draft.parts[0].reps + 1
        draft.styledParts?.set(reps: more, of: 0)
        #expect(draft.partsEdited)
        #expect(draft.styledParts?.isGuess(0) == false)
        draft.load = increments.step(top, direction: 1)
        #expect(draft.parts.map(\.loadKg) == drops(draft.load))
        #expect(draft.parts[0].reps == more)
        #expect(draft.styledParts?.isGuess(1) == true)

        // Then lowered under where the first drop was: every drop still comes off it.
        draft.load = increments.step(draft.parts[0].loadKg, direction: -1)
        #expect(!draft.parts.isEmpty && draft.parts.allSatisfy { $0.loadKg < draft.load })
        #expect(draft.parts.map(\.loadKg) == drops(draft.load))
        #expect(draft.parts[0].reps == more)

        // A drop's weight changed by hand stays while it's under the weight before it, and is worked out
        // again once it isn't.
        draft.load = top
        let handSet = increments.step(draft.parts[1].loadKg, direction: -1)
        draft.styledParts?.set(loadKg: handSet, of: 1)
        draft.load = increments.step(top, direction: 1)
        #expect(draft.parts[0].loadKg == drops(draft.load)[0])
        #expect(draft.parts[1].loadKg == handSet)
        draft.load = handSet
        #expect(draft.parts.allSatisfy { $0.loadKg < draft.load })
        #expect(draft.parts.map(\.loadKg) == drops(handSet))

        let edited = draft.parts
        draft.log(item: item, set: set, rating: .orange, model: model)
        #expect(model.live?.items[item].sets[set].logged?.parts == edited)
    }

    @Test("A drop set lowered to the gym's lightest weight keeps its style with no drops, logs none and counts once")
    func draftDropSetAtTheLightestWeight() throws {
        let model = TestApp().hardWeek()
        let (item, set, increments) = try seededDropSet(model)
        let draft = SetDraft()
        draft.prepare(item: item, set: set, model: model)
        draft.load = increments.step(0, direction: 1)
        #expect(SetStyles.dropLoads(from: draft.load, increments: increments).isEmpty)
        #expect(draft.styledParts?.style == .dropSet)
        #expect(draft.parts.isEmpty)

        draft.log(item: item, set: set, rating: .orange, model: model)
        let logged = try #require(model.live?.items[item].sets[set].logged)
        #expect(logged.style == .dropSet)
        #expect(logged.parts == nil)
        #expect(logged.volumeSets == 1)
    }

    @Test("Correcting a drop set logged without drops fills them in as guesses from its weight")
    func correctingADropSetWithoutDrops() throws {
        let model = TestApp().onboarded()
        let exercise = model.catalog.resolve("seated-leg-curl")
        let increments = model.gymForToday.increments(for: exercise)
        let bare = LoggedSet(exerciseID: exercise.id, loadKg: 40, reps: 12, targetReps: 12, rating: .orange, style: .dropSet)

        // From a Watch a version behind, or with every drop left at nothing: the drops its weight makes, as guesses.
        let filled = try #require(PartsDraft.correcting(bare, increments: increments))
        #expect(filled.style == .dropSet)
        #expect(!filled.parts.isEmpty)
        #expect(filled.parts.map(\.loadKg) == SetStyles.dropLoads(from: 40, increments: increments))
        #expect(filled.guesses == Set(filled.parts.indices))

        // With its drops, as they were done: none a guess.
        var done = bare
        done.parts = [SetPart(loadKg: 30, reps: 8), SetPart(loadKg: 20, reps: 6)]
        let asDone = try #require(PartsDraft.correcting(done, increments: increments))
        #expect(asDone.parts == done.parts)
        #expect(asDone.guesses.isEmpty)

        // At the gym's lightest weight there's nothing to drop to; rest-pause stays without bursts; a straight set has none.
        var lightest = bare
        lightest.loadKg = increments.step(0, direction: 1)
        #expect(PartsDraft.correcting(lightest, increments: increments)?.parts.isEmpty == true)
        var bursts = bare
        bursts.style = .restPause
        #expect(PartsDraft.correcting(bursts, increments: increments)?.parts.isEmpty == true)
        var straight = bare
        straight.style = nil
        #expect(PartsDraft.correcting(straight, increments: increments) == nil)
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

    @Test("The Lock Screen names a rest-pause or drop set, with its first set as the target", arguments: SetStyle.allCases)
    func liveActivityStyledSet(_ style: SetStyle) throws {
        let model = TestApp().hardWeek()
        model.start(try #require(model.plan()))
        SampleData.styledSet(model, style: style)
        let live = try #require(model.live)
        let (i, s) = try #require(live.current)
        let item = live.items[i]
        let prescription = item.sets[s].prescription
        #expect(prescription.style == style)
        #expect(prescription.parts?.isEmpty == false)
        let exercise = model.catalog.resolve(item.exerciseID)
        let work = item.sets.filter { $0.prescription.kind != .warmup }.count
        let number = item.sets[...s].filter { $0.prescription.kind != .warmup }.count
        let first = "\(Format.load(prescription.loadKg, unit: .kg, basis: exercise.loadBasis)) × \(prescription.targetReps)"

        let state = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg)
        #expect(state.detail == "\(style.label) · set \(number) of \(work) · \(first)")
        // Split as the widget sets it: the style and the set over the first set's numbers, large.
        let line = SetLine(state.detail)
        #expect(line.label == "\(style.label) · set \(number) of \(work)")
        #expect(line.short == style.label)
        #expect(line.target == first)
        let target = TargetParts(try #require(line.target))
        #expect(target.reps == "\(prescription.targetReps)")

        // The rest's "Next" says it too, over the same first set.
        let environment = try #require(model.environment)
        model.update { $0.startRest(after: i, environment: environment) }
        let rest = try #require(model.live?.rest)
        let next = try #require(model.nextSet(after: rest))
        #expect(next.label == "Next · \(style.label.lowercased()) · set \(number) of \(work)")
        #expect(next.target == first)
    }

    /// Every number in it is another's: a warm-up, a set or a lift taken for the one in front of you reads wrong.
    private func handMade(_ items: [PlannedItem]) -> LiveSession {
        LiveSession(
            plan: SessionPlan(
                day: Day(year: 2026, month: 12, day: 14), title: "Lower A", mesocycleID: nil, dayID: nil, week: 1, deload: false,
                checkIn: false, assessment: false, minimumEffectiveDose: false, items: items, notes: [], quests: []),
            device: "iPhone", now: Date(timeIntervalSince1970: 1_797_000_000))
    }

    private func lift(_ id: String, _ sets: [(SetKind, Double, Int)], group: Int? = nil) -> PlannedItem {
        PlannedItem(
            slotID: UUID(), block: group == nil ? .main : .accessory, exerciseID: id, role: group == nil ? .main : .accessory,
            sets: sets.map { SetPrescription(kind: $0.0, loadKg: $0.1, targetReps: $0.2, targetRIR: 2) },
            repRange: RepRange(3, 8), rest: RestPlan(target: 120, minimum: 0, heartRateGuided: false), supersetGroup: group)
    }

    @Test("The Lock Screen says a warm-up without its count, and counts the work and the fast sets apart")
    func glanceOfAWarmupAndAFastSet() throws {
        let model = TestApp().onboarded()
        var live = handMade([
            lift(
                "barbell-back-squat",
                [(.warmup, 40, 8), (.warmup, 70, 4), (.working, 102.5, 5), (.working, 100, 6), (.working, 97.5, 7), (.fast, 62.5, 3), (.fast, 65, 2)])
        ])
        let squat = model.catalog.resolve("barbell-back-squat").name
        var said: [String] = []
        for _ in 0..<7 {
            let state = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg)
            #expect(state.exercise == squat && state.short == nil)
            said.append(state.detail)
            let (item, set) = try #require(live.current)
            live.items[item].sets[set].skipped = true
        }
        #expect(
            said == [
                "Warm-up · 40 kg × 8", "Warm-up · 70 kg × 4", "Set 1 of 3 · 102.5 kg × 5", "Set 2 of 3 · 100 kg × 6", "Set 3 of 3 · 97.5 kg × 7",
                "Fast 1 of 2 · 62.5 kg × 3", "Fast 2 of 2 · 65 kg × 2",
            ])
    }

    /// The set in front of you isn't the first one open: a pair takes turns, and the partner's is another lift's.
    @Test("Between a superset's lifts, the Lock Screen names the partner, and says the partner's advice")
    func glanceOfASupersetsPartner() throws {
        let model = TestApp().onboarded()
        let environment = try #require(model.environment)
        var live = handMade([
            lift("cable-row", [(.working, 60, 8), (.working, 55, 9)], group: 1),
            lift("db-bench-press", [(.working, 24, 11), (.working, 22, 12)], group: 1),
        ])
        live.items[1].sets[0].note = "Two reps past last time"
        let now = Date(timeIntervalSince1970: 1_797_000_600)
        live.log(item: 0, set: 0, reps: 4, loadKg: 60, rating: .red, environment: environment, now: now)
        let message = try #require(live.message)
        let state = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg, now: now)
        #expect(state.exercise == model.catalog.resolve("db-bench-press").name)
        #expect(state.detail == "Set 1 of 2 · 24 kg each × 11")
        #expect(state.message == "Two reps past last time" && state.message != message)
        #expect(state.progress == live.progress && state.progress > 0)
        // Its advice goes with the rest.
        let over = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg, now: now.addingTimeInterval(3600))
        #expect(over.restEndsAt == nil && over.message == nil && over.detail == state.detail)
    }

    @Test("With every set done or skipped, the Lock Screen says to finish, with nothing of the last set left")
    func glanceSaysFinishWithNothingLeft() throws {
        let model = TestApp().onboarded()
        let environment = try #require(model.environment)
        var live = handMade([lift("barbell-back-squat", [(.working, 100, 5)]), lift("cable-row", [(.working, 60, 8)])])
        let now = Date(timeIntervalSince1970: 1_797_000_600)
        // Out of order, so the last thing done isn't the last thing in the list.
        live.skip(item: 1, now: now)
        #expect(LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg, now: now).detail == "Set 1 of 1 · 100 kg × 5")
        live.log(item: 0, set: 0, reps: 5, loadKg: 100, rating: .orange, environment: environment, now: now)
        #expect(live.isComplete)
        let state = LiveActivityBridge.content(live, catalog: model.catalog, unit: .kg, now: now)
        #expect(state.exercise == "Finish session")
        #expect(state.detail.isEmpty && state.short == nil && state.progress == 1)
    }

    @Test("A straight set's line splits as it always has")
    func setLineSplit() {
        let line = SetLine("Set 3 of 3 · 70 kg × 7")
        #expect(line.label == "Set 3 of 3")
        #expect(line.short == "Set 3 of 3")
        #expect(line.target == "70 kg × 7")
        #expect(SetLine("Warm-up").target == nil)
        #expect(SetLine("Warm-up").label == "Warm-up")
        let parts = TargetParts("70 kg × 7")
        #expect(parts.load == "70" && parts.reps == "7")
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
