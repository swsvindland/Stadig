import Foundation
import SystemCore
import SystemStore
import Testing

/// Where a profile's stamp is damaged: with the record's beside it, inside alone, or as an app that didn't look at one wrote it
/// down, which whole milliseconds do have room for.
enum DamagedProfile: CaseIterable {
    case recordAndProfile, profileAlone, writtenDown

    /// `backup` with its profile so, and without the shared files that came with it.
    func damage(_ backup: Data) throws -> Data {
        var file = try #require(JSONSerialization.jsonObject(with: backup) as? [String: Any])
        var records = try #require(file["records"] as? [[String: Any]])
        let index = try #require(records.firstIndex { $0["kind"] as? String == ProfileRecord.kind })
        var payload = try #require(records[index]["payload"] as? [String: Any])
        payload["profile"] = try stamped(payload["profile"])
        if self == .recordAndProfile {
            payload["updatedAt"] = 1e300
            records[index]["updatedAt"] = 1e300
        }
        records[index]["payload"] = payload
        file["records"] = records
        file["shared"] = [String: Any]()
        return try JSONSerialization.data(withJSONObject: file)
    }

    /// The shared profile's file with its stamp so, whoever wrote it and whenever.
    func damage(sharedIn container: SharedContainer) throws {
        let url = container.directory.appending(path: SharedKey<SharedProfile>.profile.path)
        var file = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        file["payload"] = try stamped(file["payload"])
        try JSONSerialization.data(withJSONObject: file).write(to: url)
    }

    private func stamped(_ profile: Any?) throws -> [String: Any] {
        var profile = try #require(profile as? [String: Any])
        profile["updatedAt"] = self == .writtenDown ? Int64(9_223_372_036_854_773_760) as Any : 1e300
        return profile
    }
}
