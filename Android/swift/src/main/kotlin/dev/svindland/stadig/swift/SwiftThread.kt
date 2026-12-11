package dev.svindland.stadig.swift

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import java.util.concurrent.Executors

/**
 * The one thread every call into Swift runs on, with its arenas and the `TZ` changes that go with them. Swift's
 * objects aren't safe to share between threads, and `setenv` must never race Foundation's `getenv`, so nothing
 * touches either from anywhere else.
 *
 * A process-lifetime singleton: the thread is a daemon, so it never keeps the process alive, and nothing shuts
 * it down.
 */
object SwiftThread {
    val dispatcher: CoroutineDispatcher =
        Executors
            .newSingleThreadExecutor { task -> Thread(task, NAME).apply { isDaemon = true } }
            .asCoroutineDispatcher()

    /** For work nobody awaits: a failure in one job doesn't cancel the others. */
    val scope: CoroutineScope = CoroutineScope(SupervisorJob() + dispatcher)

    const val NAME = "stadig-swift"
}
