import Foundation
import NutritionEngine

/// The widgets' snapshot (NutritionEngine's) in its file, written by the app to the App Group so they render without opening the
/// database.
nonisolated extension MacroSnapshot {
    static let groupID = "group.dev.svindland.stadig"

    /// Where the app writes it and the widgets read it, in the App Group.
    static var appGroupURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appending(path: "MacroTrack", directoryHint: .isDirectory).appending(path: "widget.json")
    }

    /// The snapshot at `url` (the App Group's by default); empty when there's none or it can't be read.
    static func load(from url: URL? = appGroupURL) -> MacroSnapshot {
        guard let url, let data = try? Data(contentsOf: url),
            let snapshot = try? JSONDecoder().decode(MacroSnapshot.self, from: data)
        else { return .empty }
        return snapshot
    }

    /// Writes it to `url` unless what's there says the same (apart from when it was written).
    /// Returns whether it wrote, so callers reload timelines only then.
    @discardableResult
    func save(to url: URL? = appGroupURL) -> Bool {
        guard let url else { return false }
        var mine = self
        mine.updated = .distantPast
        var old = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(MacroSnapshot.self, from: $0) }
        old?.updated = .distantPast
        guard old != mine else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(self).write(to: url, options: .atomic)
            return true
        } catch {
            // The widgets keep the last snapshot; the next change tries again.
            return false
        }
    }
}
