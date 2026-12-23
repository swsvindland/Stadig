import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// The current set: load and reps already filled in, then one tap to rate it.
struct SetLogger: View {
    @Environment(AppModel.self) private var model
    @Environment(\.sessionScale) private var scale
    @Environment(\.dynamicTypeSize) private var dynamicType
    let itemIndex: Int
    let setIndex: Int

    /// The load, reps and a timed set's clock, shared with Floor mode.
    @Environment(SetDraft.self) private var draft
    @State private var askMissed = false

    var body: some View {
        if let live = model.live, live.items.indices.contains(itemIndex), live.items[itemIndex].sets.indices.contains(setIndex) {
            let item = live.items[itemIndex]
            let set = item.sets[setIndex]
            let exercise = model.catalog.resolve(item.exerciseID)
            VStack(alignment: .leading, spacing: 12) {
                // A test isn't a set: its controls say what it is.
                if let test = item.mobilityTest {
                    if scale.isLarge { Text(test.label).font(scale.titleFont).lineLimit(1) }
                } else if item.plan.conditioning != nil {
                    // Nor is a cardio piece: "Set 1 of 1" says nothing about twenty minutes on a bike.
                    if scale.isLarge { Text(exercise.name).font(scale.titleFont).lineLimit(1) }
                } else {
                    header(item: item, set: set, exercise: exercise)
                }
                switch LoggerControls.of(item, exercise: exercise) {
                case .conditioning:
                    if let conditioning = item.plan.conditioning { CardioControls(itemIndex: itemIndex, setID: set.id, plan: conditioning) }
                case .heat:
                    HeatControls(itemIndex: itemIndex, room: item.exerciseID)
                case .test:
                    if let test = item.mobilityTest { MobilityTestControls(itemIndex: itemIndex, test: test) }
                case .timed:
                    timedControls(set: set, exercise: exercise)
                case .strength:
                    strengthControls(set: set, exercise: exercise)
                }
            }
            .sessionDock()
            .onAppear { draft.prepare(item: itemIndex, set: setIndex, model: model) }
            // A cardio piece's clock can stop without a tap here: a set of something else logged on the Watch.
            .onChange(of: [item.cardioStarted, item.cardioEnded]) { draft.prepare(item: itemIndex, set: setIndex, model: model) }
        }
    }

    // MARK: Pieces

    private func header(item: LiveItem, set: LiveSet, exercise: Exercise) -> some View {
        let facts = LoggerHeader.of(
            item, set: setIndex, exercise: exercise, draftLoadKg: draft.load, increments: model.gymForToday.increments(for: exercise),
            lastTime: { model.lastTime(exercise, setNumber: $0) })
        let label: String =
            switch facts.label {
            case .warmup(let number, let count): "Warm-up \(number) of \(count)"
            case .fast(let number, let count): "Fast \(number) of \(count)"
            case .repOut(let stop): stop ? "Rep-out: stop when your form starts to slip" : "Rep-out: as many good reps as you can"
            case .pickWeight(let reps): "Pick a weight you think you can do for \(reps)"
            case .findingWeight(let number, let count): "Finding your weight · set \(number) of \(count)"
            case .work(let number, let count, let style): style.map { "\($0.label) · set \(number) of \(count)" } ?? "Set \(number) of \(count)"
            }
        // The phone names the exercise above the dock: the dock says which set, and what it was last time.
        let last = facts.lastTime
        let plates = Format.plates(facts.platesPerSide, unit: model.gymForToday.increments(for: exercise).gym.unit)
        return VStack(alignment: .leading, spacing: 4) {
            if scale.isLarge {
                Text(exercise.name).font(scale.titleFont).lineLimit(1)
            }
            // The plates under the set at the largest text sizes, where side by side cuts both short.
            let layout =
                dynamicType.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            layout {
                Text(last.map { "\(label) · last time \(Format.logged($0, exercise: exercise, unit: model.gym.unit))" } ?? label)
                    .eyebrow()
                    .lineLimit(dynamicType.isAccessibilitySize ? 3 : 2)
                if !dynamicType.isAccessibilitySize { Spacer(minLength: 4) }
                if let plates { Text(plates).font(.caption.monospacedDigit()).foregroundStyle(Ink.text2).lineLimit(1) }
            }
            // The phone's set list says it under the set marked Now.
            if let note = set.note, scale.isLarge { Text(note).font(.footnote.weight(.semibold)).foregroundStyle(Ink.words(.accentColor)) }
        }
    }

