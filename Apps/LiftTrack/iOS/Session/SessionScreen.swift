import ExerciseLibrary
import LiftEngine
import SwiftUI
import SystemCore

/// The live session. Every block in order, the current set in thumb reach at the bottom, and the
/// next set adapting the moment a set is rated. On a wide screen it's two panes: the session's
/// exercises (drag to reorder) beside the current one with a large logger and rest timer.
struct SessionScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The set's load, reps and clock, shared by the dock and Floor mode.
    @State private var draft = SetDraft()
    @State private var floor = FloorMode()
    @AppStorage(FloorMode.automaticKey) private var floorAutomatic = true
    /// The iPad's scoreboard in landscape, or the two panes: chosen on this device, not synced, since
    /// it's about where this iPad stands.
    @AppStorage(Self.scoreboardKey) private var scoreboardOn = true
    /// Whether the session's window is wider than it's tall, where the iPad shows the scoreboard.
    @State private var landscape = false
    @State private var showFeedback = false
    @State private var swapping: SwapTarget?
    @State private var editing: SetTarget?
    /// Another exercise opened in place of the one in front of you. The screen's own: the session, the
    /// Watch and the Live Activity carry on as they were.
    @State private var look = SessionLook()
    /// Whether the phone's page is too short for the dock and another exercise's sets.
    @State private var short = false
    @State private var confirmDiscard = false
    @State private var about: ExerciseAbout?
    /// The exercise whose steps at the gym are being set.
    @State private var steps: String?
    /// Missed on the floor with the reps at the target: how many there were.
    @State private var floorMiss: SetTarget?
    @State private var askFloorMiss = false

    var body: some View {
        NavigationStack {
            if let live = model.live {
                Group {
                    if showsScoreboard {
                        Scoreboard(
                            live: live, look: $look, swap: { swapping = SwapTarget(index: $0) },
                            edit: { editing = SetTarget(item: $0, set: $1) }, finish: { showFeedback = true })
                    } else if sizeClass.isWide {
                        SessionWorkspace(
                            live: live, look: $look, swap: { swapping = SwapTarget(index: $0) }, edit: { editing = SetTarget(item: $0, set: $1) },
                            finish: { showFeedback = true })
                    } else {
                        phone(live)
                    }
                }
                .environment(draft)
                .environment(\.sessionScale, sizeClass.isWide ? .large : .compact)
                .navigationTitle(live.plan.title)
                .inlineTitle()
                #if os(iOS)
                // The phone draws its own bar over the exercise strip.
                .toolbarVisibility(sizeClass.isWide ? .automatic : .hidden, for: .navigationBar)
                #endif
                .toolbar { if sizeClass.isWide { toolbar(live) } }
                .sheet(isPresented: $showFeedback) { FeedbackSheet() }
                .sheet(item: $swapping) { target in SwapSheet(index: target.index) }
                .sheet(item: $editing) { target in
                    // A cardio piece is put right whole: it has no weight or reps.
                    if live.canCorrectConditioning(item: target.item) {
                        CorrectCardioSheet(itemIndex: target.item)
                    } else {
                        EditSetSheet(itemIndex: target.item, setIndex: target.set)
                    }
                }
                .sheet(item: $about) { target in ExerciseAboutSheet(exerciseID: target.id) }
                .modifier(ExerciseStepsAlert(exerciseID: $steps))
                .environment(\.showExercise, ShowExerciseAction { about = ExerciseAbout(id: $0) })
                .environment(\.editSteps, EditStepsAction { steps = $0 })
                .confirmationDialog("Discard this session?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                    Button("Discard", role: .destructive) { model.discardLive() }
                        .accessibilityIdentifier("session.confirmDiscard")
                } message: {
                    Text("Nothing from it will be saved.")
                }
                // Once the session has moved on the look is over for good: an undo doesn't bring it back.
                .onChange(of: look.away(in: live) == nil) { _, follows in
                    if follows { look.close() }
                }
                #if DEBUG
                // `-sessionLook 3` opens the session's third exercise, as a tap on it does.
                .onAppear {
                    if let place = LaunchOptions.current.value(after: "-sessionLook").flatMap(Int.init) { look.open(place - 1, in: live) }
                }
                // `-sessionSheet feedback|swap|about|edit` opens that sheet over the session: How was it?,
                // the current exercise's swap or its page, or the correction of the last set logged.
                .onAppear {
                    guard let sheet = LaunchOptions.current.value(after: "-sessionSheet"), let current = live.current else { return }
                    switch sheet {
                    case "feedback": showFeedback = true
                    case "swap": swapping = SwapTarget(index: current.item)
                    case "about": about = ExerciseAbout(id: live.items[current.item].exerciseID)
                    case "edit":
                        if let set = live.items[current.item].sets.lastIndex(where: { $0.logged != nil }) {
                            editing = SetTarget(item: current.item, set: set)
                        }
                    default: break
                    }
                }
                #endif
                // The menu bar's Finish… and Discard… land here.
                .onChange(of: model.sessionRequest, initial: true) { _, request in
                    switch request {
                    case .finish?: showFeedback = true
                    case .discard?: confirmDiscard = true
                    case nil: return
                    }
                    model.sessionRequest = nil
                }
            } else {
                ContentUnavailableView("No session", systemImage: "figure.strengthtraining.traditional")
                    .toolbar { Button("Close") { model.showSession = false }.accessibilityIdentifier("session.close") }
            }
        }
        // Measured round the whole screen, which stays put while the session inside it changes
        // between the board and the panes (measured inside, each change measured again from nothing
        // and flipped it back), and read on appearing as well as on turning: the iPad may already
        // lie on its side when the session opens.
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { measure(proxy.size) }
                    .onChange(of: proxy.size) { _, size in measure(size) }
            }
        }
    }

    private func measure(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        landscape = size.width > size.height
    }

    static let scoreboardKey = "session.scoreboard"

    /// Whether the scoreboard can show here: an iPad, a wide window, landscape (or `-scoreboard`,
    /// which shows it whichever way the iPad is turned).
    private var scoreboardFits: Bool {
        guard Platform.hasScoreboard, sizeClass.isWide else { return false }
        #if DEBUG
        if LaunchOptions.current.has("-scoreboard") { return true }
        #endif
        return landscape
    }

    private var showsScoreboard: Bool { scoreboardFits && scoreboardOn }

    /// The phone's session, and Floor mode over it while the phone lies on the floor or a bench: the
    /// set or the rest filling the screen, which is the button.
    private func phone(_ live: LiveSession) -> some View {
        let shown = floorShown
        return ZStack {
            column(live)
                .accessibilityHidden(shown != nil)
            if let shown {
                FloorScreen(content: shown, floor: floor) { target in
                    floorMiss = target
                    askFloorMiss = true
                }
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .confirmationDialog("How many did you get?", isPresented: $askFloorMiss, titleVisibility: .visible, presenting: floorMiss) { target in
            // The dock's question, the same answers.
            let reps = targetReps(target)
            ForEach((max(0, reps - 6)..<reps).reversed(), id: \.self) { n in
                Button("\(n) reps") {
                    draft.reps = n
                    draft.log(item: target.item, set: target.set, rating: .red, model: model)
                    floor.logged()
                }
            }
        } message: { _ in
            Text("Missed reps are just data. The next set adjusts.")
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.35), value: shown != nil)
        .hidesSystemChrome(shown != nil)
        // A set logged, or a rest skipped or changed, felt through the glass with the eyes elsewhere.
        .sensoryFeedback(.success, trigger: floor.logs)
        .sensoryFeedback(.impact(weight: .medium), trigger: floor.nudges)
        .onAppear { floor.start(automatic: floorAutomatic) }
        .onDisappear { floor.stop() }
        .onChange(of: floorAutomatic) { _, automatic in floor.setAutomatic(automatic) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { floor.start(automatic: floorAutomatic) } else { floor.stop() }
        }
        // Using the normal screen (changing the weight, logging, a sheet up) isn't setting it down.
        .onChange(of: live.updatedAt) { floor.touched() }
        .onChange(of: draft.load) { floor.touched() }
        .onChange(of: draft.reps) { floor.touched() }
        .onChange(of: look) { floor.touched() }
        .onChange(of: presenting) { floor.touched() }
    }

    /// The reps a set asked for, or none when it's no longer there.
    private func targetReps(_ target: SetTarget) -> Int {
        guard let live = model.live, live.items.indices.contains(target.item), live.items[target.item].sets.indices.contains(target.set)
        else { return 0 }
        return live.items[target.item].sets[target.set].prescription.targetReps
    }

    /// What Floor mode shows, while the phone is set down and nothing is open over the session.
    private var floorShown: FloorContent? {
        guard floor.isOn, !presenting else { return nil }
        return model.floorContent
    }

    /// A sheet or a question over the session.
    private var presenting: Bool {
        showFeedback || swapping != nil || editing != nil || about != nil || steps != nil || confirmDiscard
    }

    /// The phone's layout: the exercise in front of you (or the one opened in its place) under the
    /// session's bar, and the dock at the bottom that logs its set or runs the rest.
    private func column(_ live: LiveSession) -> some View {
        let index = look.shown(in: live)
        let looking = look.away(in: live) != nil
        let folds = looking && (short || typeSize.isAccessibilitySize)
        return VStack(spacing: 0) {
            SessionTopBar(live: live, menu: AnyView(options(live)))
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 8)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // The plan's notes for the day are with the whole session, under the exercise.
                        if let index, live.items.indices.contains(index) {
                            FocusedExercise(
                                live: live, index: index, looking: looking,
                                open: { opened in
                                    show(live) { $0.open(opened, in: live) }
                                    // From the foot of the page, where the list is, to its top.
                                    withAnimation { proxy.scrollTo("focus", anchor: .top) }
                                },
                                swap: { swapping = SwapTarget(index: $0) },
                                edit: { set in editing = SetTarget(item: index, set: set) }
                            )
                            .id("focus")
                        }
                        Color.clear.frame(height: 12)
                    }
                    .padding(.horizontal, 16)
                    .readableWidth()
                }
                .scrollIndicators(.hidden)
                .onScrollPhaseChange { _, phase in
                    if phase != .idle { floor.touched() }
                }
                .onChange(of: index.map { live.items[$0].id }) { _, _ in
                    withAnimation { proxy.scrollTo("focus", anchor: .top) }
                }
            }
        }
        // A container of its own, so the identifier isn't given to every element in it.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.screen")
        .background(.pageBackground)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if looking {
                    BackToCurrent(live: live, folded: folds) { show(live) { $0.close() } }
                        .padding(.horizontal, 8)
                        .transition(.rise(reduceMotion: reduceMotion))
                }
                BottomPanel(finish: { showFeedback = true })
                    .folded(folds)
            }
            // What scrolls under the dock fades into the ground rather than showing round its corners,
            // or, gone sooner, between the way back and the dock.
            .background(alignment: .bottom) {
                LinearGradient(
                    colors: [Ink.ground.opacity(0), Ink.ground], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: looking ? 0.08 : 0.25)
                )
                .padding(.top, -24)
                .ignoresSafeArea(edges: .bottom)
                // A row half under the fade is still tapped.
                .allowsHitTesting(false)
            }
        }
        .tooShort($short)
    }

    /// Opens an exercise, or goes back, and says which shows now.
    private func show(_ live: LiveSession, _ change: (inout SessionLook) -> Void) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.3)) { change(&look) }
        guard let index = look.shown(in: live) else { return }
        AccessibilityNotification.Announcement("Showing \(model.catalog.resolve(live.items[index].exerciseID).name)").post()
    }

    /// The session's menu: the choices of the exercise that shows, then Finish and Discard.
    @ViewBuilder
    private func options(_ live: LiveSession) -> some View {
        if let index = look.away(in: live) ?? live.current?.item {
            let item = live.items[index]
            let options = ItemOptions.of(index, in: live, current: live.current?.item == index, catalog: model.catalog)
            Button("About this exercise", systemImage: "info.circle") { about = ExerciseAbout(id: item.exerciseID) }
                .accessibilityIdentifier("session.aboutExercise")
            if options.swap {
                Button("Swap exercise", systemImage: "arrow.triangle.2.circlepath") { swapping = SwapTarget(index: index) }
            }
            if options.addSet {
                Button("Add a set", systemImage: "plus") { model.update { $0.addSet(item: index) } }
            }
            if options.weightSteps {
                Button("Weight steps", systemImage: "plusminus") { steps = item.exerciseID }
                    .accessibilityIdentifier("session.weightSteps")
            }
            if options.split {
                Button("Do separately", systemImage: "rectangle.split.1x2") { model.update { $0.splitSuperset(item: index) } }
                    .accessibilityIdentifier("session.splitSuperset")
            }
            if options.straighten {
                Button("Straight sets instead", systemImage: "rectangle.split.1x2") { model.update { $0.straightSets(item: index) } }
                    .accessibilityIdentifier("session.straightSets")
            }
            // The one in front of you is never done, so Skip is always on offer for it.
            if options.skip {
                Button("Skip exercise", systemImage: "forward") { model.update { $0.skip(item: index) } }
            }
            Divider()
        }
        // On now, whatever the angle (propped on a bag, leaning on a bottle); picked up, it's off.
        if Platform.hasFloorMode, model.floorContent != nil {
            Button("Floor mode", systemImage: "tray.and.arrow.down") { floor.turnOn() }
                .accessibilityIdentifier("session.floorMode")
        }
        Button("Finish now", systemImage: "flag.checkered") { showFeedback = true }
            .accessibilityIdentifier("session.finishNow")
        Button("Discard session", systemImage: "trash", role: .destructive) { confirmDiscard = true }
            .accessibilityIdentifier("session.discard")
    }

    @ToolbarContentBuilder
    private func toolbar(_ live: LiveSession) -> some ToolbarContent {
        ToolbarItem(placement: .barLeading) {
            Button {
                model.showSession = false
            } label: {
                Label("Minimize", systemImage: Platform.isMac ? "rectangle.portrait.and.arrow.right" : "chevron.down")
            }
            .keyboardShortcut(".", modifiers: .command)
            .help("Keep the session running and go back to the app (⌘.)")
            .accessibilityLabel("Minimize")
            .accessibilityIdentifier("session.minimize")
        }
        ToolbarItem(placement: .principal) {
            VStack(spacing: 0) {
                // The Mac's window title already names the session, and the scoreboard's tape has its
                // name and clock at a size read from the bar: the bar keeps only the heart rate.
                if !Platform.isMac && !showsScoreboard { Text(live.plan.title).font(.headline) }
                HStack(spacing: 8) {
                    if !showsScoreboard {
                        Text(live.startedAt, style: .timer).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    if let bpm = model.currentHeartRate {
                        Label("\(Int(bpm))", systemImage: "heart.fill")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Ink.bad)
                            .accessibilityLabel("Heart rate \(Int(bpm))")
                    }
                }
            }
        }
        if scoreboardFits {
            ToolbarItem(placement: .barTrailing) {
                // Back to the two panes (to reorder, swap or correct a set), and to the board again.
                Toggle(isOn: $scoreboardOn) {
                    Label("Scoreboard", systemImage: "sportscourt")
                }
                .toggleStyle(.button)
                .help("Show the session as a scoreboard, to read from across the room")
                .accessibilityIdentifier("session.scoreboardToggle")
            }
        }
        ToolbarItem(placement: .barTrailing) {
            Menu {
                Button("Finish now", systemImage: "flag.checkered") { showFeedback = true }
                    .accessibilityIdentifier("session.finishNow")
                Button("Discard session", systemImage: "trash", role: .destructive) { confirmDiscard = true }
                    .accessibilityIdentifier("session.discard")
            } label: {
                Label("Session options", systemImage: "ellipsis")
            }
            .untintedOnGlass()
            .accessibilityLabel("Session options")
            .accessibilityIdentifier("session.options")
        }
    }
}

