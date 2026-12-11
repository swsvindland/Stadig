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
        // In a #"""-delimited string only `"""#` ends it and only `\#` starts an escape. JSON can't hold `"""` (a
        // quote inside a JSON string is always escaped), but it can hold `\#`: a backslash before a `#` in some
        // text is written `\\#`. Most characters after it would fail the compile, but some would compile into other
        // text (`\#n` a newline, `\#(…)` an interpolation, `\#\` a backslash), so the build refuses the file.
        let script = ##"""
            if grep -qF '\#' "$1"; then
              echo "error: $1 holds a backslash before a #, which the #-delimited string it is built into would read as an escape" >&2
              exit 1
            fi
            { printf 'let exerciseLibraryJSON = #"""\n'; cat "$1"; printf '\n"""#\n'; } > "$2"
            """##
        return [
            .buildCommand(
                displayName: "Building library.json into \(target.name)", executable: URL(filePath: "/bin/sh"),
                arguments: ["-c", script, "sh", input.path(percentEncoded: false), output.path(percentEncoded: false)],
                inputFiles: [input], outputFiles: [output])
        ]
    }
}
