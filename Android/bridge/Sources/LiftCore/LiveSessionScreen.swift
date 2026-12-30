import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// The session screen, built from LiftEngine's facts: `SetListFacts`, `FocusFacts`, `StripFacts`, `ItemLine`, `ItemProgress`,
// `ItemOptions`, `LoggerHeader`, `NextSetFacts`, `JustLoggedFacts`, `MobilityQuestion` and `SessionDraft`. This file decides what
// is said where (which view a fact goes in), never what a fact is: each field names the fact it comes from. A load that isn't a
// finite number is `.storage`, since JSON can't hold it.

/// What a screen is built from: the session as it stands, the numbers for the set in front, and the analysis behind them.
struct LiveSessionBuilder {
    let live: LiveSession
    let draft: SessionDraft
    let mobility: MobilityQuestion
    /// The sauna's thermometer and timer, when they are the set in front's.
    let heat: HeatDraft?
    /// The mobility test being taken, when it's the set in front.
    let test: MobilityTestDraft?
    /// What was refused of its numbers, and whether Missed asks how many.
    let dockState: LiftApp.DockState
    let lastLogged: UUID?
    /// Which exercise the page shows.
    let look: SessionLook
    let snapshot: LiftSnapshot
    let analysis: LiftAnalysis
    /// The gym as today's life modes leave it: where the steps and the plates come from.
    let gymToday: Gym
    let moment: LiftApp.Moment

    var catalog: ExerciseCatalog { snapshot.catalog }
    /// The unit the screens show, the gym's (iOS's `model.gym.unit`).
    var unit: WeightUnit { snapshot.gym.unit }
    /// The person's, for a cardio piece's numbers (iOS's `model.units.distance`).
    var distance: DistanceUnit { snapshot.profile.units.distance }

    init(
        live: LiveSession, draft: SessionDraft, mobility: MobilityQuestion, heat: HeatDraft? = nil, test: MobilityTestDraft? = nil,
        dockState: LiftApp.DockState = LiftApp.DockState(), lastLogged: UUID? = nil, look: SessionLook = SessionLook(), snapshot: LiftSnapshot,
        analysis: LiftAnalysis, moment: LiftApp.Moment
    ) {
        self.live = live
        self.draft = draft
        self.mobility = mobility
        self.heat = heat
        self.test = test
        self.dockState = dockState
        self.lastLogged = lastLogged
        self.look = look
        self.snapshot = snapshot
        self.analysis = analysis
        gymToday = snapshot.gymForToday
        self.moment = moment
    }

    func increments(for exercise: Exercise) -> GymIncrements { gymToday.increments(for: exercise) }

    // MARK: The session

    func view() throws(LiftCoreError) -> LiveView {
        let current = live.current
        // The one looked at, else the exercise in front of you, or the last one once every set is done.
        let focusIndex = look.shown(in: live)
        let looking = lookView()
        var focus: FocusView?
        if let focusIndex { focus = try self.focus(focusIndex) }
        var next: NextExerciseView?
        if looking == nil, let focusIndex, let following = live.nextItem(after: focusIndex) { next = try nextLine(following) }
        var others: [OtherRow] = []
        for index in live.items.indices { others.append(try other(index, current: current?.item == index, shown: focusIndex == index)) }
        return LiveView(
            id: live.id.uuidString, title: live.plan.title, startedMillis: Self.millis(live.startedAt), progress: live.progress,
            exercise: current.map { $0.item + 1 }, exercises: live.items.count,
            strip: live.items.count <= StripFacts.rulersUpTo
                ? live.items.map { StripRuler(done: StripFacts.done($0), skipped: $0.skipped) } : nil,
            focus: focus, next: next, look: looking, others: others, notes: live.plan.notes, dock: try dock(),
            options: shownOptions(),
            joints: Joint.allCases.map { ChoiceOption(id: $0.rawValue, label: $0.label) },
            glance: try SessionGlanceView(SessionGlance(live, catalog: catalog, unit: unit), unit: unit))
    }

