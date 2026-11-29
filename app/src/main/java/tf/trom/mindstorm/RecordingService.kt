package tf.trom.mindstorm

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import androidx.core.content.ContextCompat
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import tf.trom.mindstorm.core.Recog
import tf.trom.mindstorm.core.Utterances
import tf.trom.mindstorm.core.WavReader
import tf.trom.mindstorm.core.WavWriter
import java.io.File

/**
 * Înregistrare în prim-plan (merge cu ecranul stins). Trei motoare:
 *  - "vosk": microfon -> Vosk offline, text în direct; audio-ul se păstrează doar dacă ai cerut;
 *  - "system": recunoscătorul vocal al telefonului (ideal pe dispozitiv), fără audio salvat;
 *  - "record": doar înregistrează (WAV), transcrierea se face mai târziu, tot offline;
 *  - „wlive" (automat, pentru limbile fără model Vosk): Whisper în direct, un enunț după fiecare pauză.
 */
class RecordingService : Service() {
    @Volatile private var running = false
    private var worker: Thread? = null
    private var system: SystemStt? = null
    private val main = Handler(Looper.getMainLooper())
    private var sessionId = ""
    private var baseMs = 0L
    private var t0 = 0L
    private var refineOn = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Repo.init(this)
        when (intent?.action) {
            ACTION_START -> begin(intent.getStringExtra(EXTRA_SESSION).orEmpty())
            ACTION_STOP -> finish()
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun begin(id: String) {
        // startForeground trebuie apelat repede după startForegroundService, chiar dacă renunțăm apoi.
        try {
            startForeground(NOTIF_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } catch (e: Exception) {
            // Android 14+: tipul „microphone" cere RECORD_AUDIO deja acordat, altfel aruncă SecurityException.
            Rec.update { RecUi(error = "err_no_perm") }
            stopSelf()
            return
        }
        val session = Repo.load(id)
        if (running || session == null) {
            if (!running) stopSelf()
            return
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            fail("err_no_perm")
            return
        }
        var engine = Repo.prefs.engine
        if (engine == "vosk" && Models.installed(this, session.lang) == null) {
            // Fără model Vosk pentru limba ședinței: Whisper în direct (transcriere la fiecare pauză) dacă e instalat,
            // altfel recunoscătorul telefonului; dacă limba are model Vosk de descărcat, rămâne eroarea „instalează modelul".
            val whisperOk = WhisperLib.available() && Models.whisperLive(this) != null && Recog.whisperCode(session.lang) != null
            engine = when {
                whisperOk -> "wlive"
                Models.entry(session.lang) == null -> "system"
                else -> "vosk"
            }
        }
        val model: File? = if (engine == "vosk") Models.installed(this, session.lang) else null
        if (engine == "vosk" && model == null) {
            fail("err_no_model")
            return
        }
        sessionId = id
        baseMs = session.recordedMs
        // Trecere de calitate maximă după înregistrare: doar cu motor în direct, Whisper instalat și limbă cunoscută de Whisper.
        refineOn = Repo.prefs.refine && (engine == "vosk" || engine == "wlive") && WhisperLib.available() &&
            Models.whisperInstalled(this) != null && Recog.whisperCode(session.lang) != null
        t0 = SystemClock.elapsedRealtime()
        running = true
        Rec.update { RecUi(running = true, loading = engine == "vosk" || engine == "wlive", sessionId = id) }

        when (engine) {
            "system" -> startSystem(session.lang)
            "wlive" -> startAudio(session.lang, true, null, Models.whisperLive(this), Recog.whisperCode(session.lang))
            else -> startAudio(session.lang, engine == "vosk", model, null, null)
        }
    }

    private fun fail(errKey: String) {
        Rec.update { RecUi(error = errKey) }
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    // ---------------------------------------------------------------- recunoscătorul sistemului

    private fun startSystem(lang: String) {
        val stt = SystemStt(
            this, lang,
            onPartial = { p -> Rec.update { it.copy(partial = p) } },
            onFinal = { t ->
                Rec.update { it.copy(partial = "") }
                Repo.onUtterance(sessionId, t, baseMs + (SystemClock.elapsedRealtime() - t0))
            },
            onFatal = { key -> main.post { running = false; closeSystem(); fail(key) } },
        )
        system = stt
        if (!stt.start()) {
            running = false
            fail("err_system")
            return
        }
        Rec.update { it.copy(loading = false) }
        tick()
    }

    private fun tick() {
        if (!running) return
        Rec.update { it.copy(elapsedMs = SystemClock.elapsedRealtime() - t0) }
        main.postDelayed({ tick() }, 500)
    }

    private fun closeSystem() {
        system?.stop()
        system = null
    }

    // ---------------------------------------------------------------- microfon (Vosk / doar audio)

    @SuppressLint("MissingPermission") // permisiunea se verifică în begin()
    private fun startAudio(lang: String, live: Boolean, modelDir: File?, whisperModel: File?, whisperCode: String?) {
        val id = sessionId
        worker = Thread({
            var wav: WavWriter? = null
            var rec: AudioRecord? = null
            var model: Model? = null
            var recog: Recognizer? = null
            var wavName: String? = null
            var errKey: String? = null
            var wl: WhisperLive? = null
            val seg = if (whisperModel != null) Utterances(RATE) else null
            try {
                if (live && modelDir != null) {
                    model = Model(modelDir.absolutePath)
                    recog = Recognizer(model, RATE.toFloat())
                }
                if (whisperModel != null && whisperCode != null) {
                    val w = WhisperLive(
                        whisperModel, whisperCode,
                        onFinal = { t, ms -> Repo.onUtterance(id, t, baseMs + ms) },
                        onPartial = { p -> Rec.update { it.copy(partial = p) } },
                    )
                    if (w.ok) {
                        w.start()
                        wl = w
                    } else {
                        errKey = "err_no_model"
                    }
                }
                val min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
                rec = AudioRecord(
                    MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE, AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT, maxOf(min, 16384),
                )
                if (errKey != null) {
                    // modelul nu s-a putut încărca
                } else if (rec.state != AudioRecord.STATE_INITIALIZED) {
                    errKey = "err_mic"
                } else {
                    wavName = "audio-${System.currentTimeMillis()}-$baseMs.wav"
                    wav = WavWriter(File(Repo.audioDir(id), wavName), RATE)
                    val wn = wavName
                    val keepNow = Repo.prefs.keepAudio
                    // Înregistrat în ședință de la început: după o cădere, fișierul nu rămâne orfan.
                    Repo.updateById(id) { s ->
                        when {
                            !live -> s.copy(pendingAudio = s.pendingAudio + wn)
                            keepNow != "never" -> s.copy(audioFiles = s.audioFiles + wn)
                            else -> s
                        }
                    }
                    t0 = SystemClock.elapsedRealtime()
                    rec.startRecording()
                    Rec.update { it.copy(loading = false) }
                    val buf = ShortArray(4096)
                    var lastPartialAt = 0L
                    while (running) {
                        val n = rec.read(buf, 0, buf.size)
                        if (n < 0) {
                            errKey = "err_mic"
                            break
                        }
                        if (n == 0) continue
                        wav.write(buf, n)
                        val el = SystemClock.elapsedRealtime() - t0
                        if (wl != null && seg != null) {
                            for (c in seg.feed(buf, n)) wl.submitFinal(c.samples, c.startMs)
                            if (el - lastPartialAt > 1500 && wl.idle()) {
                                seg.snapshot()?.let { wl.submitPartial(it) }
                                lastPartialAt = el
                            }
                            Rec.update { it.copy(elapsedMs = el) }
                        } else if (recog != null) {
                            if (recog.acceptWaveForm(buf, n)) {
                                val text = JSONObject(recog.result).optString("text")
                                Rec.update { it.copy(partial = "", elapsedMs = el) }
                                if (text.isNotBlank()) Repo.onUtterance(id, text, baseMs + el)
                            } else {
                                val p = JSONObject(recog.partialResult).optString("partial")
                                Rec.update { it.copy(partial = p, elapsedMs = el) }
                            }
                        } else {
                            Rec.update { it.copy(elapsedMs = el) }
                        }
                    }
                    rec.stop()
                    if (wl != null && seg != null) {
                        seg.flush()?.let { wl.submitFinal(it.samples, it.startMs) }
                    }
                    if (recog != null) {
                        val text = JSONObject(recog.finalResult).optString("text")
                        if (text.isNotBlank()) Repo.onUtterance(id, text, baseMs + (SystemClock.elapsedRealtime() - t0))
                    }
                }
            } catch (e: Throwable) {
                errKey = errKey ?: if (model == null && live && modelDir != null) "err_no_model" else "err_mic"
            } finally {
                // Enunțurile rămase în coadă se termină de transcris (cu progres), apoi se eliberează modelul.
                wl?.let { w ->
                    Rec.update { it.copy(transcribing = true, progress = 0, partial = "") }
                    runCatching { w.finish { p -> Rec.update { it.copy(progress = p) } } }
                    Rec.update { it.copy(transcribing = false, progress = 100) }
                }
                runCatching { rec?.release() }
                runCatching { recog?.close() }
                runCatching { model?.close() }
                runCatching { wav?.close() }
            }
            val total = SystemClock.elapsedRealtime() - t0
            applyRetention(id, wavName, live, total, errKey == null, refineOn)
            if (refineOn && wavName != null) runCatching { Transcriber.refineSession(applicationContext, id) }
            main.post { endService(errKey) }
        }, "mindstorm-audio")
        worker?.start()
    }

    /** Textul rămâne; audio-ul se șterge sau se păstrează după setare. */
    private fun applyRetention(id: String, wavName: String?, live: Boolean, totalMs: Long, ok: Boolean, refine: Boolean = false) {
        val keep = Repo.prefs.keepAudio
        val file = wavName?.let { File(Repo.audioDir(id), it) }
        val exists = file != null && file.exists() && file.length() > WavWriter.HEADER
        val forRefine = refine && live && exists
        if (file != null && (!exists || (live && keep == "never" && !forRefine))) file.delete()
        val dur = if (ok || totalMs > 0) totalMs.coerceAtLeast(0) else 0
        Repo.updateById(id) { s ->
            var next = s.copy(recordedMs = s.recordedMs + dur)
            if (wavName != null) {
                val dropped = !exists || (live && keep == "never" && !forRefine)
                next = next.copy(
                    refineQueue = if (forRefine) next.refineQueue + "$wavName|$baseMs" else next.refineQueue,
                    pendingAudio = if (dropped || live) next.pendingAudio - wavName else (next.pendingAudio - wavName) + wavName,
                    audioFiles = if (dropped || !live) next.audioFiles - wavName else (next.audioFiles - wavName) + wavName,
                )
            }
            next
        }
    }

    // ---------------------------------------------------------------- oprire

    private fun finish() {
        if (!running) {
            stopSelf()
            return
        }
        running = false
        if (system != null) {
            val total = SystemClock.elapsedRealtime() - t0
            closeSystem()
            applyRetention(sessionId, null, true, total, true)
            endService(null)
        }
        // pentru motoarele cu microfon, firul de lucru termină singur și apelează endService
    }

    private fun endService(errKey: String?) {
        running = false
        Rec.update { RecUi(error = errKey) }
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        running = false
        closeSystem()
        super.onDestroy()
    }

    // ---------------------------------------------------------------- notificare

    private fun notification(): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "MINDSTORM", NotificationManager.IMPORTANCE_LOW))
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, RecordingService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setContentTitle(I18n.t("notif_title"))
            .setContentText(I18n.t("notif_text"))
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, android.R.drawable.ic_media_pause), I18n.t("rec_stop"), stop,
                ).build(),
            )
            .build()
    }

    companion object {
        const val ACTION_START = "tf.trom.mindstorm.START"
        const val ACTION_STOP = "tf.trom.mindstorm.STOP"
        const val EXTRA_SESSION = "session"
        private const val CHANNEL = "recording"
        private const val NOTIF_ID = 17
        private const val RATE = 16000

        fun start(ctx: Context, sessionId: String) {
            ctx.startForegroundService(
                Intent(ctx, RecordingService::class.java).setAction(ACTION_START).putExtra(EXTRA_SESSION, sessionId),
            )
        }

        fun stop(ctx: Context) {
            ctx.startService(Intent(ctx, RecordingService::class.java).setAction(ACTION_STOP))
        }
    }
}

