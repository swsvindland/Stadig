import Foundation
import SystemCore

/// A shared file's wrapper: which schema the payload is in, who wrote it and when.
public struct SharedEnvelope<T: Codable & Sendable>: Codable, Sendable {
    public var schemaVersion: Int
    public var writtenBy: AppID
    public var writtenAt: Date
    public var payload: T

    public init(schemaVersion: Int, writtenBy: AppID, writtenAt: Date, payload: T) {
        self.schemaVersion = schemaVersion
        self.writtenBy = writtenBy
        self.writtenAt = writtenAt
        self.payload = payload
    }
}

/// The envelope fields every shared file has, whatever its payload.
public struct EnvelopeHeader: Decodable, Sendable {
    public var schemaVersion: Int
    public var writtenAt: Date

    /// Nil for bytes that aren't a shared file's.
    public static func read(_ data: Data) -> EnvelopeHeader? {
        try? SystemJSON.decoder().decode(EnvelopeHeader.self, from: data)
    }
}

/// A file in the shared container: where it lives, its payload type and schema version, and how to
/// upgrade an older file.
public struct SharedKey<T: Codable & Sendable>: Sendable {
    public let path: String
    public let schemaVersion: Int
    let migrate: (@Sendable (inout [String: Any], Int) throws -> Void)?

    /// `migrate` upgrades an older file by one version (from the `Int` to the `Int + 1`). It receives
    /// the whole envelope's JSON object, so it works for any payload shape (objects and arrays): the
    /// payload is under "payload", dates are milliseconds since 1970. Called once per step, oldest
    /// first; the envelope's "schemaVersion" is updated for you. Without it, an older file is decoded
    /// as is.
    public init(path: String, schemaVersion: Int, migrate: (@Sendable (inout [String: Any], Int) throws -> Void)? = nil) {
        self.path = path
        self.schemaVersion = schemaVersion
        self.migrate = migrate
    }

    /// Decodes an envelope, migrating it step by step when older. Nil when it's newer than this key, which `newer` hears of with
    /// the file's schema.
    func decodeEnvelope(_ data: Data, newer: (Int) -> Void = { _ in }) throws -> SharedEnvelope<T>? {
        let decoder = SystemJSON.decoder()
        let header = try decoder.decode(EnvelopeHeader.self, from: data)
        if header.schemaVersion > schemaVersion {
            newer(header.schemaVersion)
            return nil
        }
        if header.schemaVersion == schemaVersion || migrate == nil {
            var envelope = try decoder.decode(SharedEnvelope<T>.self, from: data)
            envelope.schemaVersion = schemaVersion
            return envelope
        }
        try JSONValue.refuseNestedTooDeep(data)
        guard var json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SystemStoreError.payloadNotAnObject(kind: path)
        }
        for version in RecordCoding.steps(from: header.schemaVersion, to: schemaVersion) {
            try migrate?(&json, version)
            json["schemaVersion"] = version + 1
        }
        return try decoder.decode(SharedEnvelope<T>.self, from: JSONSerialization.data(withJSONObject: json))
    }

    /// `decodeEnvelope`, with nil for a file that's damaged too. `problem` hears why it's nil.
    func open(_ data: Data, problem: (SharedFileProblem) -> Void) -> SharedEnvelope<T>? {
        do {
            return try decodeEnvelope(data) { problem(.newerSchema(path: path, onDisk: $0, known: schemaVersion)) }
        } catch {
            problem(.unreadable(path: path, kind: LogWords.of(error)))
            return nil
        }
    }
}

extension SharedKey where T == SharedProfile {
    /// Setup answers, asked once and shared by every app.
    public static var profile: SharedKey<SharedProfile> { SharedKey(path: "core/profile.json", schemaVersion: SharedProfile.schemaVersion) }
}

extension SharedKey where T == [LifeModePeriod] {
    /// Tombstones included (schema 2), so a delete in one app reaches the others; version 1 files decode as is.
    public static var lifeModes: SharedKey<[LifeModePeriod]> { SharedKey(path: "core/life-modes.json", schemaVersion: LifeModePeriod.schemaVersion) }
}

extension SharedKey where T == SystemCalendar {
    public static var calendar: SharedKey<SystemCalendar> { SharedKey(path: "core/calendar.json", schemaVersion: 1) }
}

extension SharedKey where T == NutritionSummary {
    /// Published by Stadig Macro.
    public static var nutrition: SharedKey<NutritionSummary> {
        SharedKey(path: "apps/\(AppID.macroTrack.rawValue)/nutrition.json", schemaVersion: NutritionSummary.schemaVersion)
    }
}

extension SharedKey where T == AppSummary {
    /// Each app's published summary, for the other app.
    public static func summary(_ app: AppID) -> SharedKey<AppSummary> {
        SharedKey(path: "apps/\(app.rawValue)/summary.json", schemaVersion: AppSummary.schemaVersion(of: app))
    }
}

extension SharedKey where T == ScoreHistory {
    /// Each app's scores day by day, beside its summary, for how each has moved
    /// (`RecordStore.recordScores`).
    public static func scores(_ app: AppID) -> SharedKey<ScoreHistory> {
        SharedKey(path: "apps/\(app.rawValue)/scores.json", schemaVersion: ScoreHistory.schemaVersion)
    }
}
