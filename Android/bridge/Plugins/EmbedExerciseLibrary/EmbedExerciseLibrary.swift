import Foundation
import PackagePlugin

/// Builds ExerciseLibrary's library.json into the target as a string, `exerciseLibraryJSON`. ExerciseLibrary
/// reads the file from its resource bundle through `Bundle.module`, which looks for the bundle beside the app or
/// the library that holds it; an Android app has no such folder (it loads its libraries from inside the APK), so
/// the lookup stops the process there. SwiftPM's `.embedInCode` would write the file as an array of 340,000
/// bytes, which takes minutes to compile; a raw string literal compiles at once.
@main
struct EmbedExerciseLibrary: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: any Target) async throws -> [Command] {
        let library = target.recursiveTargetDependencies
            .compactMap { $0 as? SourceModuleTarget }
            .first { $0.name == "ExerciseLibrary" }?
            .sourceFiles.first { $0.url.lastPathComponent == "library.json" }
        guard let input = library?.url else {
            Diagnostics.error("\(target.name) doesn't depend on ExerciseLibrary, or it has no library.json")
            return []
        }
        let output = context.pluginWorkDirectoryURL.appending(path: "ExerciseLibraryJSON.swift")
        // JSON never holds `"""#` or `\#`, the only things that end or escape a #"""-delimited string.
        let script = ##"{ printf 'let exerciseLibraryJSON = #"""\n'; cat "$1"; printf '\n"""#\n'; } > "$2""##
        return [
            .buildCommand(
                displayName: "Building library.json into \(target.name)", executable: URL(filePath: "/bin/sh"),
                arguments: ["-c", script, "sh", input.path(percentEncoded: false), output.path(percentEncoded: false)],
                inputFiles: [input], outputFiles: [output])
        ]
    }
}
