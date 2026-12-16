import LiftEngine
import SwiftUI
import SystemCore

// What `Components/Sources.swift`, the same file in both apps, takes from this one.

extension SourceTopic {
    /// Everything Stadig Lift's numbers and advice rest on.
    static var all: [SourceTopic] { LiftSources.all }
}

extension View {
    func sourcesGround() -> some View { inkList() }
    func sourcesSheetSize() -> some View { sheetFrame() }
}