    private func strengthControls(set: LiveSet, exercise: Exercise) -> some View {
        @Bindable var draft = draft
        let increments = model.gymForToday.increments(for: exercise)
        let hasLoad = exercise.loadBasis.showsLoad
        return VStack(spacing: 12) {
            HStack(spacing: 8) {
                if hasLoad {
                    LoadControl(
                        title: Self.loadTitle(exercise), load: $draft.load, increments: increments, basis: exercise.loadBasis,
                        identifier: "logger.load", keys: (.downArrow, .upArrow),
                        showsTitle: scale.isLarge || LoggerControls.compactShowsLoadTitle(basis: exercise.loadBasis))
                }
                Stepperish(
                    title: set.prescription.kind == .repOut ? "Reps done" : "Reps", value: "\(draft.reps)",
                    minus: { draft.stepReps(by: -1) }, plus: { draft.stepReps(by: 1) },
                    entry: .init(unit: "reps", text: "\(draft.reps)") { text in if let n = Stepperish.typedReps(text) { draft.reps = n } },
                    identifier: "logger.reps", keys: ("-", "="),
                    showsTitle: scale.isLarge || LoggerControls.compactShowsRepsTitle(kind: set.prescription.kind)
                )
                .frame(maxWidth: hasLoad ? (scale.isLarge ? 260 : 132) : .infinity)
            }
            // Once the draft is this set's: drawn before it's prepared, it would show the last set's parts.
            if draft.setID == set.id, let parts = Binding($draft.styledParts) {
                SetPartsRow(
                    parts: parts, firstLoad: draft.load, firstReps: set.prescription.targetReps, increments: increments, basis: exercise.loadBasis,
                    identifier: "logger")
            }
            switch set.prescription.kind {
            case .warmup, .fast:
                Button {
                    log(rating: nil)
                } label: {
                    Text("Done").font(.headline).frame(maxWidth: .infinity)
                }
                .primaryAction().controlSize(.large)
                .keyboardShortcut(scale.shortcut(.return))
                .accessibilityIdentifier("logger.done")
            case .repOut:
                Button {
                    log(rating: nil)
                } label: {
                    Text("Log \(draft.reps) reps").font(.headline).frame(maxWidth: .infinity)
                }
                .primaryAction().controlSize(.large)
                .keyboardShortcut(scale.shortcut(.return))
                .accessibilityIdentifier("logger.logRepOut")
            default:
                // Left out at the largest text sizes, where the dock already fills most of the screen.
                if !scale.isLarge && !dynamicType.isAccessibilitySize {
                    Text(
                        set.prescription.style == nil
                            ? "How did it feel? One tap logs the set and starts your rest."
                            : "How did the first set feel? One tap logs it all and starts your rest."
                    )
                    .font(.caption).foregroundStyle(Ink.text2)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                }
                RatingButtons { rating in
                    if rating == .red, draft.missedOpensSheet(target: set.prescription.targetReps) { askMissed = true } else { log(rating: rating) }
                }
                .confirmationDialog("How many did you get?", isPresented: $askMissed, titleVisibility: .visible) {
                    ForEach(SessionDraft.missedChoices(target: set.prescription.targetReps), id: \.self) { n in
                        Button("\(n) reps") {
                            draft.reps = n
                            log(rating: .red)
                        }
                    }
                } message: {
                    Text("Missed reps are just data. The next set adjusts.")
                }
            }
        }
    }

    static func loadTitle(_ exercise: Exercise) -> String {
        switch exercise.loadBasis {
        case .bodyweightPlus: "Added"
        case .assisted: "Assistance"
        case .perHand: "Each hand"
        default: "Weight"
        }
    }

