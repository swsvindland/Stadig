import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What the session page says before any words: the strip, the focused exercise's eyebrow and advice,
/// the set list, the Next line and what each exercise's menu offers.
@Suite("The session page's facts")
struct SessionPageFactsTests {
    let catalog = Fixture.catalog
    let unit = WeightUnit.kg

    func logged(_ id: String, _ kg: Double, _ reps: Int, rating: SetRating? = .orange) -> LoggedSet {
        LoggedSet(exerciseID: id, loadKg: kg, reps: reps, rating: rating)
    }

    /// An item of `kinds` as its sets, at 60 kg for 8.
    func item(_ kinds: [SetKind], role: SlotRole = .main, group: Int? = nil) -> LiveItem {
        item("barbell-bench-press", kinds, role: role, group: group)
    }

    func item(_ id: String, _ kinds: [SetKind], role: SlotRole = .main, group: Int? = nil) -> LiveItem {
        var planned = DockSupport.item(id, kinds.map { DockSupport.set($0, 60, 8) }, block: .main, group: group)
        planned.role = role
        return LiveItem(plan: planned)
    }

    func facts(_ item: LiveItem, resting: Bool = false, exercise: Exercise? = nil) -> FocusFacts {
        FocusFacts.of(item, exercise: exercise ?? catalog.resolve(item.exerciseID), catalog: catalog, resting: resting)
    }

    func list(_ item: LiveItem, current: Int?, message: String? = nil, resting: Bool = false) -> SetListFacts {
        SetListFacts.of(
            item, exercise: catalog.resolve(item.exerciseID), catalog: catalog, unit: unit, current: current, message: message, resting: resting)
    }

    // MARK: The strip

    @Test func theStripFillsByDoneSets() {
        #expect(StripFacts.rulersUpTo == 10)
        var item = item([.working, .working, .working])
        #expect(StripFacts.done(item) == 0)
        item.sets[0].logged = logged(item.exerciseID, 60, 8)
        #expect(StripFacts.done(item) == 1.0 / 3)
        // A skipped set is done as far as the strip goes.
        item.sets[1].skipped = true
        #expect(StripFacts.done(item) == 2.0 / 3)
        item.sets[2].logged = logged(item.exerciseID, 60, 8)
        #expect(StripFacts.done(item) == 1)
    }

    @Test func aSkippedItemReadsOneAndSoDoesOneWithNoSets() {
        var skipped = item([.working, .working])
        skipped.skipped = true
        #expect(StripFacts.done(skipped) == 1)
        // Mobility or conditioning has nothing to count: it's whole.
        #expect(StripFacts.done(item("db-curl", [], role: .conditioning)) == 1)
    }

    // MARK: The focused exercise

    @Test func aDrillWithStepsHasItsStillExceptWhileResting() {
        let slides = item("wall-slides", [.working], role: .mobility)
        #expect(facts(slides).still == "wall-slides-2")
        #expect(facts(slides, resting: true).still == nil)
        #expect(facts(item([.working])).still == nil)
    }

    @Test func aStyledSetNamesTheEyebrow() {
        let curl = LiveItem(plan: DockSupport.curl())
        let open = facts(curl)
        #expect(open.style == .dropSet && !open.superset && open.block == .accessory)
        // The style comes ahead of the pair.
        var paired = LiveItem(plan: DockSupport.item("seated-leg-curl", DockSupport.curl().sets, group: 1))
        #expect(facts(paired).style == .dropSet && facts(paired).superset)
        // Once the styled set is done the pair is what's left.
        paired.sets[2].logged = logged("seated-leg-curl", 45, 12)
        #expect(facts(paired).style == nil && facts(paired).superset)
        #expect(facts(LiveItem(plan: DockSupport.pulldown())).style == .restPause)
    }

    @Test func theEyebrowNamesTheMuscleOfStrengthOnly() {
        let bench = catalog.resolve("barbell-bench-press")
        let strength = facts(item([.working]))
        #expect(strength.muscle == bench.primaryMuscles.first?.label && strength.muscle != nil)
        var cardio = bench
        cardio.kind = .conditioning
        #expect(facts(item([.working]), exercise: cardio).muscle == nil)
    }