/// The wide session: the exercises and their progress on one side, reordered by dragging, and the
/// chosen one (the current one, unless another is picked) above a large logger and rest timer.
struct SessionWorkspace: View {
    @Environment(AppModel.self) private var model
    let live: LiveSession
    /// An exercise picked in the list to look at, or none to follow the current one.
    @Binding var look: SessionLook
    let swap: (Int) -> Void
    let edit: (Int, Int) -> Void
    let finish: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            SessionOutline(live: live, look: $look, swap: swap)
                .frame(minWidth: 280, idealWidth: 340, maxWidth: 380)
            Divider()
            ExercisePane(live: live, look: $look, swap: swap, edit: edit, finish: finish)
        }
        // A container of its own: an identifier on a bare stack is given to every element in it,
        // over the logger's and the rest timer's own.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.screen")
    }
}

/// The exercise that shows, over the way back when it isn't the current one and the large logger or
/// rest: the two panes' wider one, and the scoreboard's left side while another exercise is open.
struct ExercisePane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let live: LiveSession
    @Binding var look: SessionLook
    let swap: (Int) -> Void
    let edit: (Int, Int) -> Void
    let finish: () -> Void
    @State private var short = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(live.plan.notes.enumerated()), id: \.offset) { _, note in
                        Text(note).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let index = look.shown(in: live) {
                        let item = live.items[index]
                        Label(item.plan.block.label, systemImage: item.plan.block.symbol)
                            .font(.headline).foregroundStyle(Ink.words(item.plan.block.color))
                        if looking { DoNowRow(live: live, index: index) }
                        ItemCard(
                            index: index, item: item, current: live.current?.item == index, swap: { swap(index) },
                            edit: { set in edit(index, set) })
                    }
                }
                .padding()
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
            }
            .background(.pageBackground)
            if looking {
                BackToCurrent(live: live, folded: folds) { look.close() }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .frame(maxWidth: 820)
            }
            // The logger takes the height it needs and the card above scrolls: offered an even share
            // of a short window (Vision Pro's at its first size), a rest-pause or drop set's parts row
            // ran into the ratings, and they past the logger's foot.
            BottomPanel(finish: finish)
                .folded(folds)
                .frame(maxWidth: 820)
                .padding(.top, 8)
                .layoutPriority(1)
            KeyboardHints()
                .folded(folds)
                .padding(.bottom, 8)
        }
        .background(.pageBackground)
        .tooShort($short)
    }

    private var looking: Bool { look.away(in: live) != nil }
    private var folds: Bool { looking && (short || typeSize.isAccessibilitySize) }
}

