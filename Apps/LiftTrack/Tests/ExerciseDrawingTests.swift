import ExerciseLibrary
import Foundation
import Testing

@testable import LiftTrack

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The drawings the library's guides name: each is in the app's asset catalog, a template (so it
/// takes the text's colour on ink, paper and glass), and a drill's drawings share one frame.
@Suite("Exercise drawings")
struct ExerciseDrawingTests {
    private struct Loaded {
        var size: CGSize
        var isTemplate: Bool
    }

    private static func load(_ step: ExerciseGuide.Step) -> Loaded? {
        let name = GuideDrawing.asset(step.drawing)
        #if canImport(UIKit)
        guard let image = UIImage(named: name) else { return nil }
        return Loaded(size: image.size, isTemplate: image.renderingMode == .alwaysTemplate)
        #else
        guard let image = NSImage(named: name) else { return nil }
        return Loaded(size: image.size, isTemplate: image.isTemplate)
        #endif
    }

    @Test func everyDrawingIsInTheCatalog() {
        for guide in ExerciseGuide.all {
            for step in guide.steps {
                #expect(Self.load(step) != nil, "\(guide.exerciseID): \(step.drawing)")
            }
        }
    }

    @Test func drawingsAreTemplates() {
        for guide in ExerciseGuide.all {
            for step in guide.steps {
                #expect(Self.load(step)?.isTemplate == true, "\(step.drawing)")
            }
        }
    }

    @Test func oneDrillsDrawingsShareAFrame() {
        for guide in ExerciseGuide.all {
            let sizes = Set(guide.steps.compactMap { Self.load($0)?.size }.map { "\($0.width)x\($0.height)" })
            #expect(sizes.count == 1, "\(guide.exerciseID): \(sizes)")
        }
    }

    @Test func everyCatalogDrawingIsUsed() throws {
        // The simulator, and the app on the Mac, read this Mac's files, so the catalog's source folder is
        // found from this file.
        let guides = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "iOS/Resources/Assets.xcassets/Guides")
        let named = try FileManager.default.contentsOfDirectory(atPath: guides.path)
            .filter { $0.hasSuffix(".imageset") }.map { String($0.dropLast(".imageset".count)) }
        let used = Set(ExerciseGuide.all.flatMap(\.steps).map(\.drawing))
        #expect(!named.isEmpty)
        for name in named { #expect(used.contains(name), "\(name) is drawn but no step shows it") }
    }

    @Test func theSessionOffersItOnlyWithAGuide() {
        let catalog = ExerciseCatalog()
        #expect(HowToButton.drawing(for: catalog.resolve("wall-slides")) == "wall-slides-2")
        #expect(HowToButton.drawing(for: catalog.resolve("barbell-bench-press")) == nil)
    }
}