    /// A damaged file's date can be past what they hold: it's the furthest there is, where counting them stopped the app at every launch.
    static func millis(_ date: Date) -> Int64 { date.wholeMilliseconds }

    // MARK: The page

    private func focus(_ index: Int) throws(LiftCoreError) -> FocusView {
        let item = live.items[index]
        let exercise = catalog.resolve(item.exerciseID)
        let resting = live.activeRest(now: moment.now) != nil
        let facts = FocusFacts.of(item, exercise: exercise, catalog: catalog, resting: resting)
        var warmups: WarmupsView?
        var rows: [SetRowView] = []
        // A conditioning exercise has no set list, nor has a mobility test: what it asks for and how it's done stand in for it.
        if item.plan.conditioning == nil, item.mobilityTest == nil, !item.sets.isEmpty {
            let list = SetListFacts.of(
                item, exercise: exercise, catalog: catalog, unit: unit, current: live.current?.item == index ? live.current?.set : nil,
                message: live.nextSetMessage, resting: resting)
            if list.foldedWarmups != nil {
                var shorts: [ShortView] = []
                for short in list.warmupShorts { shorts.append(ShortView(amount: try Self.finite(short.amount), reps: short.reps)) }
                warmups = WarmupsView(sets: shorts, done: list.warmupsDone)
            }
            for row in list.rows { rows.append(try setRow(row, of: item)) }
        }
        return FocusView(
            itemID: item.id.uuidString, exerciseID: item.exerciseID, name: exercise.name, style: facts.style?.rawValue, superset: facts.superset,
            block: facts.block.singular, muscle: facts.muscle, insteadOf: facts.insteadOf,
            supersetWarmup: live.supersetWarmupLine(item: index), advice: facts.advice,
            conditioning: item.plan.conditioning?.summary,
            conditioningDone: conditioningDone(index), instructions: item.mobilityTest?.instructions, howTo: facts.still,
            warmups: warmups, sets: rows)
    }

    private func conditioningDone(_ index: Int) -> ConditioningDoneView? {
        let item = live.items[index]
        guard let log = item.conditioning, let summary = item.cardioLine(distance) else { return nil }
        return ConditioningDoneView(
            summary: summary, minutes: log.minutes, averageHeartRate: log.averageHeartRate.map { Int(whole: $0.rounded(.towardZero)) },
            canCorrect: live.canCorrectConditioning(item: index))
    }

    private func setRow(_ row: SetListFacts.Row, of item: LiveItem) throws(LiftCoreError) -> SetRowView {
        SetRowView(
            setID: item.sets[row.index].id.uuidString, warmup: row.warmup, fast: row.fast, number: row.number, state: Self.token(row.state),
            line: try SetLineView(row.line, plus: row.repOut, unit: unit), rating: row.rating?.rawValue, ratingLabel: row.rating?.label,
            doneOn: row.doneOn, style: row.style?.rawValue, note: row.note, editable: row.editable, chip: row.chip.map(Self.token))
    }

    /// The chip as one token: a style's raw value, or what a rep-out, a weight-finding set, a deload set or a fast set is.
    static func token(_ chip: SetChip) -> String {
        switch chip {
        case .style(let style): style.rawValue
        case .toFormBreakdown: "toFormBreakdown"
        case .asManyAsYouCan: "asManyAsYouCan"
        case .findWeight: "findWeight"
        case .easy: "easy"
        case .fast: "fast"
        }
    }

    static func token(_ state: SetListFacts.State) -> String {
        switch state {
        case .logged: "logged"
        case .skipped: "skipped"
        case .now: "now"
        case .upNext: "upNext"
        case .open: "open"
        }
    }