/// The session's exercises, in order: each one's block, sets done and state. Drag to reorder what
/// isn't done; supersets move whole.
private struct SessionOutline: View {
    @Environment(AppModel.self) private var model
    @Environment(\.showExercise) private var showExercise
    @Environment(\.editSteps) private var editSteps
    let live: LiveSession
    @Binding var look: SessionLook
    let swap: (Int) -> Void

    /// The row of the exercise that shows; picking the current one's goes back to following it.
    private var picked: Binding<LiveItem.ID?> {
        Binding {
            look.shown(in: live).map { live.items[$0].id }
        } set: { id in
            guard let index = live.items.firstIndex(where: { $0.id == id }) else { return }
            look.open(index, in: live)
        }
    }

    var body: some View {
        List(selection: picked) {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(live.percentDone)% done").font(.caption).foregroundStyle(Ink.text2)
                    Ruler(value: live.progress, height: 10).accessibilityHidden(true)
                }
            }
            Section {
                ForEach(Array(live.items.enumerated()), id: \.element.id) { index, item in
                    OutlineRow(item: item, current: live.current?.item == index)
                        .tag(item.id)
                        .moveDisabled(item.isDone)
                        .contextMenu { menu(index, item) }
                        .accessibilityIdentifier("session.outlineItem")
                }
                .onMove { source, destination in model.moveLive(items: source, to: destination) }
            } header: {
                Text("Exercises").eyebrow()
            } footer: {
                Text(
                    Platform.isMac
                        ? "Click an exercise to see its sets. Drag it to change the order."
                        : "Tap an exercise to see its sets. Touch and hold, then drag, to change the order.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(.pageBackground)
        .accessibilityIdentifier("session.outline")
    }

    @ViewBuilder
    private func menu(_ index: Int, _ item: LiveItem) -> some View {
        let options = ItemOptions.of(index, in: live, current: live.current?.item == index, catalog: model.catalog)
        if options.doNow {
            Button("Do This Now", systemImage: "arrow.up.to.line") { model.update { $0.doNext(item: index) } }
        }
        if options.swap {
            Button("Swap Exercise…", systemImage: "arrow.triangle.2.circlepath") { swap(index) }
        }
        if options.addSet {
            Button("Add a Set", systemImage: "plus") { model.update { $0.addSet(item: index) } }
        }
        if options.weightSteps {
            Button("Weight Steps…", systemImage: "plusminus") { editSteps?(item.exerciseID) }
        }
        if options.split {
            Button("Do Separately", systemImage: "rectangle.split.1x2") { model.update { $0.splitSuperset(item: index) } }
        }
        if options.straighten {
            Button("Straight Sets Instead", systemImage: "rectangle.split.1x2") { model.update { $0.straightSets(item: index) } }
                .accessibilityIdentifier("session.straightSets")
        }
        if options.skip {
            Button("Skip", systemImage: "forward") { model.update { $0.skip(item: index) } }
        }
        Button("About This Exercise", systemImage: "info.circle") { showExercise?(item.exerciseID) }
    }
}

private struct OutlineRow: View {
    @Environment(AppModel.self) private var model
    /// Increased on the selected row while the list has the keyboard, when the accent fills it.
    @Environment(\.backgroundProminence) private var prominence
    let item: LiveItem
    let current: Bool

