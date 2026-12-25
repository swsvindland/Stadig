import Foundation
import SystemRecords

/// Shared files in a folder of their own that isn't made yet. Whoever asks for them deletes it.
func temporarySharedFiles(problem: @escaping @Sendable (SharedFileProblem) -> Void = { _ in }) -> SharedFiles {
    let directory = FileManager.default.temporaryDirectory.appending(path: "stadig-shared-\(UUID().uuidString)", directoryHint: .isDirectory)
    return SharedFiles(directory: directory, access: .direct, problem: problem)
}
