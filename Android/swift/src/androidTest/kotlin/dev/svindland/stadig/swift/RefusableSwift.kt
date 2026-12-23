package dev.svindland.stadig.swift

import java.util.concurrent.atomic.AtomicInteger

/**
 * Stadig Lift's core, except that it can refuse the next few zones it is told about: what real Swift won't do on cue. Every test
 * here starts with it, since the first core a process is given is the one it keeps.
 */
internal object RefusableSwift : SwiftCore {
    val refusals = AtomicInteger(0)

    override fun systemZoneChanged(): String {
        check(refusals.getAndUpdate { maxOf(0, it - 1) } == 0) { "Refused, as the test asked" }
        return LiftSwift.systemZoneChanged()
    }

    override fun problem(failure: Exception): BridgeProblem? = LiftSwift.problem(failure)
}