    private func timedControls(set: LiveSet, exercise: Exercise) -> some View {
        VStack(spacing: 10) {
            // A warm-up's and the sauna's climb, shown as they happen.
            if let item = model.live?.items[itemIndex], item.plan.block == .warmup || item.plan.block == .recovery {
                HeartRateLine()
            }
            if let seconds = set.prescription.seconds {
                if let timerStart = draft.timerStart {
                    let end = timerStart.addingTimeInterval(TimeInterval(seconds))
                    Text(timerInterval: Date()...max(Date(), end), countsDown: true)
                        .numeral(scale.clockSize, weight: .heavy)
                        .foregroundStyle(Ink.text)
                        .frame(maxWidth: .infinity)
                } else {
                    Button {
                        draft.timerStart = Date()
                    } label: {
                        Label("Start \(Format.duration(seconds))", systemImage: "timer").frame(maxWidth: .infinity)
                    }
                    .secondaryAction()
                    .controlSize(.large)
                    .accessibilityIdentifier("logger.startTimer")
                }
            } else {
                Measure(value: "\(set.prescription.targetReps)", unit: exercise.unilateral ? "reps each side" : "reps", size: 30)
            }
            Button {
                draft.logTimed(item: itemIndex, set: setIndex, model: model)
            } label: {
                Text("Done").font(.headline).frame(maxWidth: .infinity)
            }
            .primaryAction()
            .controlSize(.large)
            .keyboardShortcut(scale.shortcut(.return))
            .accessibilityIdentifier("logger.done")
        }
    }

    // MARK: Logic

    private func log(rating: SetRating?) {
        draft.log(item: itemIndex, set: setIndex, rating: rating, model: model)
    }
}

/// The load: − and + step through what the gym can make (hold to keep going), and a tap on the
/// number types it in.
struct LoadControl: View {
    let title: String
    @Binding var load: Double
    let increments: GymIncrements
    let basis: LoadBasis
    var identifier: String?
    /// The keys for − and + in the session's large layout.
    var keys: (minus: KeyEquivalent, plus: KeyEquivalent)?
    var showsTitle = true

    var body: some View {
        let unit = increments.gym.unit
        let parts = Format.load(load, unit: unit, basis: basis).split(separator: " ", maxSplits: 1).map(String.init)
        Stepperish(
            title: title, value: parts.first ?? "", unit: parts.count > 1 ? parts[1] : nil,
            minus: { load = increments.step(load, direction: -1) },
            plus: { load = increments.step(load, direction: 1) },
            entry: .init(unit: unit.symbol, text: Format.number(unit.fromKilograms(load), digits: 2), decimal: true) { text in
                if let typed = Self.typedLoad(text, increments: increments) { load = typed }
            },
            identifier: identifier, keys: keys, showsTitle: showsTitle)
    }

    /// A typed load in kilograms, as typed (to a hundredth of the unit), not rounded to the gym's
    /// steps: the person knows what they lifted, and a machine with finer steps, an add-on weight or
    /// a fractional plate makes loads the steps don't. − and + carry on from it onto the steps. Nil
    /// for anything that isn't a number, is negative, or is past `GymIncrements.maximumLoadKg` (a
    /// slip, a few extra digits). A decimal comma reads as a point.
    static func typedLoad(_ text: String, increments: GymIncrements) -> Double? {
        let unit = increments.gym.unit
        guard let value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) else { return nil }
        return SessionEntry.load(value, unit: unit)
    }
}

/// A − value + control, big enough for gym hands. With an entry, a tap on the value types it.
struct Stepperish: View {
    /// Typing a value in: its unit, the text to start from, and what to do with the result.
    struct Entry {
        var unit: String
        var text: String
        var decimal = false
        /// What it can be, said in place of "In <unit>".
        var note: String?
        /// Whether what's typed can be taken. Until it can, Set is off and the box stays open over the note.
        var takes: (String) -> Bool = { _ in true }
        var apply: (String) -> Void
    }

    let title: String
    let value: String
    /// Set smaller beside the value: "kg".
    var unit: String?
    let minus: () -> Void
    let plus: () -> Void
    var entry: Entry?
    /// For UI tests: the value is "<identifier>", its buttons "<identifier>Less" and "<identifier>More",
    /// and the typing alert's field and button "<identifier>Field" and "<identifier>Set".
    var identifier: String?
    /// The keys for − and + in the session's large layout.
    var keys: (minus: KeyEquivalent, plus: KeyEquivalent)?
    /// The title over the value; the phone's dock leaves it off, where the unit says enough.
    var showsTitle = true
    /// A row with its title at the start and a smaller number, for what's put right now and then.
    var quiet = false
    /// The unit after the title, where two of these share the phone's dock: beside "2:30", "/500 m" takes most of the room.
    var unitInTitle = false
    /// The value for VoiceOver where it isn't the number and its unit: one left blank, or whose title says the unit.
    var spoken: String?
    @Environment(\.sessionScale) private var scale
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var typing = false
    @State private var typed = ""
    /// Set was pressed on something that can't be taken, where the system's alert has no disabled buttons.
    @State private var refused = false

