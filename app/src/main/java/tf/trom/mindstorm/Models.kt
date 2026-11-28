package tf.trom.mindstorm

import android.content.Context
import java.io.File
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.zip.ZipInputStream

/**
 * Modele offline de recunoaștere vocală (Vosk, Apache-2.0), descărcate la cerere: nu vin în APK.
 * Pentru limbile fără model aici (sau dacă adresa se schimbă) se poate importa orice arhivă .zip de model
 * din setări; iar „Recunoscătorul sistemului" și notele tastate merg în toate cele 27 de limbi.
 */
object Models {
    data class Entry(val lang: String, val id: String, val mb: Int) {
        val url: String get() = "https://alphacephei.com/vosk/models/$id.zip"
    }

    val catalog = listOf(
        Entry("ro", "vosk-model-small-ro-0.22", 48),
        Entry("en", "vosk-model-small-en-us-0.15", 40),
        Entry("fr", "vosk-model-small-fr-0.22", 41),
        Entry("it", "vosk-model-small-it-0.22", 48),
        Entry("es", "vosk-model-small-es-0.42", 39),
        Entry("pt", "vosk-model-small-pt-0.3", 31),
        Entry("de", "vosk-model-small-de-0.15", 45),
        Entry("ru", "vosk-model-small-ru-0.22", 45),
        Entry("uk", "vosk-model-small-uk-v3-small", 133),
        Entry("tr", "vosk-model-small-tr-0.3", 35),
        Entry("cs", "vosk-model-small-cs-0.4-rhasspy", 44),
        Entry("pl", "vosk-model-small-pl-0.22", 50),
    )

    fun entry(lang: String): Entry? = catalog.firstOrNull { it.lang == lang }

    private fun root(ctx: Context) = File(ctx.filesDir, "models")

    private fun isModel(d: File) = d.isDirectory && (File(d, "conf/model.conf").exists() || File(d, "am").isDirectory)

    fun installed(ctx: Context, lang: String): File? {
        val custom = File(root(ctx), "$lang-custom")
        if (isModel(custom)) return custom
        val e = entry(lang) ?: return null
        val d = File(root(ctx), e.id)
        return if (isModel(d)) d else null
    }

    /** Blocant: de apelat dintr-un fir de fundal. [progress] primește 0..100. */
    fun download(ctx: Context, e: Entry, progress: (Int) -> Unit) {
        val tmp = File(ctx.cacheDir, "${e.id}.zip.part")
        try {
            var url = URL(e.url)
            var conn: HttpURLConnection
            var hops = 0
            while (true) {
                conn = url.openConnection() as HttpURLConnection
                conn.connectTimeout = 15_000
                conn.readTimeout = 30_000
                conn.instanceFollowRedirects = false
                val code = conn.responseCode
                if (code in 300..399 && hops++ < 5) {
                    val next = conn.getHeaderField("Location") ?: throw IllegalStateException("redirect")
                    url = URL(url, next)
                    require(url.protocol == "https") { "redirect to non-https" }
                    conn.disconnect()
                    continue
                }
                if (code != 200) throw IllegalStateException("HTTP $code")
                break
            }
            val total = conn.contentLengthLong
            conn.inputStream.use { input ->
                tmp.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    var done = 0L
                    var last = -1
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        done += n
                        if (total > 0) {
                            val p = (done * 100 / total).toInt()
                            if (p != last) {
                                last = p
                                progress(p)
                            }
                        }
                    }
                }
            }
            progress(100)
            tmp.inputStream().use { unzip(it, root(ctx)) }
            if (installed(ctx, e.lang) == null) {
                File(root(ctx), e.id).deleteRecursively()
                throw IllegalStateException("not a model")
            }
        } finally {
            tmp.delete()
        }
    }

    /** Importă o arhivă .zip de model; o instalează ca model propriu al limbii [lang]. */
    fun importZip(ctx: Context, lang: String, input: InputStream) {
        val tmp = File(root(ctx), ".import-$lang")
        tmp.deleteRecursively()
        try {
            unzip(input, tmp)
            val found = findModel(tmp, 0) ?: throw IllegalStateException("not a model")
            val dest = File(root(ctx), "$lang-custom")
            dest.deleteRecursively()
            root(ctx).mkdirs()
            if (!found.renameTo(dest)) throw IllegalStateException("move failed")
        } finally {
            tmp.deleteRecursively()
        }
    }

    private fun findModel(d: File, depth: Int): File? {
        if (isModel(d)) return d
        if (depth >= 3) return null
        return (d.listFiles() ?: emptyArray()).filter { it.isDirectory }.firstNotNullOfOrNull { findModel(it, depth + 1) }
    }

    private const val MAX_BYTES = 900L * 1024 * 1024

    /** Dezarhivare sigură: fără ieșiri din folderul țintă (zip-slip) și cu limită de dimensiune. */
    private fun unzip(input: InputStream, dest: File) {
        dest.mkdirs()
        val base = dest.canonicalFile
        var total = 0L
        ZipInputStream(input).use { z ->
            while (true) {
                val e = z.nextEntry ?: break
                val target = File(base, e.name).canonicalFile
                require(target.path == base.path || target.path.startsWith(base.path + File.separator)) { "bad zip entry" }
                if (e.isDirectory) {
                    target.mkdirs()
                    continue
                }
                target.parentFile?.mkdirs()
                target.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val n = z.read(buf)
                        if (n < 0) break
                        total += n
                        require(total <= MAX_BYTES) { "archive too large" }
                        out.write(buf, 0, n)
                    }
                }
            }
        }
    }
}
