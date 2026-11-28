package tf.trom.mindstorm

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import tf.trom.mindstorm.core.AutoTagger
import tf.trom.mindstorm.core.Importance
import tf.trom.mindstorm.core.Kind
import tf.trom.mindstorm.core.Note
import tf.trom.mindstorm.core.Participant
import tf.trom.mindstorm.core.Refine
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.SessionStore
import tf.trom.mindstorm.core.Util
import tf.trom.mindstorm.core.VoiceCommands
import java.io.File

/** Starea înregistrării, citită de interfață și scrisă de serviciu. */
data class RecUi(
    val running: Boolean = false,
    val loading: Boolean = false,
    val sessionId: String? = null,
    val partial: String = "",
    val elapsedMs: Long = 0,
    /** Cheie de traducere a unei erori, sau null. */
    val error: String? = null,
    val transcribing: Boolean = false,
    val progress: Int = 0,
)

object Rec {
    val ui = MutableStateFlow(RecUi())

    /** Atomic: serviciul, firul audio și UI scriu simultan. */
    fun update(f: (RecUi) -> RecUi) {
        ui.update(f)
    }
}

/** Singurul loc care citește/scrie ședințe; sigur pentru fire (serviciul scrie din alt fir). */
object Repo {
    private lateinit var store: SessionStore
    lateinit var prefs: Prefs
        private set

    val sessions = MutableStateFlow<List<Session>>(emptyList())
    val current = MutableStateFlow<Session?>(null)

    /** Participantul care vorbește acum (atribuit notelor noi). */
    val speaker = MutableStateFlow<String?>(null)

    @Synchronized
    fun init(ctx: Context) {
        if (::store.isInitialized) return
        val app = ctx.applicationContext
        store = SessionStore(File(app.filesDir, "sessions"))
        prefs = Prefs(app)
        sessions.value = store.list()
        purgeOrphanAudio()
        purgeOldAudio()
    }

    /** WAV-uri neînregistrate în nicio ședință (rămase după o cădere): se șterg, ca audio să nu persiste pe nedrept. */
    private fun purgeOrphanAudio() {
        for (s in sessions.value) {
            val known = (s.audioFiles + s.pendingAudio + s.refineQueue.map { it.substringBefore('|') }).toSet()
            store.dir(s.id).listFiles { f -> f.extension == "wav" && f.name !in known }?.forEach { it.delete() }
        }
    }

    fun audioDir(id: String): File = store.dir(id).apply { mkdirs() }

    @Synchronized
    fun load(id: String): Session? = if (current.value?.id == id) current.value else store.load(id)

    fun open(id: String) {
        current.value = store.load(id)
        speaker.value = null
    }

    fun close() {
        current.value = null
    }

    @Synchronized
    fun create(title: String, place: String, names: List<String>, lang: String, consent: Boolean): Session {
        val s = Session(
            id = Util.newId(), title = Util.cleanName(title).ifEmpty { Util.isoDate(System.currentTimeMillis()) },
            place = Util.cleanName(place), createdAt = System.currentTimeMillis(), lang = lang,
            participants = names.map { Participant(Util.newId(), it) }, consent = consent,
        )
        store.save(s)
        sessions.value = store.list()
        return s
    }

    @Synchronized
    fun delete(id: String) {
        store.delete(id)
        if (current.value?.id == id) current.value = null
        sessions.value = store.list()
    }

    /** Aplică o modificare ședinței [id] și o scrie pe disc. */
    @Synchronized
    fun updateById(id: String, f: (Session) -> Session) {
        val base = (if (current.value?.id == id) current.value else store.load(id)) ?: return
        val next = f(base)
        store.save(next)
        if (current.value?.id == id) current.value = next
        sessions.value = (sessions.value.filterNot { it.id == id } + next).sortedByDescending { it.createdAt }
    }

    fun update(f: (Session) -> Session) {
        current.value?.id?.let { updateById(it, f) }
    }

    fun updateNote(noteId: String, f: (Note) -> Note) =
        update { s -> s.copy(notes = s.notes.map { if (it.id == noteId) f(it) else it }) }

    fun deleteNote(noteId: String) = update { s -> s.copy(notes = s.notes.filterNot { it.id == noteId }) }

    fun addParticipant(name: String) {
        val n = Util.cleanName(name)
        if (n.isEmpty()) return
        update { s ->
            if (s.participants.any { Util.fold(it.name) == Util.fold(n) }) s
            else s.copy(participants = s.participants + Participant(Util.newId(), n))
        }
    }

    /**
     * O replică nouă (vorbită sau tastată): aplică comenzile vocale, apoi clasarea automată și
     * o adaugă ca notă a vorbitorului curent.
     */
    private class Mark(
        val session: String, val noteId: String, val oldImp: Importance, val oldKind: Kind,
        val imp: Importance?, val kind: Kind?, val at: Long,
    )