    /// A symbol's colour, or white where the accent under it would swallow it.
    private func ink(_ color: Color) -> Color { prominence == .increased ? .white : color }

    var body: some View {
        let exercise = model.catalog.resolve(item.exerciseID)
        let work = item.sets.filter(\.prescription.kind.countsAsWork)
        let done = work.filter { !$0.isOpen }.count
        HStack(spacing: 10) {
            Image(systemName: item.plan.block.symbol).foregroundStyle(ink(item.plan.block.color)).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(exercise.name).fontWeight(current ? .semibold : .regular).lineLimit(1)
                    if item.plan.supersetGroup != nil { Pill(text: "Superset", color: .accentColor) }
                    if let style = item.openStyle { Pill(text: style.label, color: .accentColor) }
                }
                Text(
                    item.cardioLine(model.units.distance)
                        ?? (work.isEmpty || item.mobilityTest != nil
                            ? item.plan.block.label : "\(done) of \(work.count) \(work.count == 1 ? "set" : "sets")")
                )
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer()
            if item.isDone {
                Image(systemName: item.skipped ? "forward.fill" : "checkmark.circle.fill")
                    .foregroundStyle(ink(item.skipped ? .secondary : Ink.good))
                    .accessibilityLabel(item.skipped ? "Skipped" : "Done")
            } else if current {
                Image(systemName: "arrowtriangle.right.fill").foregroundStyle(ink(.accentColor)).accessibilityLabel("Now")
            }
        }
        .setBack(item.isDone)
        .accessibilityElement(children: .combine)
    }
}

