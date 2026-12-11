package dev.svindland.stadig.swift

import android.util.Log
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineExceptionHandler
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

    /**
     * For work nobody awaits: a failure in one job doesn't cancel the others. Nothing awaits these jobs, so a throw
     * (a failed setenv, a Swift error, a library that didn't load) would reach the uncaught handler and end the
     * app: the handler logs it instead.
     */
    val scope: CoroutineScope =
        CoroutineScope(
            SupervisorJob() + dispatcher +
                CoroutineExceptionHandler { _, failure -> Log.e(NAME, "A job on the Swift thread failed", failure) },
        )

    const val NAME = "stadig-swift"
}
