import AppIntents
import FoodDatabase
import HealthBridge
import NutritionEngine
import SwiftUI
import SystemCore

#if canImport(UIKit)
import UIKit
#endif

@main
struct MacroTrackApp: App {
    /// Nil while XCTest hosts the unit tests: they build models of their own, and the app stays
    /// out of their way.
    @State private var model: AppModel? = nil
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @AppStorage(MenuBarToday.shownKey) private var showsMenuBar = true
    @NSApplicationDelegateAdaptor(MenuBarAppDelegate.self) private var appDelegate
    #endif

    init() {
        let launch = LaunchOptions.current
        // The tests' models never reach Health either.
        if launch.isQuiet { HealthBridge.shared.disable() }
        guard !launch.isHostingTests else { return }
        if launch.isUITesting { Platform.disableAnimations() }
        let model = AppModel.shared
        _model = State(initialValue: model)
        model.ai.configure(catalog: model.catalog, allowCloud: model.settings.allowCloudAI)
        #if DEBUG
        // -seedSampleData fills an empty store (-seedOwnTargets gives it a coach's targets); -tab plan|progress (or foods|mealplan|supplements|history,
        // the sidebar's) opens a tab; -daysAgo 1 opens Today on an earlier day; -log search|describe|quickAdd
        // opens a logger, and -seedReview gives it a meal to check; -toastSeconds 30 holds a toast, where a
        // UI test's steps take longer than its few seconds. For checking screens quickly, and for the UI tests.
        if launch.has("-seedSampleData") { SampleData.seedIfEmpty(model) }
        if launch.has("-seedOwnTargets") { SampleData.seedOwnTargets(model) }
        if launch.has("-seedCheckIn") { SampleData.seedCheckIn(model) }
        if let kind = launch.value(after: "-seedPhase").flatMap(PhaseKind.init(rawValue:)) { SampleData.seedPhase(model, kind) }
        if launch.has("-seedDeload") { SampleData.seedDeload(model, in: launch.number(after: "-seedDeload") ?? 0) }
        // The plan Stadig Macro runs, at the moments worth looking at: three weeks into a cut with the
        // week's questions, a deload deciding (Keep cutting), the finish line, goals moved on from the
        // plan's, and a trip for the mini-cut's length. Each with -inMemoryStore, which keeps Stadig
        // Lift's side of the shared container (its summary, deloads, the profile) a temporary folder.
        if launch.has("-seedManagedCut") { SampleData.seedManagedCut(model) }
        if launch.has("-seedCutDecision") { SampleData.seedCutDecision(model) }
        if launch.has("-seedFinishLine") { SampleData.seedFinishLine(model) }
        if launch.has("-seedGoalsChanged") { SampleData.seedGoalsChanged(model) }
        if launch.has("-seedTrip") { SampleData.seedTrip(model) }
        if launch.has("-seedLongHistory") { SampleData.seedLongHistory(model, years: launch.number(after: "-seedLongHistory") ?? 5) }
        if launch.has("-seedSupplements") { SampleData.seedSupplements(model) }
        if launch.has("-seedUpcoming") { SampleData.seedUpcoming(model) }
        if launch.has("-seedToday") { SampleData.seedToday(model) }
        if launch.has("-showSupplements") { model.showSupplements = true }
        if launch.has("-showSettings") { model.showSettings = true }
        if launch.has("-seedMealTiming") || launch.has("-seedFast") { SampleData.seedMealTiming(model, fast: launch.has("-seedFast")) }
        if launch.has("-showFast") { model.showFast = true }
        if launch.value(after: "-sheet") == "weighIn" { model.showWeighIn = true }
        // Replan over whichever tab opens, as Today's rows open it (with a plan: -seedPlan).
        if launch.value(after: "-sheet") == "replan" { model.showReplan = true }
        if let tab = launch.value(after: "-tab") {
            model.tab = AppTab.allCases.first { $0.rawValue.lowercased() == tab.lowercased() } ?? .today
        }
        if let days = launch.number(after: "-daysAgo") { model.show(day: model.today.adding(days: -days)) }
        if let mode = launch.value(after: "-log") { model.logger = LogMode(rawValue: mode) }
        if let hour = launch.number(after: "-logHour") {
            model.loggerTime = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date())
        }
        // The logger's time on the day's last food, so -sheet meal has a meal to show.
        if launch.value(after: "-sheet") == "meal", let last = model.allEntries(on: model.selectedDay).last { model.loggerTime = last.date }
        if let seconds = launch.number(after: "-toastSeconds") { model.toastTime = .seconds(seconds) }
        if launch.has("-stubDescribe") { SampleData.stubDescribe(model) }
        // -prepCounter 6 opens counter mode on the meal plan (-seedMealPlan) at that step, run at the
        // plan's pace so far, so its timers are part way.
        if launch.has("-prepCounter"), let plan = model.mealPlan {
            model.prepRun = PrepRun.underway(plan, at: launch.number(after: "-prepCounter") ?? 0, now: Date())
            model.showPrepCounter = true
        }
        #endif
        // From here on, off the main thread: launch and its seeds ran with the numbers ready.
        model.backgroundAnalysis = true
        MacroShortcuts.updateAppShortcutParameters()
        // Reminders' Taken button; tests and UI tests never schedule any.
        if !launch.isQuiet { SupplementReminders.register() }
    }

    /// The Mac's one window: the model holds what's on screen (the tab, the logger, the day), so a
    /// second window would only mirror it.
    static let mainWindow = "main"

    var body: some Scene {
        #if os(macOS)
        Window("Stadig Macro", id: Self.mainWindow) {
            if let model { root(model).frame(minWidth: 900, minHeight: 580) }
        }
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .commands { MacroCommands(model: model) }
        Settings {
            if let model { MacSettingsView().environment(model) }
        }
        // Logging without the window: what's left in the menu bar, and a compact Today under it.
        // Not while XCTest hosts the tests, when there's no model.
        MenuBarExtra(isInserted: Binding(get: { model != nil && showsMenuBar }, set: { showsMenuBar = $0 })) {
            if let model { MenuBarToday().environment(model) }
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
        #else
        WindowGroup {
            if let model { root(model) }
        }
        .commands { MacroCommands(model: model) }
        #if os(visionOS)
        // Room for a section's own sidebar beside the iPad's layout: at visionOS's 1280 the
        // tables beside their inspectors clip, and at 1440 a page of three columns (the meal plan,
        // its groceries and prep) cut its rows short. The Vision boards' own size.
        .defaultSize(width: 1600, height: 900)
        #endif
        #endif
    }

    private func root(_ model: AppModel) -> some View {
        RootView()
            // The grouped forms of iPhone and iPad everywhere: the Mac's default puts labels in a
            // column of their own, which reads badly in a sheet.
            .formStyle(.grouped)
            .environment(model)
            .onOpenURL { url in DeepLink.open(url, model: model) }
            .task {
                // Unless becoming active just did.
                await model.refreshHealthIfStale()
                model.startHealthObserving()
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    model.cameToFront()
                    model.refreshDay()
                    // Apple Intelligence may have been turned on, or finished downloading, meanwhile.
                    model.ai.configure(catalog: model.catalog, allowCloud: model.settings.allowCloudAI)
                    Task { await model.refreshHealthIfStale() }
                    // What another device logged while Health couldn't be written (the phone locked,
                    // Health not connected yet) goes in now, not at the next import.
                    model.healthBackfill?.run()
                    // The system ends a fast's Live Activity after about 8 hours; opening the app starts it again.
                    if model.usesSystemServices { FastActivityBridge.update(model) }
                case .background:
                    model.wentToBackground()
                    releaseCatalogMemory(model)
                default:
                    break
                }
            }
            // Hidden or minimized, both this and the scene phase fire. The model takes the first.
            .onGoingAway(left: { model.wentToBackground() }, returned: { model.cameToFront() })
            #if canImport(UIKit)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            releaseCatalogMemory(model)
        }
            #endif
    }

    /// What searches keep around, freed off the main thread; the next search is as quick as after launch.
    private func releaseCatalogMemory(_ model: AppModel) {
        let catalog = model.catalog
        Task.detached(priority: .utility) { catalog.releaseMemory() }
    }
}

/// macrotrack://log, scan, camera, describe, quickadd, weigh: the widget buttons and Shortcuts land
/// straight on the step they name, in place of any sheet already up.
enum DeepLink {
    @MainActor
    static func open(_ url: URL, model: AppModel) {
        guard model.onboarded else { return }
        model.selectedDay = model.today
        func log(_ mode: LogMode) {
            model.dismissSheets()
            model.openLogger(mode)
        }
        switch url.host() {
        case "log", "search": log(.search)
        case "scan": log(.scan)
        case "camera", "photo": log(.camera)
        case "describe": log(.describe)
        case "quickadd": log(.quickAdd)
        case "weigh":
            model.dismissSheets()
            model.showWeighIn = true
        case "supplements":
            model.dismissSheets()
            if model.tracksSupplements {
                model.tab = .supplements
            } else {
                model.showSupplements = true
            }
        case "fast":
            model.dismissSheets()
            model.tab = .today
            if model.tracksMealTiming { model.showFast = true }
        case "plan": model.tab = .plan
        default: model.tab = .today
        }
    }
}
