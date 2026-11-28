package tf.trom.mindstorm.core

import java.text.Normalizer
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID

object Util {
    private val marks = Regex("\\p{Mn}+")
    private val nonAlnum = Regex("[^a-z0-9]+")
    private val nonWord = Regex("[^\\p{L}\\p{N}]")

    fun newId(): String = UUID.randomUUID().toString().replace("-", "").take(12)

    /** Fără diacritice, litere mici — pentru comparații. */
    fun fold(s: String): String =
        Normalizer.normalize(s, Normalizer.Form.NFD).replace(marks, "").lowercase(Locale.ROOT)

    /** Un cuvânt „curat" pentru potrivirea comenzilor: fără diacritice și fără punctuație. */
    fun foldWord(s: String): String = fold(s).replace(nonWord, "")

    fun slug(s: String): String {
        val r = fold(s).replace(nonAlnum, "-").trim('-').take(48).trim('-')
        return r.ifEmpty { "session" }
    }

    /** 75 000 ms -> "01:15"; peste o oră "1:02:03". */
    fun clock(ms: Long): String {
        val t = (ms.coerceAtLeast(0)) / 1000
        val h = t / 3600
        val m = (t % 3600) / 60
        val s = t % 60
        return if (h > 0) String.format(Locale.ROOT, "%d:%02d:%02d", h, m, s)
        else String.format(Locale.ROOT, "%02d:%02d", m, s)
    }

    fun isoDate(ms: Long): String = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date(ms))

    fun isoDateTime(ms: Long): String = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssXXX", Locale.ROOT).format(Date(ms))

    fun cleanName(s: String): String = s.trim().replace(Regex("\\s+"), " ").take(80)

    /** Împarte „Ana, Bogdan; Cezar" în nume curate, fără duplicate. */
    fun splitNames(s: String): List<String> =
        s.split(',', ';', '\n').map { cleanName(it) }.filter { it.isNotEmpty() }.distinctBy { fold(it) }
}
