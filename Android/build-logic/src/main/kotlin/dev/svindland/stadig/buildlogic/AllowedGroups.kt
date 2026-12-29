package dev.svindland.stadig.buildlogic

/**
 * What may ship in an app: only Google's libraries (AndroidX and Jetpack, Compose, Play services, ML Kit,
 * Health Connect, Wear OS, Play Asset Delivery), Kotlin's and the Swift project's. The prefixes end in a
 * dot, so `androidxfoo` doesn't pass as `androidx`.
 */
private val ALLOWED_PREFIXES =
    listOf(
        "androidx.",
        "com.google.android.",
        "org.jetbrains.kotlin.",
        "org.jetbrains.kotlinx.",
    )

private val ALLOWED_GROUPS =
    setOf(
        "com.google.mlkit",
        "org.jetbrains.kotlin",
        "org.jetbrains.kotlinx",
        "org.swift.swiftjava",
    )

/**
 * Groups that only those libraries bring in. Each is named with who brings it; the list grows only when
 * a failing check shows a group that one of them needs.
 */
private val TRANSITIVE_GROUPS =
    setOf(
        // Annotations Kotlin's standard library and Compose depend on.
        "org.jetbrains",
        // Nullness annotations that AndroidX and Guava depend on.
        "org.jspecify",
        // Guava's empty ListenableFuture artifact, which androidx.concurrent brings in (and Play services and ML Kit, Guava).
        "com.google.guava",
    )

/**
 * What a watch's app may not have though a phone's may: a watch has no Health Connect. A module both share would bring it along without a word,
 * and its service with it.
 */
fun phonesAlone(
    modulePath: String,
    groups: Collection<String>,
): List<String> =
    if (modulePath.endsWith(":wear")) {
        groups.filter { it.startsWith("androidx.health.connect") }.distinct().sorted()
    } else {
        emptyList()
    }

/** The groups among [groups] that may not ship, sorted and without repeats. */
fun disallowed(groups: Collection<String>): List<String> =
    groups
        .filterNot { group ->
            group in ALLOWED_GROUPS || group in TRANSITIVE_GROUPS || ALLOWED_PREFIXES.any { group.startsWith(it) }
        }.distinct()
        .sorted()