    /// Typed reps: a whole number from 0, at most 100.
    static func typedReps(_ text: String) -> Int? {
        guard let n = Int(text.trimmingCharacters(in: .whitespaces)) else { return nil }
        return SessionEntry.reps(n)
    }

    private var spokenValue: String { spoken ?? unit.map { "\(value) \($0)" } ?? value }
    private var height: CGFloat { quiet ? 44 : scale.isLarge ? 96 : 72 }
    private var stepWidth: CGFloat { quiet ? max(44, scale.stepButton) : scale.stepButton }
    private var numeral: CGFloat { quiet ? (scale.isLarge ? 30 : 24) : scale.isLarge ? 64 : 44 }

    var body: some View {
        // A quiet one's title goes over it at the accessibility sizes, where beside it neither has the room.
        let layout = quiet && !dynamicType.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            if quiet {
                Text(title).font(.subheadline).foregroundStyle(Ink.text2).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
            } else if showsTitle {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(title).eyebrow()
                    // As it's written, not in capitals: "km" and "m".
                    if unitInTitle, let unit { Text(unit).font(.caption2.weight(.semibold)).foregroundStyle(Ink.text3) }
                }
                .lineLimit(1)
                .padding(.top, 6)
            }
            HStack(spacing: 0) {
                Button(action: minus) {
                    // The control's full height to hit, though the glyph is small.
                    Image(systemName: "minus").font(.title3.weight(.medium)).frame(width: stepWidth, height: height).contentShape(.rect)
                }
                .buttonStyle(.plain)
                // Its width held outside the button too: Vision Pro's plain button gives way to the
                // number beside it, leaving − and + half over the field's edges.
                .frame(width: stepWidth)
                .foregroundStyle(Ink.text2)
                .buttonRepeatBehavior(.enabled)
                .hoverHighlight()
                .keyboardShortcut(keys.flatMap { scale.shortcut($0.minus) })
                .accessibilityLabel("Less \(title.lowercased())")
                .accessibilityIdentifier(identifier.map { "\($0)Less" } ?? "")
                Button {
                    guard let entry else { return }
                    typed = entry.text
                    typing = true
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(value).numeral(numeral, weight: .heavy).foregroundStyle(Ink.text)
                        if let unit, !unitInTitle {
                            Text(unit).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text2).lineLimit(1)
                        }
                    }
                    .frame(minWidth: 28, maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .hoverHighlight()
                .disabled(entry == nil)
                // The number wins the space over the buttons.
                .layoutPriority(1)
                // By name: alone, a number says nothing of what it's of, and a blank one is read as a dash.
                .accessibilityLabel(title)
                .accessibilityValue(spokenValue)
                .accessibilityHint(entry == nil ? "" : "Type a value")
                .accessibilityIdentifier(identifier ?? "")
                Button(action: plus) {
                    Image(systemName: "plus").font(.title3.weight(.medium)).frame(width: stepWidth, height: height).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .frame(width: stepWidth)
                .foregroundStyle(Ink.text2)
                .buttonRepeatBehavior(.enabled)
                .hoverHighlight()
                .keyboardShortcut(keys.flatMap { scale.shortcut($0.plus) })
                .accessibilityLabel("More \(title.lowercased())")
                .accessibilityIdentifier(identifier.map { "\($0)More" } ?? "")
            }
            .frame(minHeight: height)
            .frame(maxWidth: quiet && !dynamicType.isAccessibilitySize ? (scale.isLarge ? 260 : 190) : nil)
        }
        .alert(title, isPresented: $typing) {
            TextField(title, text: $typed)
                .fieldKeyboard(entry?.decimal == true ? .decimal : .number)
                .accessibilityIdentifier(identifier.map { "\($0)Field" } ?? "")
            Button("Set") {
                guard let entry else { return }
                if entry.takes(typed) { entry.apply(typed) } else { refused = true }
            }
            .disabled(entry?.takes(typed) == false)
            .accessibilityIdentifier(identifier.map { "\($0)Set" } ?? "")
            Button("Cancel", role: .cancel) {}
        } message: {
            if let note = entry?.note {
                Text(note)
            } else if let unit = entry?.unit, !unit.isEmpty {
                Text("In \(unit)")
            }
        }
        .onChange(of: typing) {
            guard !typing, refused else { return }
            refused = false
            // After this update: back to true within it, the alert would never have been seen to close.
            Task { typing = true }
        }
        .padding(.horizontal, 2)
        .background(quiet ? Color.clear : .insetBackground, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: plus()
            case .decrement: minus()
            @unknown default: break
            }
        }
    }
}

