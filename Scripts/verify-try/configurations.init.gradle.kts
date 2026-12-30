import org.gradle.api.attributes.Usage

// For Scripts/verify-try/configurations.sh. `-PverifyList` prints every configuration that can be resolved, with what it's asked to resolve, so
// that two that would ask the same are tried once. `verifyConfiguration -PverifyName=<name>` resolves one, its descriptions and no file.
// Not "name": a task has one of its own.
val wanted = gradle.startParameter.projectProperties["verifyName"]

gradle.projectsEvaluated {
    if (rootProject.name != "stadig-android" || "verifyList" !in gradle.startParameter.projectProperties) return@projectsEvaluated
    for (project in rootProject.allprojects) {
        for (configuration in project.configurations.filter { it.isCanBeResolved }) {
            val asks =
                configuration.allDependencies.map { "${it.group}:${it.name}:${it.version}" } +
                    configuration.allDependencyConstraints.map { "${it.group}:${it.name}:${it.version}!" }
            if (asks.isEmpty()) continue
            val usage = configuration.attributes.getAttribute(Usage.USAGE_ATTRIBUTE)?.name
            println("VERIFY ${project.path} ${configuration.name} ${(asks.sorted() + usage).hashCode()}")
        }
    }
}

allprojects {
    tasks.register("verifyConfiguration") {
        // The descriptions alone say nothing: Gradle keeps what it finds against them until something asks for files. So this asks for none of them.
        val files = configurations.getByName(checkNotNull(wanted)).incoming.artifactView { componentFilter { false } }.files
        doLast { println("RESOLVED with ${files.files.size} files") }
    }
}
