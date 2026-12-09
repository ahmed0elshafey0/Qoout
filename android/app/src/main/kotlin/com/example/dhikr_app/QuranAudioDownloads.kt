package com.example.dhikr_app

import android.app.DownloadManager
import android.content.Context
import android.net.Uri
import java.io.File
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Whole-surah downloads are owned by Android, including system progress,
 * reconnects and process death. Recording URLs are restricted to the bundled MP3Quran catalog.
 * App-specific storage needs no storage permission on supported Android versions.
 */
class QuranAudioDownloads(context: Context, messenger: BinaryMessenger) {
    private val app = context.applicationContext
    private val manager = app.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
    private val prefs = app.getSharedPreferences("quran_audio_downloads_v1", Context.MODE_PRIVATE)
    private val root = app.getExternalFilesDir("quran_audio") ?: File(app.filesDir, "quran_audio")
    private val folders = mapOf(
        118 to "mahmoud-husary/r1",
        205 to "ahmad-hudhaifi/r1",
        6 to "ahmad-hawashi/r1",
        252 to "ahmad-suwailem/r1",
        201 to "ahmad-tarabulsi/r2",
        259 to "ahmad-nufais/r1",
        5 to "ahmad-ajmi/r1",
        256 to "ahmad-shaheen/r1",
        265 to "ahmad-deeban/r1",
        7 to "ahmad-saud/r1",
        8 to "ahmad-saber/r1",
        137 to "ahmad-humaid/r1",
        203 to "ahmad-amer/r1",
        289 to "ahmad-masarawi/r1",
        9 to "ahmad-naina/r1",
        153 to "akhil-rawa/r1",
        154 to "zamri-abdullah/r1",
        10 to "akram-alaqmi/r1",
        314 to "anas-emadi/r1",
        10925 to "https://server15.mp3quran.net/a-rushdi/Almusshaf-Al-Mo-lim",
        1 to "ibrahim-akhdar/r1",
        2 to "ibrahim-jibreen/r1",
        164 to "ibrahim-jormy/r1",
        232 to "ibrahim-dosari/r2",
        204 to "ibrahim-saadan/r1",
        10911 to "ibrahim-shahri/r1",
        3 to "ibrahim-asiri/r1",
        12 to "idrees-abkar/r1",
        253 to "islam-sobhi/r1",
        11 to "husayni-azazi/r1",
        13 to "zain-ahmad/r1",
        15 to "ashri-omran/r1",
        10910 to "waleed-shamsan/r1",
        254 to "badr-turki/r1",
        217 to "bandar-baleela/r1",
        268 to "peshawa-kurdi/r1",
        17 to "tawfeeq-sayegh/r1",
        194 to "jamaluddin-zailai/r1",
        18 to "jamal-abdullah/r1",
        181 to "jamaan-osaimi/r1",
        10908 to "junaid-abdullah/r1",
        163 to "hatem-waer/r1",
        10905 to "hassan-daghriri/r1",
        299 to "hassan-saleh/r1",
        162 to "hussain-sheikh/r1",
        19 to "hamad-daghriri/r1",
        20 to "khalid-jalil/r1",
        10909 to "khalid-ziyadi/r1",
        247 to "khalid-sharekh/r1",
        218 to "khalid-shuraimi/r1",
        226 to "khalid-ghamdi/r1",
        21 to "khalid-qahtani/r1",
        159 to "khalid-mohanna/r1",
        23 to "khalid-wahaibi/r1",
        22 to "khalid-abdulkafi/r1",
        295 to "khalid-mohammadi/r1",
        24 to "khalifa-tunaiji/r1",
        25 to "dawood-hamza/r1",
        230 to "rami-duais/r1",
        261 to "rachid-belalia/r2",
        183 to "rodziah-abdulrahman/r1",
        221 to "raad-kurdi/r1",
        184 to "rogayah-sulong/r1",
        227 to "ramadan-shakoor/r1",
        28 to "zakaria-hamama/r1",
        33 to "zaki-daghistani/r1",
        185 to "sapinah-mamat/r1",
        34 to "sami-hassan/r1",
        35 to "sami-dosari/r1",
        30 to "saad-ghamdi/r1",
        257 to "saad-muqrin/r1",
        31 to "saud-shuraim/r1",
        298 to "salman-siddiq/r1",
        240 to "salman-otaibi/r1",
        32 to "sahl-yassin/r1",
        294 to "sayed-hashemi/r1",
        36 to "sayed-ramadan/r1",
        187 to "saidin-abdulrahman/r1",
        37 to "shaban-sayyad/r1",
        4 to "abubakr-shatri/r1",
        38 to "shirzad-taher/r1",
        39 to "saber-abdulhakam/r1",
        41 to "saleh-talib/r1",
        300 to "saleh-shamrani/r1",
        40 to "saleh-sahood/r1",
        306 to "saleh-quraishi/r1",
        42 to "saleh-habdan/r1",
        43 to "salah-budair/r1",
        44 to "salah-hashim/r1",
        46 to "salah-bukhatir/r1",
        246 to "salah-musalli/r1",
        160 to "adel-kalbani/r1",
        48 to "adel-rayyan/r1",
        10922 to "asim-luhaidan/r1",
        136 to "abdulelah-aoun/r1",
        49 to "abdulbari-thubaiti/r1",
        50 to "abdulbari-muhammad/r1",
        53 to "abdulbasit-abdulsamad/r3",
        10915 to "abdulbadi-ghailan/r1",
        54 to "abdulrahman-sudais/r1",
        135 to "abdulrahman-suwayid/r1",
        302 to "abdulrahman-shahat/r1",
        225 to "abdulrahman-oosi/r1",
        236 to "abdulrahman-majed/r1",
        10913 to "abdulrahman-badr/r1",
        258 to "abdulrasheed-sufi/r3",
        55 to "abdulaziz-ahmad/r1",
        282 to "abdulaziz-turki/r1",
        56 to "abdulaziz-zahrani/r1",
        263 to "abdulaziz-asiri/r1",
        188 to "abdulghani-abdullah/r1",
        316 to "abdulkareem-hazmi/r1",
        57 to "abdullah-buraimi/r1",
        58 to "abdullah-buaijan/r1",
        244 to "abdullah-khalaf/r1",
        10914 to "abdullah-qarafi/r1",
        202 to "abdullah-kandari/r1",
        318 to "abdullah-mishal/r1",
        59 to "abdullah-matrood/r1",
        243 to "abdullah-mousa/r1",
        281 to "abdullah-bukhari/r1",
        60 to "abdullah-basfar/r1",
        61 to "abdullah-khayyat/r1",
        284 to "abdullah-abdal/r1",
        62 to "abdullah-juhani/r1",
        63 to "abdullah-ghailan/r1",
        189 to "abdullah-fahmi/r1",
        267 to "abdullah-kamel/r1",
        228 to "abdulmajeed-arkani/r1",
        66 to "abdulmohsen-harthi/r1",
        69 to "abdulmohsen-obaikan/r1",
        68 to "abdulmohsen-askar/r1",
        67 to "abdulmohsen-qasim/r1",
        315 to "abdulmalik-askar/r1",
        70 to "abdulhadi-kanakeri/r1",
        71 to "abdulwadood-haneef/r1",
        72 to "abdulwali-arkani/r1",
        216 to "othman-ansari/r1",
        73 to "ali-abuhashim/r1",
        74 to "ali-hudhaifi/r1",
        76 to "ali-jaber/r1",
        77 to "ali-souissi/r1",
        10917 to "alijon-hamdan/r1",
        78 to "imad-hafez/r1",
        260 to "omar-duraiwiz/r1",
        303 to "issa-sanankoua/r1",
        293 to "fouad-khamiri/r1",
        81 to "fares-abbad/r1",
        82 to "fahad-otaibi/r1",
        83 to "fahad-kandari/r1",
        84 to "fawaz-kaabi/r1",
        307 to "faisal-hajri/r1",
        85 to "lafi-oni/r1",
        139 to "majed-zamil/r1",
        100 to "majed-anazi/r1",
        297 to "malallah-jaber/r1",
        133 to "maher-muaiqly/r3",
        149 to "maher-shakhashiro/r1",
        109 to "muhammad-ayyub/r1",
        250 to "muhammad-bukhait/r1",
        105 to "muhammad-barrak/r1",
        190 to "muhammad-hafiz/r1",
        10918 to "muhammad-zubaidi/r1",
        106 to "muhammad-tablawi/r1",
        10906 to "muhammad-faqih/r1",
        107 to "muhammad-luhaidan/r1",
        108 to "muhammad-muhaisni/r1",
        150 to "muhammad-monshed/r1",
        340 to "muhammad-burhaji/r1",
        111 to "muhammad-jibreel/r1",
        191 to "muhammad-ali/r1",
        229 to "muhammad-khalil/r1",
        192 to "muhammad-anuar/r1",
        10921 to "muhammad-dibirov/r1",
        198 to "muhammad-shareef/r1",
        241 to "muhammad-refaat/r1",
        110 to "muhammad-shah/r1",
        112 to "muhammad-minshawi/r1",
        115 to "muhammad-abdulkareem/r1",
        206 to "muhammad-khan/r1",
        165 to "mahmoud-rifai/r1",
        10923 to "mahmoud-harfoush/r1",
        277 to "mahmoud-abdulhakam/r1",
        122 to "mahmoud-banna/r2",
        283 to "mukhtar-haj/r1",
        288 to "mustafa-ismail/r2",
        126 to "mustafa-lahouni/r1",
        127 to "mustafa-azzawi/r1",
        128 to "muammar-za/r1",
        197 to "moeedh-harthi/r1",
        182 to "muftah-saltani/r3",
        245 to "mansour-salimi/r1",
        161 to "musa-bilal/r1",
        166 to "nasser-obaid/r1",
        248 to "nasser-asfour/r1",
        86 to "nasser-qatami/r1",
        251 to "nasser-majed/r1",
        87 to "nabil-rifai/r1",
        271 to "nadhir-maliki/r1",
        88 to "neama-hassan/r1",
        304 to "haroon-baqai/r1",
        292 to "hashim-abudalal/r1",
        89 to "hani-rifai/r1",
        231 to "hazza-balushi/r1",
        255 to "haitham-jadani/r1",
        273 to "haitham-dukhain/r1",
        167 to "wasel-methen/r1",
        219 to "wadee-yamani/r1",
        209 to "wishear-arbili/r1",
        90 to "waleed-dulaimi/r1",
        92 to "yasser-dosari/r1",
        94 to "yasser-faylakawi/r1",
        93 to "yasser-qurashi/r1",
        152 to "yasser-salama/r1",
        96 to "yahya-hawwa/r1",
        207 to "youssef-edghouch/r1",
        97 to "yousef-shoaey/r1",
        10904 to "yousef-aidarous/r1",
        193 to "yousef-ahmad/r1"
    )