/**
 * Transcrie mai târziu înregistrările în așteptare (WAV), offline: cu modelul Vosk al limbii ședinței dacă
 * există, altfel cu Whisper (limbi fără model Vosk).
 */
object Transcriber {
    fun run(ctx: Context, sessionId: String) {
        val app = ctx.applicationContext
        Repo.init(app)
        if (Rec.ui.value.transcribing) return
        val s = Repo.load(sessionId) ?: return
        val vosk = Models.installed(app, s.lang)
        val code = Recog.whisperCode(s.lang)
        val wmodel = if (vosk == null && code != null && WhisperLib.available()) Models.whisperInstalled(app) else null
        if (vosk == null && wmodel == null) {
            Rec.update { it.copy(error = "err_no_model") }
            return
        }
        Rec.update { it.copy(transcribing = true, progress = 0, error = null) }
        Thread({
            var err: String? = null
            var voskModel: Model? = null
            var wctx = 0L
            try {
                if (vosk != null) {
                    voskModel = Model(vosk.absolutePath)
                } else {
                    wctx = WhisperLib.initModel(wmodel!!.absolutePath)
                    if (wctx == 0L) throw IllegalStateException("whisper init")
                }
                // Momentele notelor: fișierele în așteptare se așază la sfârșitul timpului înregistrat.
                val lens = s.pendingAudio.map { n ->
                    File(Repo.audioDir(sessionId), n).let { f -> if (f.exists()) (f.length() - WavWriter.HEADER).coerceAtLeast(0) / 32 else 0L }
                }
                var offset = (s.recordedMs - lens.sum()).coerceAtLeast(0)
                for ((idx, name) in s.pendingAudio.withIndex()) {
                    val f = File(Repo.audioDir(sessionId), name)
                    if (!f.exists()) {
                        Repo.updateById(sessionId) { it.copy(pendingAudio = it.pendingAudio - name) }
                        continue
                    }
                    val vm = voskModel
                    if (vm != null) transcribeFile(vm, f, sessionId, offset)
                    else transcribeWhisper(wctx, f, sessionId, offset, code!!)
                    offset += lens[idx]
                    val keep = Repo.prefs.keepAudio
                    if (keep == "never") f.delete()
                    Repo.updateById(sessionId) {
                        it.copy(
                            pendingAudio = it.pendingAudio - name,
                            audioFiles = if (keep == "never") it.audioFiles - name else (it.audioFiles - name) + name,
                        )
                    }
                }
            } catch (e: Throwable) {
                err = "err_no_model"
            } finally {
                runCatching { voskModel?.close() }
                if (wctx != 0L) runCatching { WhisperLib.freeModel(wctx) }
            }
            Rec.update { it.copy(transcribing = false, progress = 100, error = err) }
        }, "mindstorm-transcribe").start()
    }