/// The hardware keyboard's shortcuts, under the logger on the Mac (the iPad lists them while ⌘ is held).
private struct KeyboardHints: View {
    @Environment(AppModel.self) private var model
    @Environment(SetDraft.self) private var draft

    var body: some View {
        if Platform.isMac, let keys {
            Text(keys)
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    /// A cardio piece in the logger has keys of its own, and no line while none of them do anything.
    private var keys: String? {
        if let cardio = draft.cardio, model.activeRest == nil, let live = model.live, let current = live.current,
            live.items[current.item].sets[current.set].id == cardio.setID
        {
            return cardio.keys.map { "\($0) · ⌘. minimizes" }
        }
        return "1 Easy · 2 Just right · 3 Missed · Return Done · ↑↓ weight · − + reps · Space ends a rest · ⌘. minimizes"
    }
}

struct SwapTarget: Identifiable {
    let index: Int
    var id: Int { index }
}

struct SetTarget: Identifiable {
    let item: Int
    let set: Int
    var id: String { "\(item).\(set)" }
}

/// One exercise: its sets, prescribed and logged, and why it's here.
struct ItemCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.showExercise) private var showExercise
    @Environment(\.editSteps) private var editSteps
    let index: Int
    let item: LiveItem
    let current: Bool
    let swap: () -> Void
    /// Corrects a logged set, or the cardio piece.
    let edit: (Int) -> Void