    init {
        MethodChannel(messenger, "com.qoout/quran_audio_download").setMethodCallHandler { call, result ->
            try {
                if (call.method == "list") {
                    val items = mutableListOf<Map<String, Any?>>()
                    for (readerId in folders.keys) for (surahId in 1..114) {
                        if (!file(readerId, surahId).isFile) continue
                        val state = status(readerId, surahId)
                        if (state["state"] == "complete") items.add(state + mapOf("reader" to readerId, "surah" to surahId))
                    }
                    result.success(items)
                    return@setMethodCallHandler
                }
                val reader = call.argument<Int>("reader") ?: throw IllegalArgumentException("Missing reader")
                val surah = call.argument<Int>("surah") ?: throw IllegalArgumentException("Missing surah")
                require(folders.containsKey(reader) && surah in 1..114) { "Unknown recording" }
                when (call.method) {
                    "status" -> result.success(status(reader, surah))
                    "enqueue" -> result.success(enqueue(reader, surah,
                        call.argument<String>("title") ?: "تحميل تلاوة القرآن الكريم",
                        call.argument<String>("artist") ?: ""))
                    "delete" -> {
                        val k = key(reader, surah)
                        val id = prefs.getLong(k, -1L)
                        if (id >= 0) manager.remove(id)
                        val target = file(reader, surah)
                        check(!target.exists() || target.delete()) { "Cannot delete recording" }
                        check(prefs.edit().remove(k).remove("${k}_complete").remove("${k}_size").commit())
                        result.success(null)
                    }
                    "cancel" -> { cancel(reader, surah); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("quran_audio_download", e.message ?: "Download unavailable", null)
            }
        }
    }

    internal fun portableFiles(): Map<String, File> {
        val pattern = Regex("r([0-9]+)_([0-9]{3})\\.mp3")
        return root.listFiles().orEmpty().mapNotNull { entry ->
            val match = pattern.matchEntire(entry.name) ?: return@mapNotNull null
            val reader = match.groupValues[1].toIntOrNull() ?: return@mapNotNull null
            val surah = match.groupValues[2].toInt()
            if (!isKnownRecording(reader, surah) || !entry.name.equals(file(reader, surah).name) ||
                status(reader, surah)["state"] != "complete") return@mapNotNull null
            entry.name to entry
        }.toMap()
    }

    internal fun isKnownRecording(reader: Int, surah: Int): Boolean =
        folders.containsKey(reader) && surah in 1..114

    internal fun restoreRecording(reader: Int, surah: Int, source: File): Boolean {
        require(isKnownRecording(reader, surah) && validAudio(source))
        val target = file(reader, surah)
        if (target.exists() || status(reader, surah)["state"] in listOf("downloading", "waiting")) {
            return false
        }
        val k = key(reader, surah)
        if (!QooutContentTransfer.copyIfMissing(source, target)) return false
        check(prefs.edit().remove(k).putBoolean("${k}_complete", true)
            .putLong("${k}_size", target.length()).commit())
        return true
    }

    private fun key(reader: Int, surah: Int) = "r${reader}_s${surah}"
    private fun file(reader: Int, surah: Int) = File(root, "r${reader}_${surah.toString().padStart(3, '0')}.mp3")

    private fun validAudio(file: File): Boolean {
        if (!file.isFile || file.length() < 1024) return false
        return try {
            val bytes = ByteArray(4096)
            val count = file.inputStream().use { it.read(bytes) }
            (count >= 3 && bytes[0] == 0x49.toByte() && bytes[1] == 0x44.toByte() && bytes[2] == 0x33.toByte()) ||
                (0 until (count - 1).coerceAtLeast(0)).any { i ->
                    (bytes[i].toInt() and 0xff) == 0xff && (bytes[i + 1].toInt() and 0xe0) == 0xe0
                }
        } catch (_: Exception) { false }
    }

    private fun status(reader: Int, surah: Int): Map<String, Any?> {
        val key = key(reader, surah)
        val target = file(reader, surah)
        if (prefs.getBoolean("${key}_complete", false)) {
            val expected = prefs.getLong("${key}_size", -1L)
            if (target.length() == expected && validAudio(target)) {
                return mapOf("state" to "complete", "path" to target.absolutePath,
                    "bytes" to target.length(), "total" to target.length())
            }
            prefs.edit().remove("${key}_complete").remove("${key}_size").apply()
        }
        val id = prefs.getLong(key, -1L)
        if (id < 0) return mapOf("state" to "missing")
        manager.query(DownloadManager.Query().setFilterById(id))?.use { cursor ->
            if (!cursor.moveToFirst()) return mapOf("state" to "missing")
            val state = cursor.getInt(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
            val bytes = cursor.getLong(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR))
            val total = cursor.getLong(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES))
            val reason = cursor.getInt(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_REASON))
            if (state == DownloadManager.STATUS_SUCCESSFUL) {
                if (!validAudio(target) || (total > 0 && target.length() != total)) {
                    return mapOf("state" to "failed", "reason" to "Invalid or incomplete MP3")
                }
                prefs.edit().putBoolean("${key}_complete", true).putLong("${key}_size", target.length()).apply()
                return mapOf("state" to "complete", "path" to target.absolutePath,
                    "bytes" to target.length(), "total" to target.length())
            }
            return mapOf("state" to when (state) {
                DownloadManager.STATUS_FAILED -> "failed"
                DownloadManager.STATUS_PAUSED -> "waiting"
                else -> "downloading"
            }, "bytes" to bytes, "total" to total, "reason" to reason)
        }
        return mapOf("state" to "missing")
    }

