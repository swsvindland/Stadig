import NutritionEngine
import SwiftUI
import SystemCore

// What `Components/Sources.swift`, the same file in both apps, takes from this one.

extension SourceTopic {
    /// Everything Stadig Macro's numbers and advice rest on.
    static var all: [SourceTopic] { MacroSources.all }
}

extension View {
    func sourcesGround() -> some View { inkForm() }
    func sourcesSheetSize() -> some View { macSheetSize(width: 520, height: 620) }
}
