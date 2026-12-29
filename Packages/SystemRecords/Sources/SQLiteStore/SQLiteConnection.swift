import Foundation
import SystemRecords

#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

/// A value bound to a statement parameter.
enum SQLiteValue {
    case text(String)
    case integer(Int64)
    case blob(Data)
}

/// The row a statement is on, read in place: valid only inside the `query` callback.
struct SQLiteRow {
    fileprivate let statement: OpaquePointer

    func int(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }

    func text(_ column: Int32) -> String {
        guard let text = sqlite3_column_text(statement, column) else { return "" }
        return String(decoding: UnsafeBufferPointer(start: text, count: Int(sqlite3_column_bytes(statement, column))), as: UTF8.self)
    }

    /// An empty blob has no pointer, so it reads as empty data, never as a missing value.
    func blob(_ column: Int32) -> Data {
        let count = Int(sqlite3_column_bytes(statement, column))
        guard count > 0, let bytes = sqlite3_column_blob(statement, column) else { return Data() }
        return Data(bytes: bytes, count: count)
    }
}

private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// One connection to a SQLite file, used by one caller at a time. Statements are prepared per call
/// (`prepared` for one that's run many times) and finalized before it returns, so closing never finds one left. Internal: `RecordDatabase` is
/// the API; the bridge's tests reach this through `@testable` to set a file's `user_version`.
final class SQLiteConnection {
    private var handle: OpaquePointer?

    /// Opens `path` (a file, or ":memory:"). `immutable` opens an existing file read-only and without
    /// locks, so not even a `-shm` file is made beside a file in WAL mode (and anything still only in
    /// its `-wal` isn't seen). It is for looking at a file before deciding to touch it.
    /// `readOnly` alone reads through the `-wal` without ever checkpointing it.
    init(path: String, immutable: Bool = false, readOnly: Bool = false, createIfMissing: Bool = true) throws(SystemStoreError) {
        var flags: Int32 = SQLITE_OPEN_NOMUTEX
        var target = path
        if immutable {
            var components = URLComponents()
            components.scheme = "file"
            components.path = path
            components.queryItems = [URLQueryItem(name: "immutable", value: "1")]
            target = components.string ?? "file:\(path)?immutable=1"
            flags |= SQLITE_OPEN_READONLY | SQLITE_OPEN_URI
        } else if readOnly {
            flags |= SQLITE_OPEN_READONLY
        } else {
            flags |= SQLITE_OPEN_READWRITE
            if createIfMissing { flags |= SQLITE_OPEN_CREATE }
        }
        var opened: OpaquePointer?
        let code = sqlite3_open_v2(target, &opened, flags, nil)
        guard code == SQLITE_OK, let opened else {
            let message = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open the file"
            sqlite3_close_v2(opened)
            throw SystemStoreError.database(code: code, message: message)
        }
        handle = opened
        sqlite3_busy_timeout(opened, 2000)
    }

    deinit { close() }

    /// Closes the connection; calling it again does nothing.
    func close() {
        guard let handle else { return }
        sqlite3_close_v2(handle)
        self.handle = nil
    }

    /// False from `close()` on.
    var isOpen: Bool { handle != nil }

    /// Whether a transaction is open. A failure doesn't say: SQLite ends the transaction itself on some, and leaves it
    /// open on others.
    var isInTransaction: Bool {
        guard let handle else { return false }
        return sqlite3_get_autocommit(handle) == 0
    }

    /// Runs statements that return no rows (several, separated by semicolons, are fine).
    func exec(_ sql: String) throws(SystemStoreError) {
        let handle = try open()
        let code = sqlite3_exec(handle, sql, nil, nil, nil)
        guard code == SQLITE_OK else { throw Self.failure(code, handle) }
    }

    /// The first column of the first row as an integer; nil if the query returns no row.
    func queryInt(_ sql: String, _ parameters: [SQLiteValue] = []) throws(SystemStoreError) -> Int64? {
        var value: Int64?
        try query(sql, parameters) { row in
            if value == nil { value = row.int(0) }
        }
        return value
    }

    /// Runs one statement with its parameters bound, to completion.
    func run(_ sql: String, _ parameters: [SQLiteValue] = []) throws(SystemStoreError) {
        try query(sql, parameters) { _ in }
    }

    /// Runs a query, calling `row` for each result row. Parameters are bound, never spliced into `sql`.
    func query(_ sql: String, _ parameters: [SQLiteValue] = [], row: (SQLiteRow) throws(SystemStoreError) -> Void) throws(SystemStoreError) {
        try prepared(sql) { statement throws(SystemStoreError) in try statement.query(parameters, row: row) }
    }

    /// Prepares `sql` for as long as `body` takes, to run it for one row after another: preparing it anew for each of a backup's records
    /// takes longer than reading them.
    func prepared<Result>(
        _ sql: String, _ body: (SQLiteStatement) throws(SystemStoreError) -> Result
    ) throws(SystemStoreError) -> Result {
        let handle = try open()
        var prepared: OpaquePointer?
        let prepareCode = sqlite3_prepare_v2(handle, sql, -1, &prepared, nil)
        guard prepareCode == SQLITE_OK, let statement = prepared else {
            sqlite3_finalize(prepared)
            throw Self.failure(prepareCode, handle)
        }
        defer { sqlite3_finalize(statement) }
        return try body(SQLiteStatement(statement: statement, handle: handle))
    }

    private func open() throws(SystemStoreError) -> OpaquePointer {
        guard let handle else { throw SystemStoreError.database(code: SQLITE_MISUSE, message: "the database is closed") }
        return handle
    }

    fileprivate static func failure(_ code: Int32, _ handle: OpaquePointer) -> SystemStoreError {
        .database(code: code, message: String(cString: sqlite3_errmsg(handle)))
    }
}

/// A statement that's prepared, for `SQLiteConnection.prepared`'s closure alone.
struct SQLiteStatement {
    fileprivate let statement: OpaquePointer
    fileprivate let handle: OpaquePointer

    /// Runs it to completion with these parameters bound, calling `row` for each result row.
    func query(_ parameters: [SQLiteValue], row: (SQLiteRow) throws(SystemStoreError) -> Void) throws(SystemStoreError) {
        // Whichever way it ends it's ready to be run again: one that isn't reset holds its transaction open, and what's bound to it stays.
        defer {
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
        }
        for (offset, parameter) in parameters.enumerated() {
            let index = Int32(offset + 1)
            let code: Int32
            switch parameter {
            case .text(let text):
                code = sqlite3_bind_text(statement, index, text, -1, transient)
            case .integer(let value):
                code = sqlite3_bind_int64(statement, index, value)
            case .blob(let data):
                if data.isEmpty {
                    // A nil pointer would bind NULL, which a NOT NULL payload column refuses.
                    code = sqlite3_bind_zeroblob(statement, index, 0)
                } else if data.count > Int(Int32.max) {
                    code = SQLITE_TOOBIG
                } else {
                    code = data.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), transient) }
                }
            }
            guard code == SQLITE_OK else { throw SQLiteConnection.failure(code, handle) }
        }
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return }
            guard code == SQLITE_ROW else { throw SQLiteConnection.failure(code, handle) }
            try row(SQLiteRow(statement: statement))
        }
    }
}