    private fun enqueue(reader: Int, surah: Int, title: String, artist: String): Map<String, Any?> {
        val existing = status(reader, surah)
        if (existing["state"] in listOf("complete", "downloading", "waiting")) return existing
        cancel(reader, surah)
        check(root.isDirectory || root.mkdirs()) { "Audio storage unavailable" }
        val target = file(reader, surah)
        if (target.exists()) check(target.delete()) { "Cannot replace incomplete download" }
        val uri = Uri.parse("https://cdn.mp3quran.net/audio/${folders.getValue(reader)}/${surah.toString().padStart(3, '0')}.mp3")
        val request = DownloadManager.Request(uri)
            .setTitle(title).setDescription(artist).setMimeType("audio/mpeg")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            .setAllowedOverMetered(true).setAllowedOverRoaming(false)
            .setDestinationUri(Uri.fromFile(target))
        val id = manager.enqueue(request)
        // Commit before returning: a process restart must reconnect to this job.
        if (!prefs.edit().putLong(key(reader, surah), id).commit()) {
            manager.remove(id)
            target.delete()
            throw IllegalStateException("Cannot save download job")
        }
        return status(reader, surah)
    }

    private fun cancel(reader: Int, surah: Int) {
        // A completed file belongs to the offline cache, not the pending job.
        if (status(reader, surah)["state"] == "complete") return
        val key = key(reader, surah)
        val id = prefs.getLong(key, -1L)
        if (id >= 0) manager.remove(id)
        file(reader, surah).delete()
        prefs.edit().remove(key).remove("${key}_complete").remove("${key}_size").commit()
    }
}
