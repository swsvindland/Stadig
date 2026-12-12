import Testing

/// Every suite in this target nests under this one. `.serialized` orders tests only within the suite (and the
/// suites inside it), and SystemZoneTests changes the process's TZ while it runs, which races another suite's
/// getenv on glibc: one parent keeps all three out of each other's way.
@Suite("LiftCore", .serialized)
struct LiftCoreSuites {}