    /**
     * Trecerea de calitate maximă (Whisper, beam search, cel mai bun model instalat) peste înregistrările din
     * `refineQueue`; textul nou îl corectează pe cel din direct. Se apelează pe un fir de lucru.
     */
    fun refineSession(app: Context, sessionId: String) {
        Repo.init(app)
        val s = Repo.load(sessionId) ?: return
        if (s.refineQueue.isEmpty()) return
        val model = Models.whisperInstalled(app)
        val code = Recog.whisperCode(s.lang)
        Rec.update { it.copy(transcribing = true, progress = 0, partial = "") }
        var wctx = 0L
        try {
            if (model != null && code != null && WhisperLib.available()) wctx = WhisperLib.initModel(model.absolutePath)
            for (entry in s.refineQueue) {
                val name = entry.substringBefore('|')
                val offset = entry.substringAfter('|', "0").toLongOrNull() ?: 0L
                val f = File(Repo.audioDir(sessionId), name)
                try {
                    if (wctx != 0L && f.exists()) refineFile(wctx, f, sessionId, offset, code!!)
                } catch (e: Throwable) {
                    // păstrăm textul din direct; audio-ul se tratează mai jos
                }
                val keep = Repo.prefs.keepAudio
                if (keep == "never") f.delete()
                Repo.updateById(sessionId) {
                    it.copy(
                        refineQueue = it.refineQueue - entry,
                        audioFiles = if (keep == "never") it.audioFiles - name else it.audioFiles,
                    )
                }
            }
        } finally {
            if (wctx != 0L) runCatching { WhisperLib.freeModel(wctx) }
            Rec.update { it.copy(transcribing = false, progress = 100) }
        }
    }

