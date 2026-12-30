package dev.svindland.stadig.macro.outside

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/** [file], whole or not at all: a new text takes the old one's place in one step, and the disk has it before that. */
internal class OutsideFile(
    private val file: File,
) : ReminderFile {
    /** The next text while it's being written. */
    private val next get() = File("$file.new")

    override fun read(): String? =
        try {
            file.readText()
        } catch (_: IOException) {
            null
        }

    @Throws(IOException::class)
    override fun write(text: String) {
        Files.createDirectories(checkNotNull(file.absoluteFile.parentFile).toPath())
        next.outputStream().use {
            it.write(text.toByteArray())
            it.fd.sync()
        }
        Files.move(next.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
    }

    /** With what a process that ended as it wrote has left. */
    @Throws(IOException::class)
    override fun delete() {
        Files.deleteIfExists(file.toPath())
        Files.deleteIfExists(next.toPath())
    }
}