    var body: some View {
        let exercise = model.catalog.resolve(item.exerciseID)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(exercise.name).font(.headline)
                        if item.plan.supersetGroup != nil { Pill(text: "Superset", color: .accentColor) }
                        if let style = item.openStyle { Pill(text: style.label, color: .accentColor) }
                    }
                    if exercise.kind == .strength { MuscleLine(exercise: exercise) }
                }
                Spacer()
                HowToButton(exercise: exercise, raised: true)
                if item.isDone {
                    Image(systemName: item.skipped ? "forward.fill" : "checkmark.circle.fill")
                        .foregroundStyle(item.skipped ? Color.secondary : Ink.good)
                        .accessibilityLabel(item.skipped ? "Skipped" : "Done")
                }
                // Read from the session the screen is showing; without one there's nothing to offer.
                let options = model.live.map { ItemOptions.of(index, in: $0, current: current, catalog: model.catalog) }
                Menu {
                    // The rack's taken, or this one's free: do it now and come back to the rest.
                    if options?.doNow == true {
                        Button("Do this now", systemImage: "arrow.up.to.line") { model.update { $0.doNext(item: index) } }
                    }
                    if options?.swap == true {
                        Button("Swap exercise", systemImage: "arrow.triangle.2.circlepath", action: swap)
                            .accessibilityIdentifier("session.swap")
                    }
                    if options?.addSet == true {
                        Button("Add a set", systemImage: "plus") { model.update { $0.addSet(item: index) } }
                    }
                    if options?.weightSteps == true {
                        Button("Weight steps", systemImage: "plusminus") { editSteps?(item.exerciseID) }
                    }
                    if options?.split == true {
                        Button("Do separately", systemImage: "rectangle.split.1x2") { model.update { $0.splitSuperset(item: index) } }
                    }
                    if options?.straighten == true {
                        Button("Straight sets instead", systemImage: "rectangle.split.1x2") { model.update { $0.straightSets(item: index) } }
                            .accessibilityIdentifier("session.straightSets")
                    }
                    if options?.skip == true { Button("Skip", systemImage: "forward") { model.update { $0.skip(item: index) } } }
                    Button("About this exercise", systemImage: "info.circle") { showExercise?(item.exerciseID) }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
                .untintedOnGlass()
                .accessibilityLabel("\(exercise.name) options")
                .accessibilityIdentifier("session.itemOptions")
            }
            if let replaced = item.plan.substitutedFor {
                Text("Instead of \(model.catalog.resolve(replaced).name)").font(.caption).foregroundStyle(.secondary)
            }
            if current || !item.isDone {
                if let reason = item.plan.reason { Text(reason).font(.caption).foregroundStyle(.secondary) }
                if let note = item.onFastSet ? FastSets.advice(exercise) : item.plan.note, item.plan.isStrength {
                    Text(note).font(.caption).foregroundStyle(.secondary)
                }
                if !exercise.cue.isEmpty, current { Label(exercise.cue, systemImage: "lightbulb").font(.caption) }
            }
            if let conditioning = item.plan.conditioning {
                Text(conditioning.summary).font(.subheadline.monospacedDigit())
                if let log = item.conditioning {
                    CardioDoneLine(log: log, correct: model.live?.canCorrectConditioning(item: index) == true ? { edit(0) } : nil)
                }
            } else if item.mobilityTest != nil {
                if let result = item.mobility {
                    Text("Done: \(Format.mobility(result))").font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(item.sets.enumerated()), id: \.element.id) { setIndex, set in
                        if let logged = set.logged, item.plan.isStrength {
                            // A logged set opens for a correction: the wrong weight, a rating tapped too fast. One
                            // logged before a swap reads as the exercise it was done on.
                            let doneOn = model.catalog.resolve(logged.exerciseID)
                            Button {
                                edit(setIndex)
                            } label: {
                                SetRow(set: set, number: number(of: setIndex), exercise: doneOn, isCurrent: false, editable: true)
                            }
                            .buttonStyle(.plain)
                            .hoverHighlight()
                            .accessibilityHint("Edit this set")
                            .accessibilityIdentifier("session.loggedSet")
                        } else {
                            SetRow(
                                set: set, number: number(of: setIndex), exercise: exercise,
                                isCurrent: current && model.live?.current?.set == setIndex)
                        }
                    }
                }
            }
        }
        .card()
        .overlay {
            if current { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2) }
        }
        .setBack(item.isDone && !current, opacity: 0.7)
    }

    /// "W1", "W2" for warm-ups, 1, 2, 3 for work, then "F1", "F2" for fast sets.
    private func number(of index: Int) -> String {
        SetPosition(index, in: item.sets).badge
    }
}

struct SetRow: View {
    @Environment(AppModel.self) private var model
    let set: LiveSet
    let number: String
    let exercise: Exercise
    let isCurrent: Bool
    var editable = false

    var body: some View {
        HStack(spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold).monospacedDigit())
                .frame(width: 30, height: 24)
                .background(isCurrent ? Color.accentColor : Ink.raised, in: .capsule)
                .foregroundStyle(isCurrent ? Ink.onAccent : Ink.text)
            if let logged = set.logged {
                Text(Format.logged(logged, exercise: exercise, unit: model.gym.unit)).font(.body.monospacedDigit())
                if set.prescription.kind == .repOut {
                    Pill(text: "Rep-out", color: .accentColor)
                } else if let style = logged.style {
                    Pill(text: style.label, color: .accentColor)
                }
                Spacer()
                RatingMark(rating: logged.rating)
                if editable { Image(systemName: "pencil").font(.caption).foregroundStyle(.tertiary) }
            } else if set.skipped {
                Text("Skipped").foregroundStyle(.secondary)
                Spacer()
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Format.set(set.prescription, exercise: exercise, unit: model.gym.unit))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(set.prescription.kind == .warmup ? .secondary : .primary)
                    if let note = set.note, isCurrent { Text(note).font(.caption).foregroundStyle(Ink.words(.accentColor)) }
                }
                Spacer()
                if let chip = SetChip.of(set.prescription)?.text {
                    Pill(text: chip, color: .accentColor)
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The bottom of the screen: the rest timer, or the current set's controls, or Finish.
struct BottomPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.sessionScale) private var scale
    let finish: () -> Void

    var body: some View {
        Group {
            if let live = model.live {
                // The rest gives way to the set when its time is up, though the session keeps it until
                // the set is logged: the logger then stays put, so a load already changed isn't reset.
                if let rest = model.activeRest {
                    RestPanel(rest: rest, message: live.nextSetMessage)
                } else {
                    current(live)
                }
            }
        }
        .padding(.horizontal, scale.isLarge ? 16 : 8)
        .padding(.bottom, scale.isLarge ? 8 : 0)
    }

    @ViewBuilder
    private func current(_ live: LiveSession) -> some View {
        if let position = live.current {
            if model.asksMobility {
                MobilityAsk(large: false)
            } else {
                SetLogger(itemIndex: position.item, setIndex: position.set)
                    .id(live.items[position.item].sets[position.set].id)
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Every set is done").eyebrow()
                    Spacer()
                    // The last set can be taken back too: there's no rest after it to hold Undo.
                    if let undoable = model.undoable { UndoButton(logged: undoable, identifier: "session.undo") }
                }
                Button(action: finish) {
                    Label("Finish session", systemImage: "flag.checkered").frame(maxWidth: .infinity)
                }
                .primaryAction()
                .controlSize(.large)
                .accessibilityIdentifier("session.finish")
            }
            .sessionDock()
        }
    }
}