    /// The Next line, `ItemLine`'s one case.
    private func nextLine(_ index: Int) throws(LiftCoreError) -> NextExerciseView {
        let item = live.items[index]
        let exercise = catalog.resolve(item.exerciseID)
        var view = NextExerciseView(
            name: exercise.name, conditioning: nil, block: nil, sets: nil, reps: nil, styled: nil, load: nil, timed: nil)
        switch ItemLine.of(item, exercise: exercise, unit: unit) {
        case .conditioning(let summary):
            view.conditioning = summary
        case .block(let block):
            view.block = block.label
        case .sets(let count, let reps, let styled, let load):
            view.sets = count
            view.reps = reps
            view.styled = styled
            if let load { view.load = try LoadView(load, unit: unit) }
        case .timed(let count, let line):
            view.sets = count
            view.timed = try SetLineView(line, plus: false, unit: unit)
        }
        return view
    }

    /// One row of "The whole session": how far along it is is `ItemProgress`'s one case.
    private func other(_ index: Int, current: Bool, shown: Bool) throws(LiftCoreError) -> OtherRow {
        let item = live.items[index]
        var row = OtherRow(
            itemID: item.id.uuidString, exerciseID: item.exerciseID, name: catalog.resolve(item.exerciseID).name, current: current, shown: shown,
            done: item.isDone && !item.skipped, skipped: false, conditioning: nil, block: nil, setsDone: nil, setsCount: nil,
            options: ItemOptionsView(ItemOptions.of(index, in: live, current: current, catalog: catalog)))
        switch ItemProgress.of(item, distance: distance) {
        case .skipped: row.skipped = true
        case .conditioning(let summary): row.conditioning = summary
        case .block(let block): row.block = block.label
        case .sets(let done, let total):
            row.setsDone = done
            row.setsCount = total
        }
        return row
    }

    // MARK: The dock

    /// What fills the bottom, as iOS's `BottomPanel` picks it: the rest while its time runs, else the mobility question or the
    /// set in front, else Undo and Finish.
    private func dock() throws(LiftCoreError) -> DockView {
        let logged = lastLogged?.uuidString
        if let rest = live.activeRest(now: moment.now) {
            return DockView(kind: "rest", logger: nil, rest: try restView(rest), mobility: nil, undo: nil, logged: logged)
        }
        guard let position = live.current else {
            let undo = JustLoggedFacts.undoable(in: live).map { JustLoggedView($0, in: live) }
            return DockView(kind: "done", logger: nil, rest: nil, mobility: nil, undo: undo, logged: logged)
        }
        if mobility.asks(live) {
            return DockView(kind: "mobility", logger: nil, rest: nil, mobility: mobility.text(live, now: moment.now), undo: nil, logged: logged)
        }
        return DockView(
            kind: "logger", logger: try logger(item: position.item, set: position.set), rest: nil, mobility: nil, undo: nil, logged: logged)
    }

    private func restView(_ rest: RestState) throws(LiftCoreError) -> RestView {
        let next = NextSetFacts.after(rest, in: live, catalog: catalog, increments: { increments(for: $0) })
        return RestView(
            startedMillis: Self.millis(rest.started), endsAtMillis: Self.millis(rest.endsAt),
            filler: rest.filler.map { catalog.resolve($0).name }, fillerID: rest.filler,
            logged: JustLoggedFacts.after(rest, in: live).map { JustLoggedView($0, in: live) },
            message: live.nextSetMessage, next: try next.map { facts throws(LiftCoreError) in try nextSet(facts) },
            upNext: live.current.map { catalog.resolve(live.items[$0.item].exerciseID).name })
    }