/// How the session felt: what feeds the hidden Fatigue Budget. Asked between Finish and the summary,
/// as a page of the session's own: energy, soreness and any joint that hurt, then Save session.
struct FeedbackSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var soreness = 1
    @State private var energy = 3
    @State private var pain: Set<Joint> = []

    private static let energies: [(value: Int, label: String)] = [(1, "Drained"), (2, "Low"), (3, "OK"), (4, "Good"), (5, "Great")]
    private static let soreness: [(value: Int, label: String)] = [(0, "None"), (1, "A little"), (2, "Sore"), (3, "Very")]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SheetHeading(
                        eyebrow: model.live.map { "\($0.plan.title) · Finish" }, title: "How was it?",
                        detail: "Three taps. The next sessions fit how you came in and how it went.")
                    VStack(alignment: .leading, spacing: 10) {
                        SectionEyebrow("Energy")
                        InkSegmented(options: Self.energies, selection: $energy)
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 10) {
                        SectionEyebrow("Coming in, how sore were you?")
                        InkSegmented(options: Self.soreness, selection: $soreness)
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 10) {
                        SectionEyebrow("Any joint pain?", detail: pain.isEmpty ? "None" : "\(pain.count) picked")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                            ForEach(Joint.allCases) { joint in
                                ChoiceChip(
                                    title: joint.label, isOn: pain.contains(joint), identifier: "feedback.joint\(joint.rawValue.identifierSuffix)"
                                ) {
                                    if pain.contains(joint) { pain.remove(joint) } else { pain.insert(joint) }
                                }
                            }
                        }
                    }
                    .card()
                    Text(
                        "Feeling beat up and stalling means less whole-body fatigue next block before less work. Pain that persists or worsens means a physio."
                    )
                    .font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .readableWidth(620)
            }
            .inkSheet {
                SheetBar(label: "Back to the session", identifier: "feedback.back") { dismiss() }
            } foot: {
                SheetFoot {
                    Button {
                        dismiss()
                        model.finish(feedback: SessionFeedback(soreness: soreness, jointPain: Joint.allCases.filter(pain.contains), energy: energy))
                    } label: {
                        Text("Save session").frame(maxWidth: .infinity)
                    }
                    .primaryAction()
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("feedback.save")
                }
            }
        }
        .sheetFrame()
        .presentationDetents([.large])
    }
}

/// Swaps an exercise for the rest of the session: same movement first, filtered by the gym and
/// injuries, each with why it fits (`SwapReason`).
struct SwapSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let index: Int
    @State private var query = ""

    var body: some View {
        NavigationStack {
            Group {
                if let live = model.live, live.items.indices.contains(index) {
                    list(current: model.catalog.resolve(live.items[index].exerciseID), injuries: model.analysis?.life.injuries ?? [])
                } else {
                    Color.clear
                }
            }
            .inkSheet {
                SheetBar(label: "Cancel", identifier: "swap.cancel") { dismiss() }
            }
        }
        .sheetFrame()
    }

    private func list(current: Exercise, injuries: [Injury]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SheetHeading(eyebrow: "Swap · for this session", title: current.name)
                InkSearchField(text: $query, prompt: "Search exercises", identifier: "swap.search")
                RowCard(title: query.isEmpty ? "Best fits in this gym" : "Matches") {
                    ForEach(options(for: current, injuries: injuries)) { exercise in
                        Button {
                            if let environment = model.environment {
                                model.update { $0.swap(item: index, to: exercise, environment: environment) }
                            }
                            dismiss()
                        } label: {
                            LinkRowLabel(title: exercise.name, caption: SwapReason.line(for: exercise, replacing: current, injuries: injuries))
                        }
                        .buttonStyle(.plain)
                        .hoverHighlight()
                        .accessibilityIdentifier("swap.option")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth(620)
        }
    }

    private func options(for current: Exercise, injuries: [Injury]) -> [Exercise] {
        SwapOptions.options(
            for: current, query: query, catalog: model.catalog, availability: model.gymForToday.availability, injuries: injuries,
            avoid: model.settings.avoid)
    }
}

