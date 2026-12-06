import ExerciseLibrary
import HealthBridge
import LiftEngine
import SwiftUI
import SystemCore

@main
struct LiftTrackApp: App {
    /// Nil while XCTest hosts the unit tests: they build models of their own, so the app builds none
    /// and starts nothing.
    @State private var model: AppModel?

    init() {
        let launch = LaunchOptions.current
        // Tests and UI tests: no Health prompts, reads or writes, from before anything asks.
        if launch.isQuiet { HealthBridge.shared.disable() }
        guard !launch.isHostingTests else { return }
        if launch.isUITesting { Platform.disableAnimations() }
        let model = AppModel.shared
        #if DEBUG
        // -seedSampleData fills an empty store; -tab plan|program|library|history|progress|body opens
        // a destination; -startSession starts today's session. For checking screens quickly.
        if launch.has("-seedSampleData") { SampleData.seedIfEmpty(model) }
        if let tab = launch.value(after: "-tab") { model.tab = AppTab(rawValue: tab) ?? .today }
        // -exercise <id> opens Library on that exercise.
        if let exercise = launch.value(after: "-exercise") { model.show(inLibrary: exercise) }
        // -search puts the keyboard in Library's search (History's, with -tab history), as ⌘F does.
        if launch.has("-search") { model.search() }
        #if !os(macOS)
        // -openSettings opens Settings (on the Mac, its own window: AppRoot below).
        if launch.has("-openSettings") { model.showSettings = true }
        #endif
        // -outOfStep puts a training block in the assessment's place from today, then moves the
        // schedule on a day a week, so Plan and Today say the block is out of step (with -seedSampleData).
        if launch.has("-outOfStep"), let profile = model.profile, model.currentMesocycle?.block.kind == .assessment {
            model.accept(nextBlock: model.generate(kind: .standard, start: model.today))
            var edited = profile
            edited.schedule.daysPerWeek = min(7, profile.schedule.daysPerWeek + 1)
            model.save(profileEdits: edited, from: profile)
        }
        // -forgotClass (with -seedSampleData) leaves the Thursday BJJ of the week Today asks about
        // unlogged, and dates setup three weeks back, so the week's questions ask about the class.
        if launch.has("-forgotClass") {
            let thursday = WeekReview.weekAsked(on: model.today).adding(days: 3)
            for log in model.activities where log.type == .bjj && abs(log.day.days(until: thursday)) <= 1 { model.delete(activity: log.id) }
            var settings = model.settings
            settings.onboardedAt = model.today.adding(days: -21).date()
            model.save(settings: settings)
        }
        // -sheet checkIn|logActivity|measurements|nextBlock|replan opens that sheet over the tab.
        if let sheet = launch.value(after: "-sheet") { model.sheet = AppSheet(rawValue: sheet) }
        // -gymSauna gives the gym a sauna, for the recovery screen. -askRecovery makes it a gym set
        // up before setup asked about one, with neither room, so Today asks.
        if launch.has("-gymSauna") {
            var gym = model.gym
            gym.apparatus.insert(.sauna)
            model.save(gym: gym)
        }
        if launch.has("-askRecovery") {
            var gym = model.gym
            gym.apparatus.subtract(Apparatus.allCases.filter(\.isRecovery))
            gym.recoveryAnswered = false
            model.save(gym: gym)
        }
        if launch.has("-startSession"), model.live == nil, let plan = model.plan() { model.start(plan) }
        // -sessionAt lift|set|rest moves that session on to its first main lift (main comes first, so
        // there's nothing to skip); then past its warm-ups to the first work set; or into the rest after that set.
        // -sessionAt summary does the whole session, as the sample lifter would, to its summary.
        // -sessionAt heat skips everything before the sauna (with -gymSauna), for its thermometer.
        // -sessionAt mobility skips everything before the mobility block and starts the clock 55 minutes
        // back, so the prompt shows.
        // -sessionAt rest-pause|drop-set makes the last accessory end in one and skips to it.
        if launch.value(after: "-sessionAt") == "summary" {
            SampleData.finishToday(model)
        } else if let at = launch.value(after: "-sessionAt"), let style = ["rest-pause": SetStyle.restPause, "drop-set": .dropSet][at] {
            SampleData.styledSet(model, style: style)
        } else if launch.value(after: "-sessionAt") == "heat" {
            model.update { live in
                while let current = live.current, live.items[current.item].plan.block != .recovery { live.skip(item: current.item) }
            }
        } else if launch.value(after: "-sessionAt") == "mobility" {
            model.update { live in
                while let current = live.current, live.items[current.item].plan.block != .cooldown { live.skip(item: current.item) }
                live.startedAt = Date().addingTimeInterval(-55 * 60)
            }
        } else if let at = launch.value(after: "-sessionAt"), let environment = model.environment {
            model.update { live in
                while let current = live.current, live.items[current.item].plan.block != .main { live.skip(item: current.item) }
                guard at != "lift" else { return }
                while let current = live.current, live.items[current.item].sets[current.set].prescription.kind == .warmup {
                    let set = live.items[current.item].sets[current.set].prescription
                    _ = live.log(
                        item: current.item, set: current.set, reps: set.targetReps, loadKg: set.loadKg, rating: nil, environment: environment)
                }
                if at == "rest", let current = live.current {
                    let set = live.items[current.item].sets[current.set].prescription
                    _ = live.log(
                        item: current.item, set: current.set, reps: set.targetReps, loadKg: set.loadKg, rating: .orange, environment: environment)
                } else {
                    live.endRest()
                }
            }
        }
        #endif
        #if os(iOS)
        // No Watch under tests: nothing to activate, and nothing to wait on.
        if !launch.isQuiet {
            WatchLink.shared.activate()
            WorkoutMirror.shared.onData = { data in AppModel.shared.fromWatch(data) }
            WorkoutMirror.shared.onConnected = { AppModel.shared.watchJoined() }
            WorkoutMirror.shared.activate()
        }
        #endif
        _model = State(initialValue: model)
    }

