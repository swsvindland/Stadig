import SwiftUI
import SystemCore

extension View {
    /// `-sheet <name>` opens a sheet that hangs off a screen's own state once that screen appears,
    /// for checking it without the taps to reach it: `lifeMode` (with `-showSettings`), `caffeine`
    /// (drinks on, as `-seedSupplements` has them), `phase` (a recommendation ready, no plan),
    /// `meal` (with a logger open on a meal being logged), `day` (`-tab log`), `time` (with a logger
    /// open), `steps` (with `-prepCounter`), `supplement` (Today's supplements), `mealPlanSetup`
    /// (`-tab plan`, no meal plan), `targets` (`-tab plan`, or `-onboardingStep start`: the targets
    /// sheet) and `finishLine` (`-tab plan`, Leaner among the goals). Debug builds only; elsewhere it
    /// does nothing. Three more don't come through here: `-sheet weighIn` and `-sheet replan` are the
    /// model's own sheets, set at launch (`MacroTrackApp`), and `-miniCutLength` with `-sheet phase`
    /// pushes on to the mini-cut's length, a page in the chooser's stack (`PhaseChooser`).
    func debugSheet(_ name: String, open: @escaping () -> Void) -> some View {
        #if DEBUG
        modifier(DebugSheetOpener(name: name, open: open))
        #else
        self
        #endif
    }
}

#if DEBUG
private struct DebugSheetOpener: ViewModifier {
    /// The sheets already opened, so one closed doesn't open again when its screen comes back.
    private static var opened: Set<String> = []
    let name: String
    let open: () -> Void

    func body(content: Content) -> some View {
        content.task {
            guard LaunchOptions.current.value(after: "-sheet") == name, !Self.opened.contains(name) else { return }
            Self.opened.insert(name)
            // After the screen's own first layout, so the sheet has somewhere to present from.
            try? await Task.sleep(for: .milliseconds(400))
            open()
        }
    }
}
#endif