    private func nextSet(_ facts: NextSetFacts) throws(LiftCoreError) -> NextSetView {
        let exercise = catalog.resolve(facts.exerciseID)
        return NextSetView(
            warmup: facts.warmup, fast: facts.fast, number: facts.number, count: facts.count, style: facts.style?.rawValue,
            exercise: facts.otherExercise ? exercise.name : nil, repOut: facts.repOut, stopAtFormBreakdown: facts.stopAtFormBreakdown,
            target: try SetLineView(SetLineFacts.firstSet(facts.target, exercise: exercise, unit: unit), plus: facts.repOut, unit: unit),
            platesPerSide: try Self.finite(facts.platesPerSide), plateUnit: facts.plateUnit.rawValue, bar: try Self.finite(facts.barWeight))
    }

    /// The controls the set's exercise has (iOS's `SetLogger`): conditioning and the sauna have their own.
    static func controls(of item: LiveItem, exercise: Exercise) -> LoggerControls { LoggerControls.of(item, exercise: exercise) }

    private func logger(item index: Int, set setIndex: Int) throws(LiftCoreError) -> LoggerView {
        let item = live.items[index]
        let set = item.sets[setIndex]
        let exercise = catalog.resolve(item.exerciseID)
        let increments = increments(for: exercise)
        let controls = Self.controls(of: item, exercise: exercise)
        let strength = controls == .strength
        let header = LoggerHeader.of(
            item, set: setIndex, exercise: exercise, draftLoadKg: draft.loadKg, increments: increments,
            lastTime: { number in
                LastTime.set(analysis.history[exercise.id] ?? [], setNumber: number, today: moment.today, timeZone: moment.zone)
            })
        let load = strength ? LoadReading.shown(kg: draft.loadKg, unit: unit, basis: exercise.loadBasis) : nil
        let hasLoad = load != nil
        // The parts filled in for this set only: another set's belong to it. So do a cardio piece's clock and numbers.
        let parts = draft.setID == set.id ? draft.parts : nil
        let cardio = controls == .conditioning && draft.cardio?.setID == set.id ? draft.cardio : nil
        let target = set.prescription.targetReps
        var partsShown: PartsView?
        if strength, let parts { partsShown = try partsView(parts, firstLoad: draft.loadKg, basis: exercise.loadBasis, increments: increments) }
        return LoggerView(
            itemID: item.id.uuidString, setID: set.id.uuidString, controls: controls.rawValue, header: try headerView(header, exercise: exercise),
            platesPerSide: try Self.finite(header.platesPerSide), plateUnit: increments.gym.unit.rawValue,
            load: try load.map { reading throws(LiftCoreError) in try LoadView(reading, unit: unit) },
            loadTitle: hasLoad ? Self.loadTitle(exercise.loadBasis) : nil, reps: draft.reps,
            kind: Self.kind(set.prescription.kind),
            compactLoadTitle: hasLoad && LoggerControls.compactShowsLoadTitle(basis: exercise.loadBasis),
            compactRepsTitle: LoggerControls.compactShowsRepsTitle(kind: set.prescription.kind),
            styled: set.prescription.style != nil,
            parts: partsShown,
            missed: strength ? SessionDraft.missedChoices(target: target) : [],
            asksMissed: strength && dockState.asksMissed,
            seconds: controls == .timed ? set.prescription.seconds : nil,
            timerStartedMillis: (controls == .conditioning ? cardio?.started : draft.timerStart).map(Self.millis), unilateral: exercise.unilateral,
            conditioning: cardio.flatMap { cardioView($0, item: index) },
            heat: controls == .heat ? try heatView(item) : nil,
            test: controls == .test ? test.map(MobilityTestView.init) : nil,
            testBest: item.mobilityTest.flatMap { test in analysis.agility.counted[test].map { test.words($0.value) } },
            refused: dockState.refusals.numbers, refusedNews: dockState.refusals.news)
    }

    // MARK: Cardio

