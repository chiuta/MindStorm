package tf.trom.mindstorm

import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import tf.trom.mindstorm.core.Session

/** Redă din înregistrare locul unde s-a spus o notă, ca să poți verifica ce a înțeles Whisper. */
object NotePlayer {
    /** Unde se află o notă în audio: fișierul și momentul din interiorul lui (ms). */
    class Spot(val file: File, val fromMs: Long)

    private const val PREROLL = 1500L
    private const val SPAN = 15000L
    private const val BYTES_PER_MS = 32L // 16 kHz, 16 biți, mono

    private fun durMs(f: File) = ((f.length() - 44).coerceAtLeast(0)) / BYTES_PER_MS

    /** `audio-<ts>-<decalaj>.wav` poartă decalajul; fișierele vechi (fără el) se așază unul după altul. */
    private fun starts(dir: File, names: List<String>): List<Pair<File, Long>> {
        var acc = 0L
        return names.map { n ->
            val f = File(dir, n)
            val off = Regex("""-(\d+)\.wav$""").find(n)?.groupValues?.get(1)?.toLongOrNull()
            val start = off ?: acc
            acc = start + durMs(f)
            f to start
        }.filter { it.first.exists() }
    }

    fun spot(s: Session, atMs: Long): Spot? {
        val dir = Repo.audioDir(s.id)
        val list = starts(dir, s.audioFiles)
        for ((f, start) in list) {
            val len = durMs(f)
            if (atMs >= start - 500 && atMs <= start + len + 500) return Spot(f, (atMs - start - PREROLL).coerceIn(0, maxOf(0, len - 1)))
        }
        return null
    }

    fun available(s: Session): Boolean = s.audioFiles.isNotEmpty() && starts(Repo.audioDir(s.id), s.audioFiles).isNotEmpty()

    var playing by mutableStateOf<String?>(null)
        private set

    /** Viteza de redare (0,75× / 1× / 1,5×), valabilă pentru următoarele redări și pentru cea în curs. */
    var speed by mutableStateOf(1f)
        private set

    fun cycleSpeed() {
        speed = when (speed) { 1f -> 1.5f; 1.5f -> 0.75f; else -> 1f }
        runCatching { mp?.let { if (it.isPlaying) it.playbackParams = it.playbackParams.setSpeed(speed) } }
    }

    val speedLabel: String get() = when (speed) { 1.5f -> "1.5×"; 0.75f -> "0.75×"; else -> "1×" }
    private var mp: MediaPlayer? = null
    private val h = Handler(Looper.getMainLooper())
    private var stopper: Runnable? = null

    fun stop() {
        stopper?.let { h.removeCallbacks(it) }
        stopper = null
        runCatching { mp?.stop() }
        runCatching { mp?.release() }
        mp = null
        playing = null
    }

    fun toggle(noteId: String, sp: Spot) {
        if (playing == noteId) { stop(); return }
        stop()
        runCatching {
            val p = MediaPlayer()
            p.setDataSource(sp.file.path)
            p.setOnCompletionListener { stop() }
            p.prepare()
            p.seekTo(sp.fromMs.toInt())
            p.start()
            if (speed != 1f) runCatching { p.playbackParams = p.playbackParams.setSpeed(speed) }
            mp = p
            playing = noteId
            val r = Runnable { stop() }
            stopper = r
            h.postDelayed(r, SPAN + PREROLL)
        }.onFailure { stop() }
    }
}