/// Corrects a logged set: the weight, the reps, the rating, and a rest-pause or drop set's parts.
/// The sets still to come adjust again from the corrected numbers.
struct EditSetSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let itemIndex: Int
    let setIndex: Int
    /// The corrected numbers, started from the logged set's once the sheet appears.
    @State private var draft = SessionDraft()
    @State private var rating: SetRating?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            if let live = model.live, live.items.indices.contains(itemIndex), live.items[itemIndex].sets.indices.contains(setIndex),
                let logged = live.items[itemIndex].sets[setIndex].logged
            {
                // The exercise the set was done on, which a swap since may have replaced: its loads and steps.
                let exercise = model.catalog.resolve(logged.exerciseID)
                let increments = model.gymForToday.increments(for: exercise)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeading(eyebrow: "Correct a set", title: exercise.name)
                        HStack(spacing: 8) {
                            if exercise.loadBasis.showsLoad {
                                LoadControl(
                                    title: "Weight", load: correctedLoad, increments: increments,
                                    basis: exercise.loadBasis, identifier: "editSet.load")
                            }
                            Stepperish(
                                title: "Reps", value: "\(draft.reps)", minus: { draft.reps = max(0, draft.reps - 1) }, plus: { draft.reps += 1 },
                                entry: .init(unit: "reps", text: "\(draft.reps)") { text in if let n = Stepperish.typedReps(text) { draft.reps = n }
                                },
                                identifier: "editSet.reps"
                            )
                            .frame(maxWidth: exercise.loadBasis.showsLoad ? 140 : .infinity)
                        }
                        if let parts = Binding($draft.parts) {
                            SetPartsRow(
                                parts: parts, firstLoad: draft.loadKg, firstReps: logged.targetReps ?? logged.reps, increments: increments,
                                basis: exercise.loadBasis, identifier: "editSet")
                        }
                        Text("Tap a number to type it.").font(.caption).foregroundStyle(Ink.text3).padding(.horizontal, 4)
                        if logged.kind.isRated {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionEyebrow("How it felt")
                                InkSegmented(options: SetRating.allCases.map { (value: SetRating?.some($0), label: $0.label) }, selection: $rating)
                            }
                            .card()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .readableWidth(620)
                }
                .inkSheet {
                    SheetBar(label: "Cancel", identifier: "editSet.cancel") { dismiss() }
                } foot: {
                    SheetFoot {
                        Button {
                            // Bursts at the corrected weight; none done clears them.
                            let saved = draft.correctionArguments(basis: exercise.loadBasis)
                            if let environment = model.environment {
                                model.update { live in
                                    live.edit(
                                        item: itemIndex, set: setIndex, reps: saved.reps, loadKg: saved.loadKg, rating: rating,
                                        parts: saved.parts, environment: environment)
                                }
                            }
                            dismiss()
                        } label: {
                            Text("Save").frame(maxWidth: .infinity)
                        }
                        .primaryAction()
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("editSet.save")
                    }
                }
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    draft = SessionDraft.correcting(live.items[itemIndex].sets[setIndex], logged: logged, increments: increments)
                    rating = logged.rating
                }
            } else {
                ContentUnavailableView("Set not found", systemImage: "questionmark")
            }
        }
        .sheetFrame()
        .presentationDetents([.medium, .large])
    }

    /// The corrected weight. A rest-pause or drop set's parts follow it as they do in the logger, so a
    /// lighter weight never leaves a drop as heavy as it.
    private var correctedLoad: Binding<Double> {
        Binding(get: { draft.loadKg }, set: { draft.correctedLoad($0) })
    }
}

/// The Watch's latest reading and its zone.
struct HeartRateLine: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            if let bpm = model.currentHeartRate {
                let zone = model.heartRateZones.zone(for: bpm)
                HStack(spacing: 8) {
                    Image(systemName: "heart.fill").foregroundStyle(Ink.bad).symbolEffect(.pulse)
                    Text("\(Int(bpm))").numeral(22).foregroundStyle(Ink.text)
                    Text("Zone \(zone)").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Ink.raised, in: .capsule)
                    Spacer()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Heart rate \(Int(bpm)), zone \(zone)")
            }
        }
    }
}