    /// The piece as far as it's got. What it says is said where it's of use, as on iOS: what to note until Done, what's blank after.
    private func cardioView(_ cardio: CardioDraft, item index: Int) -> ConditioningView? {
        guard let plan = live.items[index].plan.conditioning else { return nil }
        let stage = cardio.stage
        // How far they got is the amount alone.
        let fields = stage == .howFar ? [.amount] : cardio.fields
        return ConditioningView(
            summary: plan.summary, minutes: plan.minutes, stage: stage.rawValue,
            fields: Self.cardioFields(fields, of: cardio),
            needsNumbers: cardio.needsNumbers, noteForTheEnd: stage == .ready || stage == .running ? cardio.noteForTheEnd : nil,
            missingNumbers: stage == .confirming ? cardio.missingNumbers : nil, offersKeepGoing: live.offersKeepGoing(cardio, item: index))
    }

    static func cardioFields(_ fields: [CardioDraft.Field], of cardio: CardioDraft) -> [CardioFieldView] {
        fields.map { field in
            CardioFieldView(
                field: field.rawValue, label: cardio.label(field), number: cardio.number(field), blank: cardio.value(field) == nil,
                symbol: cardio.symbol(field), labelSaysUnit: cardio.caption(field) == cardio.label(field),
                typedText: cardio.typedText(field), accepts: cardio.accepts(field))
        }
    }

    static func loadTitle(_ basis: LoadBasis) -> String {
        switch basis {
        case .bodyweightPlus: "added"
        case .assisted: "assistance"
        case .perHand: "eachHand"
        default: "weight"
        }
    }

    private func headerView(_ header: LoggerHeader, exercise: Exercise) throws(LiftCoreError) -> HeaderView {
        var view = HeaderView(
            label: "", number: nil, count: nil, reps: nil, stopAtFormBreakdown: false, style: nil,
            lastTime: nil)
        if let last = header.lastTime {
            view.lastTime = try SetLineView(SetLineFacts.logged(last, exercise: exercise, unit: unit), plus: false, unit: unit)
        }
        switch header.label {
        case .warmup(let number, let count):
            (view.label, view.number, view.count) = ("warmup", number, count)
        case .fast(let number, let count):
            (view.label, view.number, view.count) = ("fast", number, count)
        case .repOut(let stop):
            view.label = "repOut"
            view.stopAtFormBreakdown = stop
        case .pickWeight(let reps):
            (view.label, view.reps) = ("pickWeight", reps)
        case .findingWeight(let number, let count):
            (view.label, view.number, view.count) = ("findingWeight", number, count)
        case .work(let number, let count, let style):
            (view.label, view.number, view.count, view.style) = ("work", number, count, style?.rawValue)
        }
        return view
    }

    /// A styled set's parts as the dock's or a correction's draft has them; `firstLoad` is that draft's weight.
    func partsView(_ parts: PartsDraft, firstLoad: Double, basis: LoadBasis, increments: GymIncrements) throws(LiftCoreError) -> PartsView {
        var shown: [PartView] = []
        let facts = SetLineFacts.parts(parts.parts, style: parts.style, unit: unit, guessed: parts.guesses)
        for (part, drafted) in zip(facts, parts.parts) {
            // A drop's weight is read as the exercise's basis words it, from the kilograms the draft holds.
            let load = part.amount == nil ? nil : try LoadView(kg: drafted.loadKg, basis: basis, unit: unit)
            shown.append(try PartView(part, load: load))
        }
        return PartsView(
            style: parts.style.rawValue, parts: shown, canAddBurst: parts.canAddBurst, canRemoveBurst: parts.canRemoveBurst,
            empty: parts.emptyFact(firstLoad: firstLoad, increments: increments).map(Self.token))
    }

    // MARK: The sauna

    /// Thermometers read in Fahrenheit where weights are in pounds (iOS's `AppModel.fahrenheit`: the profile's unit, else the gym's; a
    /// snapshot always has a profile).
    var fahrenheit: Bool { Self.fahrenheit(snapshot) }

    static func fahrenheit(_ snapshot: LiftSnapshot) -> Bool { snapshot.profile.units.weight == .lb }