    @Test func adviceIsHiddenWhileResting() {
        var planned = DockSupport.item("barbell-bench-press", [DockSupport.set(.working, 60, 8)], block: .main)
        planned.role = .main
        planned.reason = "Chest is behind"
        planned.note = "Up 2.5 kg"
        let item = LiveItem(plan: planned)
        #expect(facts(item).advice == "Chest is behind Up 2.5 kg")
        #expect(facts(item, resting: true).advice == nil)
        // An empty reason is no line; a note on work that isn't strength is left out.
        planned.reason = ""
        #expect(facts(LiveItem(plan: planned)).advice == "Up 2.5 kg")
        planned.role = .mobility
        planned.reason = "Hips"
        #expect(facts(LiveItem(plan: planned)).advice == "Hips")
    }

    @Test func theCueStandsInWhenThePlanHasNothingToSay() {
        let item = item([.working])
        var withCue = catalog.resolve(item.exerciseID)
        withCue.cue = "Pull the bar apart"
        #expect(facts(item, exercise: withCue).advice == "Pull the bar apart")
        #expect(facts(item, resting: true, exercise: withCue).advice == nil)
        withCue.cue = ""
        #expect(facts(item, exercise: withCue).advice == nil)
    }

    @Test func aSwapSaysWhatItReplaced() {
        var planned = DockSupport.item("lat-pulldown", [DockSupport.set(.working, 60, 8)])
        #expect(facts(LiveItem(plan: planned)).insteadOf == nil)
        planned.substitutedFor = "barbell-bench-press"
        #expect(facts(LiveItem(plan: planned)).insteadOf == catalog.resolve("barbell-bench-press").name)
    }

    @Test func theBlocksSingularNames() {
        #expect(SessionBlockKind.main.singular == "Main lift" && SessionBlockKind.accessory.singular == "Accessory")
        #expect(SessionBlockKind.cooldown.singular == "Mobility" && SessionBlockKind.recovery.singular == "Recovery")
    }

    // MARK: The set list