/// The sauna or steam room: read the thermometer, and the time follows from the last session and
/// how it felt; afterwards, how this one felt. The reading is optional: left alone, it's the last
/// one, or 175 °F (80 °C) the first time, and that's what's kept.
struct HeatControls: View {
    @Environment(AppModel.self) private var model
    @Environment(\.sessionScale) private var scale
    let itemIndex: Int
    let room: String
    @State private var temperatureC: Double?
    @State private var started: Date?
    @State private var finished: Date?

    private var plan: HeatDose.Plan { HeatDose.plan(model.environment?.heat ?? [], room: room, fahrenheit: model.fahrenheit) }

    var body: some View {
        let plan = plan
        let celsius = temperatureC ?? plan.temperatureC
        let minutes = plan.minutes(at: celsius, room: room)
        let fahrenheit = model.fahrenheit
        VStack(spacing: 10) {
            HeartRateLine()
            if finished == nil {
                VStack(spacing: 10) {
                    Thermometer(celsius: celsius, fahrenheit: fahrenheit) { temperatureC = $0 }
                    HStack(alignment: .firstTextBaseline) {
                        Text("Aim for").font(.subheadline).foregroundStyle(Ink.text2)
                        Measure(value: "\(minutes)", unit: "min", size: 30)
                        Spacer()
                    }
                }
                Text(explanation(plan, today: celsius, minutes: minutes, fahrenheit: fahrenheit))
                    .font(.caption).foregroundStyle(Ink.text3).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let started {
                    let end = started.addingTimeInterval(TimeInterval(minutes * 60))
                    Text(timerInterval: Date()...max(Date(), end), countsDown: true)
                        .numeral(scale.clockSize, weight: .heavy)
                        .foregroundStyle(Ink.text)
                    Button {
                        finished = Date()
                    } label: {
                        Text("Done").font(.headline).frame(maxWidth: .infinity)
                    }
                    .primaryAction().controlSize(.large)
                    .keyboardShortcut(scale.shortcut(.return))
                    .accessibilityIdentifier("heat.done")
                } else {
                    Button {
                        started = Date()
                    } label: {
                        Label("Start \(minutes) min", systemImage: "timer").font(.headline).frame(maxWidth: .infinity)
                    }
                    .primaryAction().controlSize(.large)
                    .accessibilityIdentifier("heat.start")
                }
                Text(
                    "Leave whenever you feel dizzy or unwell, and drink water afterwards. Skip it after alcohol, and ask a doctor first if you have a heart condition or are pregnant."
                )
                .font(.caption2).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                SourcesLink([LiftSources.heat], screen: "heat").frame(maxWidth: .infinity, alignment: .leading)
            } else {
                SectionEyebrow("How was it?")
                HStack(spacing: 10) {
                    rating(.green, "Easy", "Could stay longer").keyboardShortcut(scale.shortcut("1"))
                    rating(.orange, "Just right", "Ready to leave").keyboardShortcut(scale.shortcut("2"))
                    rating(.red, "Too much", "Left early or felt rough").keyboardShortcut(scale.shortcut("3"))
                }
            }
        }
    }

    func rating(_ value: SetRating, _ label: String, _ detail: String) -> some View {
        Button {
            let end = finished ?? Date()
            // The thermometer as it shows, read or not, and without the timer the minutes it aimed for.
            let plan = plan
            let reading = temperatureC ?? plan.temperatureC
            let spent = HeatEntry.minutesSpent(started: started, ended: end, aimed: plan.minutes(at: reading, room: room))
            model.update { $0.logHeat(item: itemIndex, minutes: spent, temperatureC: reading, rating: value, now: end) }
        } label: {
            // As the set's ratings: a dot in its colour, Just right the filled accent.
            let filled = value == .orange
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    if !filled { Circle().fill(value.color).frame(width: 8, height: 8) }
                    Text(label).font(.subheadline.weight(.semibold))
                }
                Text(detail).font(.caption2).foregroundStyle(filled ? Ink.onAccent.opacity(0.85) : Ink.text2).multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .foregroundStyle(filled ? Ink.onAccent : Ink.text)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: scale.isLarge ? 96 : 64)
            .background(filled ? Color.accentColor : Ink.raised, in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .accessibilityLabel("\(label): \(detail)")
        .accessibilityIdentifier("heat.rating\(value.rawValue.identifierSuffix)")
    }

