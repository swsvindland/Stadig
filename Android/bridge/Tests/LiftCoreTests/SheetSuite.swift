import Foundation
import Testing

@testable import LiftCore

/// What the tests of the sheets Today opens share. Each sheet's are sent as Kotlin sends them: opened, changed and saved. The rules are
/// LiftEngine's, with tests of their own; these are what crosses, what's kept of the draft from one request to the next, and what lands in
/// the store. At noon on Wednesday 2026-12-16 in Oslo, unless a test says otherwise.
protocol SheetSuite {}

extension SheetSuite {
    typealias Today = LiftCoreSuites.TodayScreenTests
    static var now: Int64 { Today.december16 }
    static func date(_ millis: Int64) -> Date { Date(timeIntervalSince1970: Double(millis) / 1000) }

    static func decoded<Screen: Decodable>(_ json: String) throws -> Screen { try JSONDecoder().decode(Screen.self, from: Data(json.utf8)) }

    /// That each request is refused as one that says too little, and that nothing is written.
    static func expectInvalid(_ app: LiftApp, _ calls: [(String, () throws -> Void)]) throws {
        _ = try app.statusJSON(nowMillis: now, zoneID: Today.oslo)
        let before = app.revision
        for (what, call) in calls {
            let error = #expect(throws: LiftCoreError.self, "\(what)") { try call() }
            guard case .invalidRequest = error else {
                Issue.record("\(what) was \(String(describing: error))")
                continue
            }
        }
        #expect(app.revision == before)
    }

    /// That each call, as the process's first, closes a session that was left open for hours and keeps it.
    static func expectClosesAnOldSession(_ calls: [(String, (LiftApp, _ late: Int64) throws -> Void)]) throws {
        typealias Live = LiftCoreSuites.LiveSessionTests
        let late = Live.at(10 + 7 * 3600)
        for (what, call) in calls {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Live.started(in: folder)
            _ = try Live.send(app, Live.request("log", set: try Live.logger(start).setID), at: Live.at(10))
            let reopened = try Live.openApp(folder)
            try call(reopened, late)
            #expect(try Live.records(reopened).count == 1 && reopened.live == nil, "\(what)")
            #expect(!FileManager.default.fileExists(atPath: Live.liveFile(folder).path), "\(what)")
        }
    }

    /// The draft with something changed.
    static func with<Value>(_ value: Value, _ change: (inout Value) -> Void) -> Value {
        var value = value
        change(&value)
        return value
    }
}
