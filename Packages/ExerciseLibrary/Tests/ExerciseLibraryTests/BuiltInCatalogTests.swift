import Testing

@testable import ExerciseLibrary

@Suite("Built-in catalog")
struct BuiltInCatalogTests {
    /// The catalog is Swift source in the library, not a resource file, so an Android app has nothing to
    /// look for. The count pins it through the move from `library.json`.
    @Test func theCatalogNeedsNoBundle() {
        #expect(ExerciseLibrary.bundled.count == 334)
        #expect(Set(ExerciseLibrary.bundled.map(\.id)).count == 334)
        #expect(ExerciseLibrary.byID.count == 334)
    }
}