/// Rest, in the dock where the logger was: the countdown large, a ruler draining under it, heart
/// rate when the Watch is on, ±15 s and skip, a drill to use the time, and the set that's next.
struct RestPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.sessionScale) private var scale
    @Environment(\.showExercise) private var showExercise
    @Environment(\.dynamicTypeSize) private var dynamicType
    let rest: RestState
    let message: String?

    private var lessButton: some View {
        Button {
            model.update { $0.extendRest(by: -15) }
        } label: {
            Text("−15").frame(maxWidth: .infinity)
        }
        .accessibilityLabel("Fifteen seconds less")
        .accessibilityIdentifier("rest.less")
    }

    private var moreButton: some View {
        Button {
            model.update { $0.extendRest(by: 15) }
        } label: {
            Text("+15").frame(maxWidth: .infinity)
        }
        .accessibilityLabel("Fifteen seconds more")
        .accessibilityIdentifier("rest.more")
    }

    private var skipButton: some View {
        Button {
            model.update { $0.endRest() }
        } label: {
            Text("Skip").frame(maxWidth: .infinity)
        }
        .keyboardShortcut(scale.shortcut(.space))
        .accessibilityLabel("Skip rest")
        .accessibilityIdentifier("rest.skip")
    }

    var body: some View {
        let total = max(1, rest.endsAt.timeIntervalSince(rest.started))
        let logged = model.justLogged(after: rest)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(logged.map { "Rest · \($0.name) logged" } ?? "Rest").eyebrow()
                    Spacer(minLength: 8)
                    if let logged, logged.undoable { UndoButton(logged: logged, identifier: "rest.undo") }
                }
                // The phone says it under the set it changed, in the list above the dock.
                if let message, scale.isLarge {
                    Text(message).font(.footnote).foregroundStyle(Ink.text2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 4)
            HStack(alignment: .lastTextBaseline) {
                Text(timerInterval: Date()...max(Date(), rest.endsAt), countsDown: true)
                    .numeral(scale.isLarge ? 120 : 116, weight: .heavy)
                    .foregroundStyle(Ink.text)
                    .accessibilityLabel("Rest left")
                Spacer(minLength: 8)
                if let bpm = model.currentHeartRate {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 6) {
                            Image(systemName: "heart").font(.subheadline.weight(.bold)).foregroundStyle(Ink.bad)
                            Text("\(Int(bpm))").numeral(28)
                        }
                        Text("bpm").font(.caption).foregroundStyle(Ink.text2)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Heart rate \(Int(bpm))")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Ruler(value: max(0, rest.endsAt.timeIntervalSince(context.date)) / total, height: 28)
                }
                // The countdown over it says what's left.
                .accessibilityHidden(true)
                HStack {
                    Text("of \(Format.duration(Int(total.rounded())))")
                    Spacer()
                    if rest.plan.heartRateGuided, model.currentHeartRate != nil { Text("Ends early when your heart rate recovers") }
                }
                .font(.caption2.weight(.semibold)).textCase(.uppercase).foregroundStyle(Ink.text3)
            }
            Group {
                if dynamicType.isAccessibilitySize {
                    // Skip on a row of its own, where a third of the dock breaks it in two.
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            lessButton
                            moreButton
                        }
                        skipButton
                    }
                } else {
                    HStack(spacing: 8) {
                        lessButton
                        moreButton
                        skipButton
                    }
                }
            }
            .secondaryAction()
            .controlSize(.large)
            VStack(spacing: 0) {
                if let filler = rest.filler {
                    Rectangle().fill(Ink.hairline).frame(height: 1)
                    // Opens the drill's own page: how to do it.
                    Button {
                        showExercise?(filler)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Use the rest").font(.caption).foregroundStyle(Ink.text3)
                                Text(model.catalog.resolve(filler).name).font(.callout.weight(.semibold)).foregroundStyle(Ink.text)
                            }
                            Spacer(minLength: 4)
                            if showExercise != nil {
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Ink.text3)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(showExercise == nil)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("rest.filler")
                }
                if let next = nextSet {
                    Rectangle().fill(Ink.hairline).frame(height: 1)
                    next.frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                }
            }
            .padding(.horizontal, 4)
        }
        .sessionDock()
    }

    /// The set after the rest: which, its target, and the plates.
    private var nextSet: AnyView? {
        guard let next = model.nextSet(after: rest) else { return nil }
        var label = next.label
        if next.repOut { label += " · as many as you can" }
        if let exercise = next.exercise { label += " · \(exercise)" }
        let plates = Format.plates(next.plates, unit: next.plateUnit)
        // The plates under the set at the largest text sizes, where side by side cuts both short.
        let large = dynamicType.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return AnyView(
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label).font(.caption).foregroundStyle(Ink.text3).lineLimit(large ? 2 : 1)
                    Text(next.target).font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(Ink.text)
                }
                if !large { Spacer() }
                if let plates { Text(plates).font(.caption.monospacedDigit()).foregroundStyle(Ink.text3).lineLimit(1) }
            }
            .accessibilityElement(children: .combine))
    }
}

