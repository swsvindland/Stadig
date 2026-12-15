import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("Swap options")
struct SwapOptionsTests {
    let bench = Fixture.catalog.resolve("barbell-bench-press")
    let availability = DockSupport.gym.availability

    func options(_ query: String, avoid: Set<String> = []) -> [Exercise] {
        SwapOptions.options(for: bench, query: query, catalog: Fixture.catalog, availability: availability, injuries: [], avoid: avoid)
    }

    @Test func withNoQueryTheBestFitsInThisGym() {
        let found = options("")
        #expect(!found.isEmpty && found.count <= 20)
        #expect(!found.contains { $0.id == bench.id })
        #expect(found.map(\.id) == Substitutions.candidates(for: bench, in: Fixture.catalog.all, availability: availability, limit: 20).map(\.id))
    }

    @Test func thePersonsAvoidedExercisesAreLeftOut() throws {
        let first = try #require(options("").first)
        #expect(!options("", avoid: [first.id]).contains { $0.id == first.id })
    }

    /// The nearest thing to a machine's steady piece is its own intervals, and someone who can't have the machine, or wants
    /// an easy day, isn't asking for those.
    @Test(arguments: [("stairmaster-zone-2", "stairmaster-intervals"), ("stairmaster-intervals", "stairmaster-zone-2")])
    func cardioOffersItsOwnKindFirst(id: String, theOther: String) throws {
        let current = Fixture.catalog.resolve(id)
        let style = try #require(current.conditioning?.style)
        let found = SwapOptions.options(for: current, query: "", catalog: Fixture.catalog, availability: availability, injuries: [], avoid: [])
        let same = found.prefix { $0.conditioning?.style == style }
        #expect(same.count >= 3 && found.count <= 20)
        #expect(found.dropFirst(same.count).allSatisfy { $0.conditioning?.style != style })
        #expect(found.dropFirst(same.count).first?.id == theOther)
        // Otherwise the best fits in their order.
        let best = Substitutions.candidates(for: current, in: Fixture.catalog.all, availability: availability, limit: .max).map(\.id)
        #expect(same.map(\.id) == best.filter { Fixture.catalog.resolve($0).conditioning?.style == style })
    }

    @Test func aSearchLooksThroughTheGymsStrengthExercises() {
        let found = options("press")
        #expect(!found.isEmpty && found.count <= 30)
        #expect(found.allSatisfy { $0.kind == .strength && availability.allows($0) })
    }
}
