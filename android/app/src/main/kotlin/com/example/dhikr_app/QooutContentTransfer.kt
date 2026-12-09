package com.example.dhikr_app

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

/** Portable downloads only. Archive names never become unchecked device paths. */
internal class QooutContentTransfer(
    private val app: Context,
    private val recordings: QuranAudioDownloads,
    arguments: Map<String, Any?>,
) {
    private val support = app.filesDir
    private val fontPackHash = arguments["fontPackHash"] as String
    private val fontHashes = (arguments["fonts"] as List<*>).map { it as String }
    private val scienceName = arguments["scienceName"] as String
    private val scienceSize = (arguments["scienceSize"] as Number).toLong()
    private val scienceHash = arguments["scienceHash"] as String
    private val tafsirVersions = (arguments["tafsir"] as Map<*, *>).entries.associate {
        it.key as String to it.value as String
    }
    private val verseCounts = (arguments["verseCounts"] as List<*>).map { (it as Number).toInt() }
    private val soundPaths = QooutLocalAudio.portablePaths()
    private val tafsirFiles = tafsirVersions.entries.associate { (id, version) -> "$id-$version.sqlite" to version }

    private data class Item(val name: String, val file: File)

    private fun fontName(page: Int) = "QCF4${page.toString().padStart(3, '0')}_X-Regular.woff"

    private fun activeFonts(): File {
        val root = File(support, "quran_fonts")
        val slot = File(root, "active").takeIf { it.isFile }?.readText()
        return File(root, if (slot == "a" || slot == "b") slot else "qcf4")
    }

    private fun sources(): List<Item> = buildList {
        val active = activeFonts()
        val fonts = (1..604).map { File(active, fontName(it)) }
        if (fonts.all { it.isFile && it.length() in 1L..MAX_FONT }) {
            fonts.forEach { add(Item("mushaf/${it.name}", it)) }
        }
        for (relative in soundPaths) {
            QooutLocalAudio.savedFile(app, relative)?.let { add(Item("sounds/$relative", it)) }
        }
        for ((name, file) in recordings.portableFiles()) {
            add(Item("recitations/$name", file))
            val (reader, surah) = recording(name)
            val timing = File(support, "quran_timings_v2/${reader}_$surah.json")
            if (timing.isFile && timing.length() in 1L..MAX_TIMING) {
                add(Item("recitations/${timing.name}", timing))
            }
        }
        for (surah in 1..114) {
            val folder = File(support, "mukhtasar/sura_$surah")
            val file = File(folder, "full_surah.mp3")
            val receipt = File(folder, "full_surah_complete.json")
            if (file.isFile && receipt.isFile && runCatching {
                    val info = JSONObject(receipt.readText())
                    info.getInt("format") == 1 && info.getInt("surah") == surah &&
                        info.getLong("bytes") == file.length() && file.length() >= 4096L
                }.getOrDefault(false)) add(Item("recitations/mukhtasar_$surah.mp3", file))
        }
        for (name in tafsirFiles.keys) {
            val file = File(support, "tafsir/$name")
            if (file.isFile && file.length() > 0) add(Item("tafsir/$name", file))
        }
        val sciences = File(support, scienceName)
        if (sciences.isFile && sciences.length() == scienceSize) add(Item("sciences/$scienceName", sciences))
    }

    fun inventory(): Map<String, Long> = sources().groupBy { it.name.substringBefore('/') }
        .mapValues { (_, items) -> items.sumOf { it.file.length() } }

    fun export(categories: Set<String>, folder: File): File {
        require(categories.isNotEmpty() && categories.all { it in CATEGORIES })
        val entries = sources().filter { it.name.substringBefore('/') in categories }
        require(entries.isNotEmpty() && entries.size <= MAX_ITEMS && entries.sumOf { it.file.length() } <= MAX_TOTAL) {
            "No completed downloads selected, or the selection is too large."
        }
        val target = File(folder, "Qoout-data.zip")
        var written = 0L
        ZipOutputStream(target.outputStream().buffered()).use { zip ->
            zip.setLevel(0)
            zip.putNextEntry(ZipEntry(HEADER))
            zip.write(JSONObject().put("format", 1).toString().toByteArray(Charsets.UTF_8))
            zip.closeEntry()
            val index = JSONArray()
            for ((name, source) in entries) {
                val size = source.length()
                require(size in 1L..limit(name))
                val entry = ZipEntry(name).apply { time = 0L }
                zip.putNextEntry(entry)
                val digest = MessageDigest.getInstance("SHA-256")
                val bytes = source.inputStream().use { copyBounded(it, zip, size, digest) }
                check(bytes == size)
                zip.closeEntry()
                written += bytes
                require(written <= MAX_TOTAL)
                index.put(JSONObject().put("path", name).put("size", bytes).put("sha256", digest.hex()))
            }
            zip.putNextEntry(ZipEntry(INDEX))
            zip.write(index.toString().toByteArray(Charsets.UTF_8))
            zip.closeEntry()
        }
        return target
    }

    fun restore(uri: Uri): Map<String, Int> {
        val stage = createFolder(File(app.cacheDir, "qoout_transfer"))
        try {
            val items = readArchive(uri, stage)
            validate(items)
            var imported = 0
            var skipped = 0
            val fonts = items.filterKeys { it.startsWith("mushaf/") }
            val mushafInstalled = fonts.isNotEmpty() && restoreFonts(fonts)
            if (fonts.isNotEmpty()) {
                if (mushafInstalled) imported++ else skipped++
            }
            for ((name, source) in items) {
                val relative = name.substringAfter('/')
                val added = when (name.substringBefore('/')) {
                    "mushaf" -> continue
                    "sounds" -> copyIfMissing(source, File(support, "qoout_audio/v1/$relative"))
                    "sciences" -> copyIfMissing(source, File(support, scienceName))
                    "tafsir" -> copyIfMissing(source, File(support, "tafsir/$relative"))
                    "recitations" -> when {
                        relative.endsWith(".json") ->
                            copyIfMissing(source, File(support, "quran_timings_v2/$relative"))
                        relative.startsWith("mukhtasar_") -> restoreMukhtasar(relative, source)
                        else -> {
                            val (reader, surah) = recording(relative)
                            recordings.restoreRecording(reader, surah, source)
                        }
                    }
                    else -> error("Unsupported category")
                }
                if (added) imported++ else skipped++
            }
            return mapOf("imported" to imported, "skipped" to skipped, "mushaf" to if (mushafInstalled) 1 else 0)
        } finally {
            stage.deleteRecursively()
        }
    }

    private fun readArchive(uri: Uri, stage: File): Map<String, File> {
        val source = requireNotNull(app.contentResolver.openInputStream(uri))
        return ZipInputStream(source.buffered()).use { zip ->
            require(zip.nextEntry?.name == HEADER)
            require(JSONObject(readText(zip, 1024)).getInt("format") == 1)
            val files = linkedMapOf<String, File>()
            val hashes = mutableMapOf<String, String>()
            var total = 0L
            while (true) {
                val entry = requireNotNull(zip.nextEntry) { "Incomplete transfer archive" }
                val name = entry.name
                require(!entry.isDirectory)
                if (name == INDEX) {
                    val index = JSONArray(readText(zip, MAX_INDEX))
                    require(files.isNotEmpty() && index.length() == files.size)
                    val seen = mutableSetOf<String>()
                    for (i in 0 until index.length()) {
                        val row = index.getJSONObject(i)
                        val member = row.getString("path")
                        require(seen.add(member) && files.getValue(member).length() == row.getLong("size") &&
                            hashes.getValue(member) == row.getString("sha256"))
                    }
                    require(zip.nextEntry == null) { "Unexpected transfer entry" }
                    break
                }
                require(name !in files && files.size < MAX_ITEMS)
                val file = File(stage, files.size.toString())
                val digest = MessageDigest.getInstance("SHA-256")
                val bytes = file.outputStream().use { copyBounded(zip, it, minOf(limit(name), MAX_TOTAL - total), digest) }
                require(bytes > 0)
                total += bytes
                files[name] = file
                hashes[name] = digest.hex()
            }
            files
        }
    }

    private fun limit(name: String): Long {
        val relative = name.substringAfter('/')
        return when (name.substringBefore('/')) {
            "mushaf" -> if (FONT.matches(relative)) MAX_FONT else 0
            "sounds" -> if (relative in soundPaths) MAX_SOUND else 0
            "sciences" -> if (relative == scienceName) scienceSize else 0
            "tafsir" -> if (relative in tafsirFiles) 256L * MB else 0
            "recitations" -> when {
                MUKHTASAR.matches(relative) || RECORDING.matches(relative) -> 256L * MB
                TIMING.matches(relative) -> MAX_TIMING
                else -> 0
            }
            else -> 0
        }.also { require(it > 0) { "Unsupported transfer entry" } }
    }

    private fun validate(items: Map<String, File>) {
        val fonts = items.filterKeys { it.startsWith("mushaf/") }
        if (fonts.isNotEmpty()) {
            require(fonts.size == 604 && fontHashes.size == 604)
            for (page in 1..604) {
                require(hash(fonts.getValue("mushaf/${fontName(page)}")) == fontHashes[page - 1])
            }
        }
        for ((name, file) in items) {
            val relative = name.substringAfter('/')
            when (name.substringBefore('/')) {
                "sciences" -> require(file.length() == scienceSize && hash(file) == scienceHash)
                "sounds" -> require(looksLikeMp3(file))
                "tafsir" -> validateTafsir(file, tafsirFiles.getValue(relative))
                "recitations" -> when {
                    TIMING.matches(relative) -> {
                        val values = TIMING.matchEntire(relative)!!.groupValues
                        val reader = values[1].toInt()
                        val surah = values[2].toInt()
                        require(recordings.isKnownRecording(reader, surah) &&
                            "recitations/r${reader}_${surah.toString().padStart(3, '0')}.mp3" in items)
                        validateTiming(file, surah)
                    }
                    MUKHTASAR.matches(relative) -> {
                        require(mukhtasarSurah(relative) in 1..114 && file.length() >= 4096 && looksLikeMp3(file))
                    }
                    else -> {
                        val (reader, surah) = recording(relative)
                        require(recordings.isKnownRecording(reader, surah) && file.length() >= 1024 && looksLikeMp3(file))
                    }
                }
            }
        }
    }

    private fun restoreFonts(fonts: Map<String, File>): Boolean {
        val active = activeFonts()
        if ((1..604).all { page ->
                val file = File(active, fontName(page))
                file.isFile && file.length() <= MAX_FONT && hash(file) == fontHashes[page - 1]
            }) return false
        val root = File(support, "quran_fonts")
        val slot = if (active.name == "a") "b" else "a"
        val next = File(root, slot)
        val staged = createFolder(root)
        try {
            for ((name, file) in fonts) file.copyTo(File(staged, name.substringAfter('/')))
            require(fontPackHash.matches(Regex("[0-9a-f]{64}")))
            File(staged, "ready-$fontPackHash").writeText(fontPackHash)
            check(!next.exists() || next.deleteRecursively())
            check(staged.renameTo(next))
            val pointer = File.createTempFile("active-", ".part", root)
            try {
                pointer.writeText(slot)
                check(pointer.renameTo(File(root, "active")))
            } finally { pointer.delete() }
        } finally { staged.deleteRecursively() }
        return true
    }

    private fun restoreMukhtasar(name: String, source: File): Boolean {
        val surah = mukhtasarSurah(name)
        val folder = File(support, "mukhtasar/sura_$surah")
        val audio = File(folder, "full_surah.mp3")
        val receipt = File(folder, "full_surah_complete.json")
        if (!copyIfMissing(source, audio)) return false
        val temporary = File.createTempFile("receipt-", ".part", folder)
        try {
            temporary.writeText(JSONObject().put("format", 1).put("surah", surah)
                .put("bytes", source.length()).toString())
            check(temporary.renameTo(receipt))
            return true
        } catch (error: Exception) {
            audio.delete()
            throw error
        } finally { temporary.delete() }
    }

    private fun validateTiming(file: File, surah: Int) {
        val chapters = JSONObject(file.readText()).getJSONObject("surahs")
        require(chapters.length() == 1)
        val rows = chapters.getJSONArray(surah.toString())
        require(rows.length() == verseCounts[surah - 1])
        var previous = 0L
        for (i in 0 until rows.length()) {
            val pair = rows.getJSONArray(i)
            require(pair.length() == 2)
            val start = pair.getLong(0)
            val end = pair.getLong(1)
            require(start >= previous && end > start && end < 86_400_000)
            previous = end
        }
    }

    private fun validateTafsir(file: File, version: String) {
        SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            db.rawQuery("SELECT name, type FROM sqlite_master WHERE name IN ('entries','passages','chapters','metadata')", null).use {
                require(it.count == 4)
                while (it.moveToNext()) require(it.getString(1) == "table")
            }
            db.rawQuery("PRAGMA quick_check(1)", null).use {
                require(it.moveToFirst() && it.getString(0) == "ok")
            }
            db.rawQuery("SELECT value FROM metadata WHERE key='complete'", null).use {
                require(it.count == 1 && it.moveToFirst() && it.getString(0) == version)
            }
            db.rawQuery("SELECT verse_id, e.surah, e.ayah FROM entries e JOIN passages p ON p.id=e.passage WHERE length(p.text)>0 ORDER BY verse_id", null).use { rows ->
                var id = 0
                for ((index, count) in verseCounts.withIndex()) for (ayah in 1..count) {
                    require(rows.moveToNext() && rows.getInt(0) == ++id &&
                        rows.getInt(1) == index + 1 && rows.getInt(2) == ayah)
                }
                require(!rows.moveToNext())
            }
        }
    }

    private fun recording(name: String): Pair<Int, Int> {
        val match = requireNotNull(RECORDING.matchEntire(name))
        val reader = match.groupValues[1].toInt()
        val surah = match.groupValues[2].toInt()
        require(name == "r${reader}_${surah.toString().padStart(3, '0')}.mp3")
        return reader to surah
    }
    private fun mukhtasarSurah(name: String) = MUKHTASAR.matchEntire(name)!!.groupValues[1].toInt()

    companion object {
        private const val MB = 1_048_576L
        private const val MAX_TOTAL = 3_000L * MB
        private const val MAX_FONT = MB
        private const val MAX_SOUND = 32L * MB
        private const val MAX_TIMING = 256L * 1024
        private const val MAX_INDEX = 2L * MB
        private const val MAX_ITEMS = 10_000
        private const val HEADER = "qoout-transfer.json"
        private const val INDEX = "checksums.json"
        private val FONT = Regex("QCF4[0-9]{3}_X-Regular\\.woff")
        private val RECORDING = Regex("r([1-9][0-9]{0,5})_([0-9]{3})\\.mp3")
        private val TIMING = Regex("([1-9][0-9]{0,5})_([1-9][0-9]{0,2})\\.json")
        private val MUKHTASAR = Regex("mukhtasar_([1-9][0-9]{0,2})\\.mp3")
        private val CATEGORIES = setOf("mushaf", "sounds", "recitations", "tafsir", "sciences")

        fun createFolder(parent: File): File {
            check(parent.isDirectory || parent.mkdirs())
            val unique = File.createTempFile("transfer-", ".tmp", parent)
            check(unique.delete() && unique.mkdir())
            return unique
        }

        fun copyIfMissing(source: File, target: File): Boolean {
            if (target.exists()) return false
            val directory = requireNotNull(target.parentFile)
            check(directory.isDirectory || directory.mkdirs())
            val temp = File.createTempFile("transfer-", ".part", directory)
            try {
                source.copyTo(temp, overwrite = true)
                if (target.exists()) return false
                check(temp.renameTo(target))
                return true
            } finally { temp.delete() }
        }

        private fun looksLikeMp3(file: File): Boolean = file.inputStream().use { input ->
            val head = ByteArray(4096)
            val size = input.read(head)
            (size >= 3 && head[0] == 73.toByte() && head[1] == 68.toByte() && head[2] == 51.toByte()) ||
                (0 until (size - 1).coerceAtLeast(0)).any {
                    (head[it].toInt() and 255) == 255 && (head[it + 1].toInt() and 224) == 224
                }
        }

        private fun MessageDigest.hex(): String =
            digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }

        private fun hash(file: File): String {
            val digest = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(64 * 1024)
            file.inputStream().use {
                while (true) {
                    val count = it.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            return digest.hex()
        }

        private fun copyBounded(input: InputStream, output: OutputStream, limit: Long, digest: MessageDigest? = null): Long {
            val buffer = ByteArray(64 * 1024)
            var total = 0L
            while (true) {
                val count = input.read(buffer)
                if (count < 0) return total
                total += count
                require(total <= limit) { "Transfer exceeds supported size" }
                digest?.update(buffer, 0, count)
                output.write(buffer, 0, count)
            }
        }

        private fun readText(input: InputStream, limit: Long): String {
            val buffer = java.io.ByteArrayOutputStream()
            copyBounded(input, buffer, limit)
            return buffer.toString("UTF-8")
        }
    }
}
