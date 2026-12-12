import Testing

#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

/// The SQLite every platform's store runs on: the system's on Apple platforms, and on Android (and Linux,
/// where CI lists the tests) the amalgamation `CSQLite` compiles, with the flags the store relies on.
@Suite("SQLite")
struct SQLiteTests {
    @Test func hasFullTextSearch() throws {
        var db: OpaquePointer?
        #expect(sqlite3_open(":memory:", &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        #expect(sqlite3_exec(db, "CREATE VIRTUAL TABLE t USING fts5(x)", nil, nil, nil) == SQLITE_OK)
        #expect(sqlite3_exec(db, "INSERT INTO t(x) VALUES ('lifting heavy things')", nil, nil, nil) == SQLITE_OK)
        var statement: OpaquePointer?
        #expect(sqlite3_prepare_v2(db, "SELECT count(*) FROM t WHERE t MATCH 'heavy'", -1, &statement, nil) == SQLITE_OK)
        defer { sqlite3_finalize(statement) }
        #expect(sqlite3_step(statement) == SQLITE_ROW)
        #expect(sqlite3_column_int(statement, 0) == 1)
    }

    // The #if is inside the body, never around the test: Android compares its test count with the host's.
    @Test func theVendoredBuildIsTheOneChosen() {
        #if !canImport(SQLite3)
        #expect(String(cString: sqlite3_libversion()) == "3.55.0")
        for option in ["ENABLE_FTS5", "TEMP_STORE=3", "OMIT_LOAD_EXTENSION", "DQS=0", "DEFAULT_WAL_SYNCHRONOUS=1", "OMIT_DEPRECATED"] {
            #expect(sqlite3_compileoption_used(option) == 1, "\(option)")
        }
        #else
        #expect(sqlite3_libversion_number() / 1_000_000 == 3)
        #endif
    }
}
