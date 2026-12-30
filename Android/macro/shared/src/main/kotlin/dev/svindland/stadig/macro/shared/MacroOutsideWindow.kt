package dev.svindland.stadig.macro.shared

/** What the app shows outside its window. It's told while the app is open, and keeps what it needs to go on by itself once it isn't. */
interface MacroOutsideWindow {
    /** What there is from now on, in place of what it was told before. */
    suspend fun take(outside: MacroOutside)

    /** The records are gone, or others have taken their place: so is all that was kept of them. */
    suspend fun forget()
}