    @Volatile private var mark: Mark? = null

    fun onUtterance(sessionId: String, raw: String, atMs: Long, source: String = "voice", useSpeaker: Boolean = true) {
        val s = load(sessionId) ?: return
        var text = raw.trim()
        if (text.isEmpty()) return
        var imp = Importance.NONE
        var kind = Kind.NOTE
        var explicit = false
        if (prefs.voiceCommands && source == "voice") {
            val r = VoiceCommands.parse(text, s.lang)
            if (r.isCommand) {
                if (r.forPrevious) {
                    // „important" singur: se aplică notei dinainte, dar dacă urmează o frază în 4 s,
                    // se mută pe ea (pauza dintre comandă și frază nu schimbă înțelesul).
                    val last = s.notes.maxByOrNull { it.createdAt }
                    if (last != null) {
                        mark = Mark(sessionId, last.id, last.importance, last.kind, r.importance, r.kind, System.currentTimeMillis())
                    }
                    updateById(sessionId) { ses ->
                        if (last == null) ses else ses.copy(notes = ses.notes.map {
                            if (it.id == last.id) it.copy(importance = r.importance ?: it.importance, kind = r.kind ?: it.kind) else it
                        })
                    }
                    return
                }
                imp = r.importance ?: Importance.NONE
                kind = r.kind ?: Kind.NOTE
                text = r.text
                explicit = true
            }
        }
        val pm = mark
        mark = null
        if (pm != null && pm.session == sessionId && !explicit && source == "voice" && System.currentTimeMillis() - pm.at <= 4000) {
            updateById(sessionId) { ses ->
                ses.copy(notes = ses.notes.map { if (it.id == pm.noteId) it.copy(importance = pm.oldImp, kind = pm.oldKind) else it })
            }
            imp = pm.imp ?: imp
            kind = pm.kind ?: kind
            explicit = true
        }
        if (!explicit && prefs.autoTag) {
            val g = AutoTagger.suggest(text, s.lang)
            imp = g.importance
            kind = g.kind
        }
        val sp = if (useSpeaker) speaker.value?.takeIf { id -> s.participants.any { it.id == id } } else null
        val note = Note(
            id = Util.newId(), atMs = atMs, text = text, speakerId = sp, importance = imp, kind = kind,
            createdAt = System.currentTimeMillis(), source = source,
        )
        updateById(sessionId) { it.copy(notes = it.notes + note) }
    }

    /**
     * Trecerea de calitate maximă: textul nou al înregistrării [rangeStart, rangeEnd] înlocuiește notele
     * vocale provizorii (păstrându-le importanța, felul, steaua, vorbitorul); notele tastate sau
     * corectate de mână nu se ating.
     */
    fun applyRefine(sessionId: String, rangeStart: Long, rangeEnd: Long, raws: List<Triple<Long, Long, String>>) {
        val lang = load(sessionId)?.lang ?: return
        val fresh = raws.mapNotNull { (a, b, raw) ->
            var text = raw.trim()
            if (text.isEmpty()) return@mapNotNull null
            var imp: Importance? = null
            var kind: Kind? = null
            if (prefs.voiceCommands) {
                val r = VoiceCommands.parse(text, lang)
                if (r.isCommand) {
                    if (r.forPrevious) return@mapNotNull null
                    imp = r.importance
                    kind = r.kind
                    text = r.text
                }
            }
            if (imp == null && kind == null && prefs.autoTag) {
                val g = AutoTagger.suggest(text, lang)
                imp = g.importance
                kind = g.kind
            }
            Refine.Fresh(a, b, text, imp, kind)
        }
        updateById(sessionId) { ses ->
            val (cand, rest) = ses.notes.partition { it.source != "typed" && it.atMs in (rangeStart - 2000)..(rangeEnd + 3000) }
            ses.copy(notes = (rest + Refine.merge(cand, fresh, System.currentTimeMillis())).sortedBy { it.atMs })
        }
    }

    /** Momentul curent al ședinței, pentru note tastate. */
    fun nowMs(sessionId: String): Long {
        val base = load(sessionId)?.recordedMs ?: 0L
        val r = Rec.ui.value
        return if (r.running && r.sessionId == sessionId) base + r.elapsedMs else base
    }

    /** Audio păstrat „7 zile": șterge fișierele mai vechi la pornirea aplicației. */
    private fun purgeOldAudio() {
        if (prefs.keepAudio != "week") return
        val limit = System.currentTimeMillis() - 7L * 24 * 3600 * 1000
        for (s in sessions.value) {
            val old = s.audioFiles.filter { File(store.dir(s.id), it).let { f -> f.exists() && f.lastModified() < limit } }
            if (old.isEmpty()) continue
            old.forEach { File(store.dir(s.id), it).delete() }
            updateById(s.id) { it.copy(audioFiles = it.audioFiles - old.toSet()) }
        }
    }
}