    static let mainWindow = "main"

    var body: some Scene {
        #if os(macOS)
        // One main window, sized for the program beside the sidebar; the session gets its own window
        // and Settings the app menu's (⌘,).
        Window("Stadig Lift", id: Self.mainWindow) {
            if let model {
                AppRoot(model: model)
                    .frame(minWidth: 820, minHeight: 560)
            }
        }
        .defaultSize(width: 1240, height: 820)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .commands {
            LiftCommands(model: model)
            // File ▸ Import from iPhone or iPad: a progress photo taken with the phone (Body).
            ImportFromDevicesCommands()
        }
        Window("Session", id: SessionWindow.id) {
            if let model {
                SessionWindow(model: model)
            }
        }
        .defaultSize(width: 1080, height: 760)
        .windowResizability(.contentMinSize)
        // Opened from the Session menu and the toolbar's Resume, which know whether there's a
        // session; an item of its own in the Window menu would open it without one.
        .commandsRemoved()
        Settings {
            if let model {
                MacSettings(model: model)
            }
        }
        #else
        WindowGroup {
            if let model {
                AppRoot(model: model)
            }
        }
        .commands { LiftCommands(model: model) }
        #if os(visionOS)
        // Room for a section's own sidebar beside the iPad's layout: at visionOS's 1280 the
        // tables beside their inspectors clip, and at 1440 a page of three columns (the meal plan,
        // its groceries and prep) cut its rows short. The Vision boards' own size.
        .defaultSize(width: 1600, height: 900)
        #endif
        #endif
    }
}

/// The app's window: the model in the environment, links from the widget and the Live Activity, and
/// Health brought up to date on launch and on each return.
private struct AppRoot: View {
    let model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS) && DEBUG
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        RootView()
            .environment(model)
            .onOpenURL { url in model.open(url) }
            // The Mac's forms look as they do on the other platforms, in sheets and panes alike.
            .formStyle(.grouped)
            // One accent: a switch that's on is ultramarine like everything else, not the system's green.
            .tint(Color.accentColor)
            #if os(macOS) && DEBUG
        // -openSettings opens the Settings window, for checking its panes.
        .task { if LaunchOptions.current.has("-openSettings") { openSettings() } }
            #endif
            .task {
                // Tests and UI tests ask Health nothing.
                guard !LaunchOptions.current.isQuiet else { return }
                await HealthBridge.shared.requestAddedTypes()
                // Observing first: the read after it stands for the observer's first call.
                model.startHealthObserving()
                await model.refreshHealthIfStale()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    model.reloadIfChanged()
                    if model.today != .today { model.recompute() }
                    // Sleep, weigh-ins, steps and outside workouts came in while the app was away.
                    Task { await model.refreshHealthIfStale() }
                }
            }
    }
}
