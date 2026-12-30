package dev.svindland.stadig.widgets

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/**
 * What a widget says, written down by the app, so that the widget is drawn from it with the app closed and none of its Swift loaded. It's in
 * [file] whole or not at all: a new one takes the old one's place in one step.
 */
class WidgetFile(
    private val file: File,
) {
    /** Null when there's nothing, or it can't be read. */
    @Synchronized
    fun read(): String? =
        try {
            file.readText()
        } catch (_: IOException) {
            null
        }

    /** Writes [text], unless that's what it has. */
    @Synchronized
    @Throws(IOException::class)
    fun write(text: String) {
        if (read() == text) return
        val folder = checkNotNull(file.absoluteFile.parentFile)
        Files.createDirectories(folder.toPath())
        val next = File(folder, "${file.name}.new")
        next.outputStream().use {
            it.write(text.toByteArray())
            it.fd.sync()
        }
        Files.move(next.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
    }
}