    private const val BLOCK = 16000 * 300 // blocuri de 5 minute, tăiate la cea mai liniștită clipă din ultimele 15 s

    private fun refineFile(ctx: Long, f: File, sessionId: String, offsetMs: Long, code: String) {
        val threads = Runtime.getRuntime().availableProcessors().coerceIn(2, 6)
        val raws = ArrayList<Triple<Long, Long, String>>()
        var durMs = 0L
        WavReader(f).use { r ->
            val total = r.totalSamples.coerceAtLeast(1)
            durMs = total * 1000 / 16000
            val acc = FloatArray(BLOCK)
            val pcm = ShortArray(4000)
            var fill = 0
            var eof = false
            var pos = 0L
            var last = ""
            while (true) {
                while (!eof && fill < BLOCK) {
                    val n = r.read(pcm)
                    if (n <= 0) {
                        eof = true
                        break
                    }
                    val take = minOf(n, BLOCK - fill)
                    for (i in 0 until take) acc[fill + i] = pcm[i] / 32768f
                    fill += take
                }
                if (fill == 0) break
                val cut = if (eof) fill else tf.trom.mindstorm.core.Refine.cutPoint(acc, fill, 16000 * 15)
                var sum = 0.0
                for (i in 0 until cut) sum += acc[i] * acc[i]
                if (Math.sqrt(sum / cut) >= 0.004) {
                    val audio = acc.copyOf(maxOf(cut, 16000))
                    val n = WhisperLib.transcribe(ctx, threads, code, audio, 2)
                    val base = offsetMs + pos * 1000 / 16000
                    for (i in 0 until maxOf(n, 0)) {
                        val t = WhisperLib.segmentText(ctx, i).trim()
                        if (t.isEmpty() || noise.matches(t) || t == last) continue
                        last = t
                        raws.add(Triple(base + WhisperLib.segmentStart(ctx, i) * 10, base + WhisperLib.segmentEnd(ctx, i) * 10, t))
                    }
                }
                System.arraycopy(acc, cut, acc, 0, fill - cut)
                fill -= cut
                pos += cut
                Rec.update { it.copy(progress = (pos * 100 / total).toInt().coerceIn(0, 99)) }
                if (eof && fill == 0) break
            }
        }
        if (raws.isNotEmpty()) Repo.applyRefine(sessionId, offsetMs, offsetMs + durMs, raws)
    }

