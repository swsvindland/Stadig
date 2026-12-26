import NutritionEngine
import SwiftUI
import SystemCore

// What `Components/Sources.swift`, the same file in both apps, takes from this one.

extension SourceTopic {
    /// Everything Stadig Macro's numbers and advice rest on.
    static var all: [SourceTopic] { MacroSources.all }
}

extension SourcesLink {
    /// The link of a page NutritionEngine lists, with that page's topics and name.
    init(_ page: MacroSources.Page, drinks: Bool = false, mealTiming: Bool = false) {
        self.init(page.topics(drinks: drinks, mealTiming: mealTiming), screen: page.rawValue)
    }
}

extension View {
    func sourcesGround() -> some View { inkForm() }
    func sourcesSheetSize() -> some View { macSheetSize(width: 520, height: 620) }
}
