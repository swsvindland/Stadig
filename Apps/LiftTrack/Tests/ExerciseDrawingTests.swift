import ExerciseLibrary
import Testing

@testable import LiftTrack

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A drill's steps are words for now. Its drawings stay out of the app until their artist has agreed
/// to the App Store's copy protection (docs/lift.md, "How to do it").
@Suite("Exercise drawings")
struct ExerciseDrawingTests {
    /// `Scripts/exercise-drawings.sh` writes into the asset catalog, so running it would put them in.
    @Test func noDrawingIsInTheApp() {
        for step in ExerciseGuide.all.flatMap(\.steps) {
            let name = "Guides/\(step.drawing)"
            #if canImport(UIKit)
            #expect(UIImage(named: name) == nil, "\(name)")
            #else
            #expect(NSImage(named: name) == nil, "\(name)")
            #endif
        }
    }

    @Test func theSessionOffersItOnlyWithAGuide() {
        let catalog = ExerciseCatalog()
        #expect(HowToButton.isOffered(for: catalog.resolve("wall-slides")))
        #expect(!HowToButton.isOffered(for: catalog.resolve("barbell-bench-press")))
    }
}
