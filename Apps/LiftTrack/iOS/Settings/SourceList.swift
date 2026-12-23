import LiftEngine
import SwiftUI
import SystemCore

// What `Components/Sources.swift`, the same file in both apps, takes from this one.

extension SourceTopic {
    /// Everything Stadig Lift's numbers and advice rest on.
    static var all: [SourceTopic] { LiftSources.all }
}

extension SourcesLink {
    /// The link of a page LiftEngine lists, with that page's topics and name.
    init(_ page: LiftSources.Page) { self.init(page.topics, screen: page.rawValue) }
}

extension View {
    func sourcesGround() -> some View { inkList() }
    func sourcesSheetSize() -> some View { sheetFrame() }
}
