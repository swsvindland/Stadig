import dev.svindland.stadig.buildlogic.disallowed
import dev.svindland.stadig.buildlogic.phonesAlone
import org.gradle.api.artifacts.component.ModuleComponentIdentifier
import org.gradle.api.artifacts.result.ResolvedComponentResult
import org.gradle.api.artifacts.result.ResolvedDependencyResult

// What may ship is only Google's libraries, Kotlin's and the Swift project's (AllowedGroups.kt has the
// list). This resolves what the module's release build would put in the app and fails on any other group.
// It looks at releaseRuntimeClasspath alone, so build and test tools (the formatter, JUnit) are outside it.

fun modulesBelow(root: ResolvedComponentResult): List<String> {
    val seen = mutableSetOf<ResolvedComponentResult>()
    val queue = ArrayDeque(listOf(root))
    while (queue.isNotEmpty()) {
        val next = queue.removeFirst()
        if (!seen.add(next)) continue
        next.dependencies.filterIsInstance<ResolvedDependencyResult>().forEach { queue.add(it.selected) }
    }
    return seen.mapNotNull { (it.id as? ModuleComponentIdentifier)?.let { id -> "${id.group}:${id.module}" } }.sorted()
}

abstract class CheckAllowedGroups : DefaultTask() {
    @get:Input
    abstract val modules: ListProperty<String>

    @get:Input
    abstract val modulePath: Property<String>

    @TaskAction
    fun check() {
        val byGroup = modules.get().groupBy { it.substringBefore(':') }
        val bad = disallowed(byGroup.keys) + phonesAlone(modulePath.get(), byGroup.keys)
        if (bad.isNotEmpty()) {
            throw GradleException(
                "Groups that may not ship in ${modulePath.get()}'s release build:\n" +
                    bad.joinToString("\n") { "  $it (${byGroup.getValue(it).joinToString()})" },
            )
        }
    }
}

// The root applies this plugin to every module; it registers the check for Android applications and libraries,
// the modules that ship (a plain Kotlin module would need its own case here).
pluginManager.withPlugin("com.android.library") { registerCheck("releaseRuntimeClasspath") }
pluginManager.withPlugin("com.android.application") { registerCheck("releaseRuntimeClasspath") }

fun registerCheck(configurationName: String) {
    if (tasks.names.contains("checkAllowedGroups")) return
    // The variant's configurations exist only once the Android plugin has run its variant API.
    val configuration = provider { configurations.getByName(configurationName) }
    tasks.register<CheckAllowedGroups>("checkAllowedGroups") {
        group = "verification"
        description = "Fails when the release runtime classpath has a group that may not ship."
        modulePath = project.path
        modules = configuration.flatMap { it.incoming.resolutionResult.rootComponent }.map { modulesBelow(it) }
    }
}