/// Undo for the set just logged, top right of the rest's dock (and of the dock once every set is
/// done): the set is open again with the numbers it was logged with.
struct UndoButton: View {
    @Environment(AppModel.self) private var model
    @Environment(SetDraft.self) private var draft
    @Environment(\.sessionScale) private var scale
    let logged: JustLogged
    let identifier: String

    var body: some View {
        Button("Undo") { draft.undo(model: model) }
            .font((scale.isLarge ? Font.body : .subheadline).weight(.semibold))
            .foregroundStyle(Ink.text2)
            .buttonStyle(.plain)
            // A fingertip's room round a short word, without pushing the eyebrow down.
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .contentShape(.rect)
            .padding(.vertical, -14)
            .padding(.trailing, -10)
            .hoverHighlight()
            .accessibilityLabel("Undo \(logged.name.lowercased())")
            .accessibilityHint("\(logged.text). Takes it back to log again.")
            .accessibilityIdentifier(identifier)
    }
}

/// The set after a rest, as the rest's dock and Floor mode name it.
struct NextSet {
    /// "Next · set 3 of 3", "Next · drop set · set 2 of 2", "Next · warm-up".
    var label: String
    /// The exercise's name, when the set is another exercise's: a superset's partner, the next exercise.
    var exercise: String?
    var repOut: Bool
    var stopAtFormBreakdown: Bool
    /// "70 kg × 7", with a "+" for a rep-out; a rest-pause or drop set's first set.
    var target: String
    /// A side's plates, for a barbell.
    var plates: [Double]?
    var plateUnit: WeightUnit
    /// The empty bar the plates go on, in the gym's unit.
    var plateBar: Double?
}

extension AppModel {
    /// The set that comes after a rest, or nil when there's none or it's a conditioning piece.
    func nextSet(after rest: RestState) -> NextSet? {
        guard let live, let facts = NextSetFacts.after(rest, in: live, catalog: catalog, increments: { gymForToday.increments(for: $0) })
        else { return nil }
        let exercise = catalog.resolve(facts.exerciseID)
        // A rest-pause or drop set says so, over its first set: the target is set large, with no room for the parts.
        let style = facts.style.map { "\($0.label.lowercased()) · " } ?? ""
        return NextSet(
            label: facts.warmup
                ? "Next · warm-up" : "Next · \(style)\(facts.fast ? "fast" : "set") \(facts.number) of \(facts.count)",
            exercise: facts.otherExercise ? exercise.name : nil, repOut: facts.repOut, stopAtFormBreakdown: facts.stopAtFormBreakdown,
            target: Format.firstSet(facts.target, exercise: exercise, unit: gym.unit) + (facts.repOut ? "+" : ""),
            plates: facts.platesPerSide, plateUnit: facts.plateUnit, plateBar: facts.barWeight)
    }
}

/// An exercise opened from the session's menus, by its id.
struct ExerciseAbout: Identifiable {
    let id: String
}

/// Opens an exercise's own page over the session, from any exercise's menu in it. Always equal to
/// another: it only ever sets the session screen's own state, so a new copy changes nothing below.
nonisolated struct ShowExerciseAction: Equatable {
    let open: @MainActor (String) -> Void

    @MainActor func callAsFunction(_ exerciseID: String) { open(exerciseID) }

    static func == (_: ShowExerciseAction, _: ShowExerciseAction) -> Bool { true }
}

extension EnvironmentValues {
    @Entry var showExercise: ShowExerciseAction? = nil
}

/// An exercise's own page over the session, closed to carry on; a substitute picked in it is pushed after it.
struct ExerciseAboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exerciseID: String

    var body: some View {
        NavigationStack {
            PushedExerciseDetail(exerciseID: exerciseID)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        // In the text's colour, as the exercise page's back button is, not the accent.
                        Button(role: .close) { dismiss() }
                            .tint(Ink.text)
                            .accessibilityIdentifier("library.close")
                    }
                }
        }
        .sheetFrame(minWidth: 560, idealWidth: 720, minHeight: 600, idealHeight: 760)
    }
}