    /// Today's dose for a room, from the sauna's history.
    static func heatPlan(_ analysis: LiftAnalysis, room: String, fahrenheit: Bool) -> HeatDose.Plan {
        HeatDose.plan(analysis.heat, room: room, fahrenheit: fahrenheit)
    }

    private func heatView(_ item: LiveItem) throws(LiftCoreError) -> HeatView {
        let fahrenheit = fahrenheit
        let room = item.exerciseID
        let plan = Self.heatPlan(analysis, room: room, fahrenheit: fahrenheit)
        let mine = heat?.itemID == item.id ? heat : nil
        // The thermometer as it shows, read or not.
        let celsius = mine?.temperatureC ?? plan.temperatureC
        let shown = { (celsius: Double) in HeatEntry.shown(celsius, fahrenheit: fahrenheit) }
        let explanation: HeatExplanationView
        switch HeatEntry.explanation(plan, today: celsius, room: room) {
        case .first(let minutes, let usual):
            explanation = HeatExplanationView(first: true, minutes: minutes, shown: shown(usual), change: nil, today: nil)
        case .last(let minutes, let last, let change, let comparison):
            explanation = HeatExplanationView(
                first: false, minutes: minutes, shown: last.map(shown), change: Self.token(change), today: comparison.map(Self.token))
        }
        let minutes = plan.minutes(at: celsius, room: room)
        let started = mine?.started.map(Self.millis)
        let finished = mine?.finished != nil
        return HeatView(
            shown: shown(celsius), fahrenheit: fahrenheit, minutes: minutes, explanation: explanation, startedMillis: started,
            // iOS's countdown runs to the start plus the minutes aimed for, and goes when Done is tapped: nil then, so a clock
            // reading it doesn't count on past the end.
            endsAtMillis: finished ? nil : started.map { $0 + Int64(minutes) * 60_000 }, finished: finished)
    }

    /// What the last time's rating changed: more, same or less (a plan with no last time has none, and says same).
    static func token(_ change: HeatDose.Plan.Change) -> String {
        switch change {
        case .more: "more"
        case .less: "less"
        case .same, .first: "same"
        }
    }

    static func token(_ comparison: HeatEntry.Explanation.Comparison) -> String {
        switch comparison {
        case .hotter: "hotter"
        case .cooler: "cooler"
        }
    }

    // MARK: The correction

    /// A correction as it stands: the set exactly as it was logged, on the exercise it was done on. Nil when the set isn't a logged one.
    func editView(_ edit: LiftApp.EditState) throws(LiftCoreError) -> EditView? {
        guard let index = live.item(edit.itemID), let setIndex = live.items[index].sets.firstIndex(where: { $0.id == edit.setID }),
            let logged = live.items[index].sets[setIndex].logged
        else { return nil }
        let exercise = catalog.resolve(logged.exerciseID)
        let increments = increments(for: exercise)
        // A cardio piece has its own numbers, whatever its exercise is loaded with.
        let load = edit.draft.cardio == nil ? LoadReading.shown(kg: edit.draft.loadKg, unit: unit, basis: exercise.loadBasis) : nil
        let hasLoad = load != nil
        var parts: PartsView?
        if let drafted = edit.draft.parts {
            parts = try partsView(drafted, firstLoad: edit.draft.loadKg, basis: exercise.loadBasis, increments: increments)
        }
        return EditView(
            itemID: edit.itemID.uuidString, setID: edit.setID.uuidString, name: exercise.name,
            load: try load.map { reading throws(LiftCoreError) in try LoadView(reading, unit: unit) },
            // iOS's correction sheet titles every load "Weight", whatever the basis (the dock's logger says added, assistance, each hand).
            loadTitle: hasLoad ? "weight" : nil, reps: edit.draft.reps, rating: edit.rating?.rawValue,
            kind: Self.kind(logged.kind),
            parts: parts, cardio: edit.draft.cardio.map { Self.cardioFields($0.fields, of: $0) }, refused: edit.refusals.numbers,
            refusedNews: edit.refusals.news)
    }