    @Test func warmupsFoldWhenNoneIsNow() {
        var item = item([.warmup, .warmup, .warmup, .working, .working])
        item.sets[0].prescription.loadKg = 20
        item.sets[1].prescription.loadKg = 40
        item.sets[2].prescription.loadKg = 0
        let folded = list(item, current: 0)
        // One of them is the set now: no fold.
        #expect(folded.foldedWarmups == nil && folded.rows.map(\.index) == [0, 1, 2, 3, 4] && folded.warmupShorts.isEmpty)
        // Under way on the work, they fold into a line, and their rows go.
        item.sets[1].logged = logged(item.exerciseID, 45, 6)
        let facts = list(item, current: 3)
        #expect(facts.foldedWarmups == [0, 1, 2] && !facts.warmupsDone)
        #expect(facts.rows.map(\.index) == [3, 4])
        // What was done stands in for what was planned; no load reads as its reps.
        #expect(
            facts.warmupShorts == [
                SetListFacts.Short(reps: 8, amount: 20), SetListFacts.Short(reps: 6, amount: 45), SetListFacts.Short(reps: 8, amount: nil),
            ])
        item.sets[0].logged = logged(item.exerciseID, 20, 8)
        item.sets[2].skipped = true
        #expect(list(item, current: 3).warmupsDone)
        // One warm-up is a row of its own.
        #expect(list(self.item([.warmup, .working]), current: 1).foldedWarmups == nil)
    }

    @Test func warmupsAndWorkAreNumberedApart() {
        let item = item([.warmup, .warmup, .working, .working])
        let rows = list(item, current: 1).rows
        #expect(rows.map(\.warmup) == [true, true, false, false])
        #expect(rows.map(\.number) == [1, 2, 1, 2])
    }

    @Test func theRowsStatesAreWhatTheSetIsDoing() {
        var item = item([.working, .working, .working, .working])
        item.sets[0].logged = logged(item.exerciseID, 60, 8, rating: .green)
        item.sets[1].skipped = true
        #expect(list(item, current: 2).rows.map(\.state) == [.logged, .skipped, .now, .open])
        #expect(list(item, current: 2, resting: true).rows.map(\.state) == [.logged, .skipped, .upNext, .open])
        #expect(list(item, current: nil).rows.map(\.state) == [.logged, .skipped, .open, .open])
        #expect(list(item, current: 2).rows[0].rating == .green && list(item, current: 2).rows[2].rating == nil)
    }

    @Test func theLoggedSetsRowIsEditable() throws {
        var item = item([.working, .working])
        item.sets[0].logged = logged(item.exerciseID, 62.5, 7, rating: .red)
        let rows = list(item, current: 1).rows
        #expect(rows[0].editable && !rows[1].editable)
        // Its line is the set as it was done, not as planned.
        #expect(rows[0].line == SetLineFacts(amount: .load(.external(62.5), reps: 7), parts: []))
        #expect(rows[1].line == SetLineFacts(amount: .load(.external(60), reps: 8), parts: []))
        // What isn't strength is read, not corrected.
        var mobility = self.item("db-curl", [.working], role: .mobility)
        mobility.sets[0].logged = logged(mobility.exerciseID, 5, 10)
        #expect(!list(mobility, current: nil).rows[0].editable)
    }

    @Test func onlyALoggedSetOfStrengthCanBeCorrected() {
        var item = item([.working, .working])
        item.sets[0].logged = logged(item.exerciseID, 62.5, 7, rating: .red)
        // The one rule the row's `editable` and the bridge's correction both ask: logged, and of strength.
        #expect(item.canCorrect(item.sets[0]))
        #expect(!item.canCorrect(item.sets[1]))
        item.sets[1].skipped = true
        #expect(!item.canCorrect(item.sets[1]))
        var mobility = self.item("db-curl", [.working], role: .mobility)
        mobility.sets[0].logged = logged(mobility.exerciseID, 5, 10)
        #expect(!mobility.canCorrect(mobility.sets[0]))
        #expect(list(item, current: nil).rows.map(\.editable) == item.sets.map { item.canCorrect($0) })
    }

    @Test func aRowLoggedBeforeASwapSaysItsExercise() {
        var item = item("lat-pulldown", [.working, .working])
        item.sets[0].logged = logged("barbell-bench-press", 80, 5)
        item.sets[1].logged = logged("lat-pulldown", 60, 8)
        let rows = list(item, current: nil).rows
        #expect(rows[0].doneOn == catalog.resolve("barbell-bench-press").name)
        #expect(rows[1].doneOn == nil)
        // And is read as that exercise: a dumbbell lift at 12 kg is per hand.
        var curlSwap = self.item("lat-pulldown", [.working])
        curlSwap.sets[0].logged = logged("db-curl", 12, 10)
        #expect(list(curlSwap, current: nil).rows[0].line.amount == .load(.perHand(12), reps: 10))
    }

    @Test func aRowWearsItsStyleAndChip() {
        let curl = LiveItem(plan: DockSupport.curl())
        let rows = list(curl, current: 1).rows
        #expect(rows.map(\.style) == [nil, nil, .dropSet])
        #expect(rows.map(\.chip) == [nil, nil, .style(.dropSet)])
        // The set now wears no chip: its state says it.
        #expect(rows[1].state == .now && rows[1].chip == nil)
        #expect(rows[2].line.parts.map(\.reps) == [8, 7])
        var done = curl
        done.sets[2].logged = LoggedSet(
            exerciseID: "seated-leg-curl", loadKg: 45, reps: 12, rating: .orange, style: .dropSet, parts: [SetPart(loadKg: 30, reps: 9)])
        let doneRow = list(done, current: nil).rows[2]
        #expect(doneRow.style == .dropSet && doneRow.chip == nil && doneRow.line.parts == [SetLineFacts.Part(reps: 9, amount: 30, guess: false)])
    }

    @Test func theRestsMessageGoesUnderTheSetNow() {
        var item = item([.working, .working, .working])
        item.sets[1].note = "Same weight, one fewer rep"
        item.sets[2].note = "Third's note"
        // Not resting: the set's own note, and only under the set now.
        let quiet = list(item, current: 1, message: "Up 2.5 kg").rows
        #expect(quiet.map(\.note) == [nil, "Same weight, one fewer rep", nil])
        // Resting: what the last rating said.
        let resting = list(item, current: 1, message: "Up 2.5 kg", resting: true).rows
        #expect(resting.map(\.note) == [nil, "Up 2.5 kg", nil])
        // With no message the set's note stands.
        #expect(list(item, current: 1, message: nil, resting: true).rows[1].note == "Same weight, one fewer rep")
        #expect(list(item, current: nil, message: "Up 2.5 kg").rows.allSatisfy { $0.note == nil })
    }

    // MARK: The next line

    @Test func theNextLineCountsAStyledSetAsTwo() {
        // A warm-up, a straight set and a drop set: the work is two sets, three by volume.
        let curl = LiveItem(plan: DockSupport.curl())
        let line = ItemLine.of(curl, exercise: catalog.resolve("seated-leg-curl"), unit: unit)
        #expect(line == .sets(count: 2, reps: 12, styled: SetStyles.summary(sets: 3, reps: "12", style: .dropSet), load: .external(45)))
        #expect(SetStyles.summary(sets: 3, reps: "12", style: .dropSet) == "2 × 12, then a drop set")
        let straight = item("barbell-bench-press", [.warmup, .working, .working, .working])
        #expect(
            ItemLine.of(straight, exercise: catalog.resolve("barbell-bench-press"), unit: unit)
                == .sets(count: 3, reps: 8, styled: nil, load: .external(60)))
    }

    @Test func theNextLineSaysWhatTheOtherKindsHold() {
        let bench = catalog.resolve("barbell-bench-press")
        var conditioning = item("db-curl", [], role: .conditioning)
        conditioning.plan.conditioning = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        #expect(ItemLine.of(conditioning, exercise: bench, unit: unit) == .conditioning("20 min · steady"))
        // No work sets: the block's own name.
        #expect(ItemLine.of(item([.warmup]), exercise: bench, unit: unit) == .block(.main))
        // No load to show, or none set: the sets alone.
        var floorWork = bench
        floorWork.loadBasis = LoadBasis.none
        #expect(ItemLine.of(item([.working, .working]), exercise: floorWork, unit: unit) == .sets(count: 2, reps: 8, styled: nil, load: nil))
        var unset = item([.working])
        unset.sets[0].prescription.loadKg = nil
        #expect(ItemLine.of(unset, exercise: bench, unit: unit) == .sets(count: 1, reps: 8, styled: nil, load: nil))
        // Timed work and what isn't strength read as a count of lines.
        var plank = bench
        plank.timed = true
        var timed = item([.working, .working, .working])
        for index in timed.sets.indices { timed.sets[index].prescription.seconds = 45 }
        #expect(ItemLine.of(timed, exercise: plank, unit: unit) == .timed(count: 3, line: SetLineFacts(amount: .duration(seconds: 45), parts: [])))
        let mobility = item("db-curl", [.working, .working], role: .mobility)
        #expect(
            ItemLine.of(mobility, exercise: catalog.resolve("db-curl"), unit: unit)
                == .timed(count: 2, line: SetLineFacts(amount: .load(.perHand(60), reps: 8), parts: [])))
    }

    @Test func nextIsTheExerciseTheSessionGoesTo() {
        var live = DockSupport.session([
            DockSupport.item("a-1", []), DockSupport.item("a-2", []), DockSupport.item("a-3", []), DockSupport.item("a-4", []),
        ])
        // Sets of its own, so that "done" means something.
        for index in live.items.indices { live.items[index] = item([.working]) }
        live.items[1].sets[0].logged = logged(live.items[1].exerciseID, 60, 8)
        #expect(live.nextItem(after: 0) == 2)
        // One already done, with an earlier one open: the session goes back to that.
        #expect(live.nextItem(after: 1) == 0)
        // Past the end, back to the first one not done, which isn't this.
        live.items[3].sets[0].logged = logged(live.items[3].exerciseID, 60, 8)
        #expect(live.nextItem(after: 2) == 0)
        live.items[0].skipped = true
        #expect(live.nextItem(after: 2) == nil)
        #expect(live.nextItem(after: 0) == 2)
    }

    // MARK: What a menu offers

    @Test func onlyAnUnfinishedSupersetSplits() {
        var live = DockSupport.session([])
        live.items = [
            item("barbell-bench-press", [.working, .working], group: 1), item("lat-pulldown", [.working, .working], group: 1),
            item("db-curl", [.working]),
        ]
        #expect(
            ItemOptions.of(0, in: live, current: true, catalog: catalog).split && ItemOptions.of(1, in: live, current: false, catalog: catalog).split)
        #expect(!ItemOptions.of(2, in: live, current: false, catalog: catalog).split)
        // The partner done: nothing left to do separately.
        for index in live.items[1].sets.indices { live.items[1].sets[index].logged = logged("lat-pulldown", 60, 8) }
        #expect(!ItemOptions.of(0, in: live, current: true, catalog: catalog).split)
    }

    @Test func aDoneItemOffersNoSkip() {
        var live = DockSupport.session([])
        live.items = [item("barbell-bench-press", [.working, .working]), item("lat-pulldown", [.working])]
        let open = ItemOptions.of(1, in: live, current: false, catalog: catalog)
        #expect(open.skip && open.doNow && open.swap && open.addSet)
        // The one in front of you doesn't offer to be done now.
        #expect(
            !ItemOptions.of(1, in: live, current: true, catalog: catalog).doNow && ItemOptions.of(1, in: live, current: true, catalog: catalog).skip)
        for index in live.items[0].sets.indices { live.items[0].sets[index].logged = logged("barbell-bench-press", 60, 8) }
        let done = ItemOptions.of(0, in: live, current: false, catalog: catalog)
        #expect(!done.skip && !done.doNow && done.swap && done.addSet)
        live.items[1].skipped = true
        #expect(!ItemOptions.of(1, in: live, current: false, catalog: catalog).skip)
    }

    @Test func aMenuOffersOnlyWhatTheExerciseTakes() {
        var live = DockSupport.session([])
        live.items = [
            item("barbell-bench-press", [.working]), item("db-curl", [.working], role: .recovery), item("db-curl", [.working], role: .conditioning),
            item("db-curl", [.working], role: .mobility),
        ]
        // Swap is for strength and a planned cardio piece (`CardioSwapTests`); a sauna or a cardio piece is logged once, whole.
        #expect(live.items.indices.map { ItemOptions.of($0, in: live, current: false, catalog: catalog).swap } == [true, false, false, false])
        #expect(live.items.indices.map { ItemOptions.of($0, in: live, current: false, catalog: catalog).addSet } == [true, false, false, true])
        // Straight sets only where a styled set is still to do.
        live.items.append(LiveItem(plan: DockSupport.curl()))
        #expect(
            ItemOptions.of(4, in: live, current: false, catalog: catalog).straighten
                && !ItemOptions.of(0, in: live, current: false, catalog: catalog).straighten)
        live.items[4].sets[2].logged = logged("seated-leg-curl", 45, 12)
        #expect(!ItemOptions.of(4, in: live, current: false, catalog: catalog).straighten)
        // An index that isn't there offers nothing.
        #expect(
            ItemOptions.of(9, in: live, current: false, catalog: catalog)
                == ItemOptions(doNow: false, swap: false, addSet: false, weightSteps: false, split: false, straighten: false, skip: false))
    }

    // MARK: A set row's value

    @Test func anOpenRowWithNoLoadShowsItsReps() {
        var item = item([.working, .working])
        item.sets[0].prescription.loadKg = nil
        let rows = list(item, current: 0).rows
        // No load yet: the reps stand alone, as the row has always drawn them (Format.set's "Pick a weight × 8" is for the Next line).
        #expect(rows[0].line == SetLineFacts(amount: .reps(8), parts: []))
        #expect(rows[1].line.amount == .load(.external(60), reps: 8))
        // An exercise loaded by nothing shows reps whatever the set holds.
        var floorWork = catalog.resolve(item.exerciseID)
        floorWork.loadBasis = LoadBasis.none
        let none = SetListFacts.of(item, exercise: floorWork, catalog: catalog, unit: unit, current: 1, message: nil, resting: false).rows
        #expect(none.map(\.line.amount) == [.reps(8), .reps(8)])
    }

    @Test func aRepOutRowSaysSo() {
        var item = item([.working, .repOut, .repOut])
        item.sets[2].logged = logged(item.exerciseID, 60, 12)
        let rows = list(item, current: 1).rows
        #expect(rows.map(\.repOut) == [false, true, false])
        // Logged, its reps are what was done: no plus.
        #expect(rows[2].state == .logged && rows[2].line.amount == .load(.external(60), reps: 12))
    }

    @Test func aTimedRowIsADuration() {
        var item = item([.working, .working])
        for index in item.sets.indices { item.sets[index].prescription.seconds = 45 }
        var carry = catalog.resolve("farmers-carry")
        let rows = SetListFacts.of(item, exercise: carry, catalog: catalog, unit: unit, current: 0, message: nil, resting: false).rows
        #expect(rows.map(\.line) == Array(repeating: SetLineFacts(amount: .duration(seconds: 45), parts: []), count: 2))
        // Seconds on loaded work that isn't timed are not a duration: the load and reps show.
        carry.timed = false
        let loaded = SetListFacts.of(item, exercise: carry, catalog: catalog, unit: unit, current: 0, message: nil, resting: false).rows
        #expect(loaded[0].line.amount == .load(.perHand(60), reps: 8))
        // A logged hold is its seconds, read as the exercise it was done on.
        var hold = self.item("plank", [.working, .working])
        hold.sets[0].logged = LoggedSet(exerciseID: "plank", loadKg: 0, reps: 1, seconds: 30)
        let done = list(hold, current: 1).rows
        #expect(done[0].line == SetLineFacts(amount: .duration(seconds: 30), parts: []))
    }

    @Test func aStyledRowOfUntimedStrengthHasItsParts() {
        let curl = LiveItem(plan: DockSupport.curl())
        let open = list(curl, current: 1).rows[2]
        #expect(open.line.parts == [SetLineFacts.Part(reps: 8, amount: 35, guess: false), SetLineFacts.Part(reps: 7, amount: 25, guess: false)])
        // Timed work and what isn't strength show none, whatever the set holds.
        var timed = catalog.resolve("seated-leg-curl")
        timed.timed = true
        let timedRows = SetListFacts.of(curl, exercise: timed, catalog: catalog, unit: unit, current: 1, message: nil, resting: false).rows
        #expect(timedRows[2].line.parts.isEmpty && timedRows[2].line.amount == .load(.external(45), reps: 12))
        var cardio = catalog.resolve("seated-leg-curl")
        cardio.kind = .conditioning
        let cardioRows = SetListFacts.of(curl, exercise: cardio, catalog: catalog, unit: unit, current: 1, message: nil, resting: false).rows
        #expect(cardioRows[2].line.parts.isEmpty)
    }

    @Test func aLoggedRowOnASwappedExerciseIsValuedAsThatExercise() {
        var item = item("lat-pulldown", [.working, .working])
        item.sets[0].logged = LoggedSet(
            exerciseID: "db-curl", loadKg: 12, reps: 10, rating: .orange, style: .dropSet, parts: [SetPart(loadKg: 8, reps: 6)])
        let rows = list(item, current: 1).rows
        // A dumbbell lift is per hand, and its drops are shown: not the pulldown's reading.
        #expect(rows[0].line.amount == .load(.perHand(12), reps: 10))
        #expect(rows[0].line.parts == [SetLineFacts.Part(reps: 6, amount: 8, guess: false)])
        #expect(rows[0].style == .dropSet && rows[0].doneOn == catalog.resolve("db-curl").name)
    }

    // MARK: The other rows' progress

    @Test func anOtherRowSaysHowFarAlong() {
        var item = item([.warmup, .working, .working, .working])
        #expect(ItemProgress.of(item, distance: .km) == .sets(done: 0, of: 3))
        // A warm-up isn't counted, done or not.
        item.sets[0].logged = logged(item.exerciseID, 20, 8)
        #expect(ItemProgress.of(item, distance: .km) == .sets(done: 0, of: 3))
        item.sets[1].logged = logged(item.exerciseID, 60, 8)
        #expect(ItemProgress.of(item, distance: .km) == .sets(done: 1, of: 3))
        // A skipped set is done; an open one isn't.
        item.sets[2].skipped = true
        #expect(ItemProgress.of(item, distance: .km) == .sets(done: 2, of: 3))
    }

    @Test func anOtherRowWithNoWorkSetsIsItsBlockAndASkippedOneIsSkipped() {
        #expect(ItemProgress.of(item([.warmup, .warmup]), distance: .km) == .block(.main))
        var skipped = item([.working])
        skipped.skipped = true
        #expect(ItemProgress.of(skipped, distance: .km) == .skipped)
        var conditioning = item("db-curl", [], role: .conditioning)
        conditioning.plan.conditioning = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        #expect(ItemProgress.of(conditioning, distance: .km) == .conditioning("20 min · steady"))
        // Skipped comes before everything.
        conditioning.skipped = true
        #expect(ItemProgress.of(conditioning, distance: .km) == .skipped)
    }

    // MARK: Weight steps

    @Test func weightStepsAreForLoadedUntimedWorkWithAStepOfItsOwn() {
        var live = DockSupport.session([])
        live.items = [
            item("barbell-bench-press", [.working]), item("db-curl", [.working]), item("farmers-carry", [.working]),
            item("leg-press", [.working]), item("db-curl", [.working], role: .mobility),
        ]
        let steps = live.items.indices.map { ItemOptions.of($0, in: live, current: false, catalog: catalog).weightSteps }
        // A bar's steps are the gym's plates; a dumbbell lift has its own; a carry is timed; mobility isn't strength.
        #expect(steps == [false, true, false, true, false])
    }
}