    private const val CHUNK = 16000 * 30 // Whisper lucrează pe ferestre de 30 s
    private val noise = Regex("^[\\[(*♪].*[\\])*♪]$")

    private fun transcribeWhisper(ctx: Long, f: File, sessionId: String, offsetMs: Long, code: String) {
        val threads = Runtime.getRuntime().availableProcessors().coerceIn(2, 4)
        WavReader(f).use { r ->
            val total = r.totalSamples.coerceAtLeast(1)
            val pcm = ShortArray(4000) // 480 000 = 120 × 4 000
            var pos = 0L
            while (true) {
                val buf = FloatArray(CHUNK)
                var fill = 0
                var sum = 0.0
                while (fill < CHUNK) {
                    val n = r.read(pcm)
                    if (n <= 0) break
                    for (i in 0 until n) {
                        val v = pcm[i] / 32768f
                        buf[fill + i] = v
                        sum += v * v
                    }
                    fill += n
                }
                if (fill == 0) break
                val rms = Math.sqrt(sum / fill)
                // liniștea nu se trimite la model: Whisper „halucinează" text pe liniște
                if (rms >= 0.004) {
                    val audio = buf.copyOf(maxOf(fill, 16000)) // minim o secundă
                    val n = WhisperLib.transcribe(ctx, threads, code, audio, if (Repo.prefs.refine) 2 else 0)
                    for (i in 0 until maxOf(n, 0)) {
                        val t = WhisperLib.segmentText(ctx, i).trim()
                        if (t.isEmpty() || noise.matches(t)) continue
                        Repo.onUtterance(sessionId, t, offsetMs + pos * 1000 / 16000 + WhisperLib.segmentStart(ctx, i) * 10, useSpeaker = false)
                    }
                }
                pos += fill
                Rec.update { it.copy(progress = (pos * 100 / total).toInt().coerceIn(0, 99)) }
                if (fill < CHUNK) break
            }
        }
    }

    private fun transcribeFile(m: Model, f: File, sessionId: String, offsetMs: Long) {
        Recognizer(m, 16000f).use { r ->
            WavReader(f).use { w ->
                val buf = ShortArray(4096)
                var pos = 0L
                val total = w.totalSamples.coerceAtLeast(1)
                while (true) {
                    val n = w.read(buf)
                    if (n <= 0) break
                    pos += n
                    if (r.acceptWaveForm(buf, n)) {
                        val t = JSONObject(r.result).optString("text")
                        if (t.isNotBlank()) Repo.onUtterance(sessionId, t, offsetMs + pos * 1000 / 16000, useSpeaker = false)
                    }
                    Rec.update { it.copy(progress = (pos * 100 / total).toInt().coerceIn(0, 99)) }
                }
                val t = JSONObject(r.finalResult).optString("text")
                if (t.isNotBlank()) Repo.onUtterance(sessionId, t, offsetMs + pos * 1000 / 16000, useSpeaker = false)
            }
        }
    }
}