    /// Where today's minutes come from, in a line.
    func explanation(_ plan: HeatDose.Plan, today: Double, minutes: Int, fahrenheit: Bool) -> String {
        switch HeatEntry.explanation(plan, today: today, room: room) {
        case .first(let minutes, let celsius):
            let usual = Format.temperature(celsius, fahrenheit: fahrenheit)
            return "First time: about \(minutes) minutes at \(usual), less when it's hotter. No thermometer? Leave it at \(usual)."
        case .last(let lastMinutes, let celsius, let change, let comparison):
            let then = "\(lastMinutes) min at \(celsius.map { Format.temperature($0, fahrenheit: fahrenheit) } ?? "the usual heat")"
            let felt =
                switch change {
                case .more: "felt easy, so a little more"
                case .less: "was too much, so a little less"
                default: "was right, so the same"
                }
            let hotter =
                switch comparison {
                case .hotter: " Hotter today, so shorter."
                case .cooler: " Cooler today, so longer."
                case nil: ""
                }
            return "Last time \(then) \(felt).\(hotter)"
        }
    }

}

/// The room's thermometer: − and + in 5 °F or 2 °C steps, or tap to type the reading.
struct Thermometer: View {
    let celsius: Double
    let fahrenheit: Bool
    let set: (Double) -> Void
    @State private var typing = false
    @State private var typed = ""

    var body: some View {
        VStack(spacing: 4) {
            Text("Thermometer · optional").eyebrow()
            HStack {
                Button {
                    set(step(by: -1))
                } label: {
                    Image(systemName: "minus").font(.title3.weight(.medium)).foregroundStyle(Ink.text2).frame(width: 44, height: 44).contentShape(
                        .rect)
                }
                .buttonStyle(.plain).buttonRepeatBehavior(.enabled)
                .accessibilityLabel("Cooler")
                Spacer()
                Button {
                    typed = Format.temperature(celsius, fahrenheit: fahrenheit).filter(\.isNumber)
                    typing = true
                } label: {
                    Text(Format.temperature(celsius, fahrenheit: fahrenheit))
                        .numeral(34)
                        .foregroundStyle(Ink.text)
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .hoverHighlight()
                .accessibilityHint("Type the reading")
                Spacer()
                Button {
                    set(step(by: 1))
                } label: {
                    Image(systemName: "plus").font(.title3.weight(.medium)).foregroundStyle(Ink.text2).frame(width: 44, height: 44).contentShape(
                        .rect)
                }
                .buttonStyle(.plain).buttonRepeatBehavior(.enabled)
                .accessibilityLabel("Hotter")
            }
        }
        .padding(8)
        .background(.insetBackground, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Thermometer")
        .accessibilityValue(Format.temperature(celsius, fahrenheit: fahrenheit))
        .alert("Thermometer", isPresented: $typing) {
            TextField(fahrenheit ? "°F" : "°C", text: $typed).fieldKeyboard(.number)
            Button("Set") {
                guard let value = Double(typed) else { return }
                set(SessionEntry.temperature(value, fahrenheit: fahrenheit))
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(fahrenheit ? "In °F" : "In °C")
        }
    }

    func step(by direction: Double) -> Double {
        HeatEntry.step(celsius, fahrenheit: fahrenheit, by: direction)
    }
}

extension AppModel {
    /// Where the logger's load starts for a set: the prescription; else this exercise's last set in
    /// this session (not one logged before a swap: that was another exercise's load); else its last
    /// set ever; else a guess from the strength standards for someone like this, so a 400 lb leg
    /// press isn't fifty taps away; else a light default for the equipment.
    func startingLoad(for set: LiveSet, at setIndex: Int, of item: LiveItem, exercise: Exercise) -> Double {
        StartingLoad.forSet(
            set, at: setIndex, of: item, exercise: exercise, increments: gymForToday.increments(for: exercise),
            lastLoadKg: analysis?.history[exercise.id]?.last?.loadKg, bodyweightKg: state?.effectiveBodyweight, profile: profile,
            gymUnit: gym.unit)
    }
}
