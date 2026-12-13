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

    @Test func aSearchLooksThroughTheGymsStrengthExercises() {
        let found = options("press")
        #expect(!found.isEmpty && found.count <= 30)
        #expect(found.allSatisfy { $0.kind == .strength && availability.allows($0) })
    }
}