    /// warmup, fast, repOut or rated: the same token for a prescription's kind and a logged set's.
    static func kind(_ kind: SetKind) -> String {
        switch kind {
        case .warmup: "warmup"
        case .fast: "fast"
        default: kind.isRated ? "rated" : "repOut"
        }
    }

    static func token(_ empty: PartsDraft.Empty) -> String {
        switch empty {
        case .noBursts: "noBursts"
        case .noDrops: "noDrops"
        case .nothingLighter: "nothingLighter"
        }
    }

    // MARK: Numbers JSON can hold

    static func finite(_ value: Double?) throws(LiftCoreError) -> Double? {
        if let value, !value.isFinite { throw .storage("A number that isn't finite: \(value)") }
        return value
    }

    static func finite(_ values: [Double]?) throws(LiftCoreError) -> [Double]? {
        for value in values ?? [] where !value.isFinite { throw .storage("A number that isn't finite: \(value)") }
        return values
    }
}

// MARK: - The facts as views

extension ItemOptionsView {
    init(_ options: ItemOptions) {
        self.init(
            doNow: options.doNow, swap: options.swap, addSet: options.addSet, weightSteps: options.weightSteps, split: options.split,
            straighten: options.straighten, skip: options.skip)
    }
}

extension LiveSession {
    /// The id of the set Undo takes back.
    var undoableSetID: UUID? { undoableSet.map { items[$0.item].sets[$0.set].id } }
}

extension JustLoggedView {
    init(_ facts: JustLoggedFacts, in live: LiveSession) {
        let undoes = facts.undoable ? live.undoableSetID?.uuidString : nil
        self.init(
            warmup: facts.warmup, fast: facts.fast, number: facts.number, rating: facts.rating?.rawValue, ratingLabel: facts.rating?.label,
            repOutReps: facts.repOutReps, undoes: undoes)
    }
}

extension PartView {
    init(_ part: SetLineFacts.Part, load: LoadView? = nil) throws(LiftCoreError) {
        self.init(reps: part.reps, amount: try LiveSessionBuilder.finite(part.amount), load: load, guess: part.guess)
    }
}

extension SessionGlanceView {
    fileprivate init(_ glance: SessionGlance, unit: WeightUnit) throws(LiftCoreError) {
        self.init(
            exercise: glance.name, position: nil, style: nil, target: nil, words: nil, short: glance.short, mobilityTest: false,
            openUntilMillis: LiveSessionBuilder.millis(glance.openUntil))
        switch glance.up {
        case nil: break
        case .set(let place, let style, let line):
            position = PositionView(place)
            self.style = style?.rawValue
            // A rep-out's target reads "8" here, as on iOS's Lock Screen: the plus is the page's.
            target = try SetLineView(line, plus: false, unit: unit)
        case .words(let words): self.words = words
        case .mobilityTest: mobilityTest = true
        }
    }
}

extension SetLineView {
    /// A set's value as `SetLineFacts` has it, a rep-out's with the `plus` that reads "8+".
    init(_ facts: SetLineFacts, plus: Bool, unit: WeightUnit) throws(LiftCoreError) {
        var parts: [PartView] = []
        for part in facts.parts { parts.append(try PartView(part)) }
        switch facts.amount {
        case .duration(let seconds):
            self.init(kind: "duration", seconds: seconds, reps: 0, load: nil, parts: parts, plus: false)
        case .reps(let reps):
            self.init(kind: "reps", seconds: nil, reps: reps, load: nil, parts: parts, plus: plus)
        case .load(let reading, let reps):
            self.init(kind: "load", seconds: nil, reps: reps, load: try LoadView(reading, unit: unit), parts: parts, plus: plus)
        }
    }
}
