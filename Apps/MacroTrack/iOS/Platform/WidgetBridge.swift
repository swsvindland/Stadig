import Foundation
import NutritionEngine
import SystemCore
import WidgetKit

/// Keeps the widgets' snapshot current.
enum WidgetBridge {
    @MainActor
    static func update(_ model: AppModel) {
        guard let analysis = model.analysis else { return }
        let snapshot = MacroSnapshot(
            analysis, today: model.today, weighIns: model.weighIns, log: model.foodLog, tracksMealTiming: model.tracksMealTiming,
            calendar: .current, updated: Date())
        if snapshot.save(to: model.widgetURL), model.usesSystemServices { WidgetCenter.shared.reloadAllTimelines() }
    }
}
