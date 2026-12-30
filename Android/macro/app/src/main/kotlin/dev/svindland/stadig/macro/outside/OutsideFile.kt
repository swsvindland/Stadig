package dev.svindland.stadig.macro.outside

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/** [file], whole or not at all: a new text takes the old one's place in one step, and the disk has it before that. */
internal class OutsideFile(
    private val file: File,
) : ReminderFile {
    override fun read(): String? =
        try {
            file.readText()
        } catch (_: IOException) {
            null
        }

    @Throws(IOException::class)
    override fun write(text: String) {
        val folder = checkNotNull(file.absoluteFile.parentFile)
        Files.createDirectories(folder.toPath())
        val next = File(folder, "${file.name}.new")
        next.outputStream().use {
            it.write(text.toByteArray())
            it.fd.sync()
        }
        Files.move(next.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
    }

    @Throws(IOException::class)
    override fun delete() {
        Files.deleteIfExists(file.toPath())
    }
}
