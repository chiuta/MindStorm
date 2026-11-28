package tf.trom.mindstorm.core

/** Cât de sus stă o idee: ordinea de sus în jos în rapoarte este [rank]. */
enum class Importance(val key: String, val rank: Int) {
    IMPORTANT("important", 0),
    PRINCIPLE("principle", 1),
    TRIAL("trial", 2),
    NONE("none", 3);

    companion object {
        fun of(key: String?): Importance = entries.firstOrNull { it.key == key } ?: NONE
    }
}

/** Ce fel de intervenție este: o notă simplă, o decizie, o acțiune etc. */
enum class Kind(val key: String) {
    NOTE("note"),
    DECISION("decision"),
    ACTION("action"),
    QUESTION("question"),
    RISK("risk");

    companion object {
        fun of(key: String?): Kind = entries.firstOrNull { it.key == key } ?: NOTE
    }
}

data class Participant(val id: String, val name: String)

/**
 * O notă = un segment de vorbire transcris (sau tastat). Textul este înregistrarea de referință;
 * audio-ul, dacă se păstrează, este doar o anexă.
 */
data class Note(
    val id: String,
    /** Milisecunde de la începutul ședinței (timp înregistrat cumulat). */
    val atMs: Long,
    val text: String,
    val speakerId: String? = null,
    val importance: Importance = Importance.NONE,
    val kind: Kind = Kind.NOTE,
    val tags: List<String> = emptyList(),
    val starred: Boolean = false,
    val createdAt: Long = 0L,
    /** "voice" sau "typed". */
    val source: String = "voice",
)

data class Session(
    val id: String,
    val title: String,
    val place: String = "",
    val createdAt: Long,
    /** Limba de recunoaștere (cod de 2 litere). */
    val lang: String = "ro",
    val participants: List<Participant> = emptyList(),
    val notes: List<Note> = emptyList(),
    /** Participanții au fost informați că discuția este înregistrată. */
    val consent: Boolean = false,
    val recordedMs: Long = 0L,
    /** Fișiere WAV păstrate (nume relative la folderul ședinței). */
    val audioFiles: List<String> = emptyList(),
    /** Fișiere WAV care așteaptă transcrierea. */
    val pendingAudio: List<String> = emptyList(),
    /** Înregistrări care așteaptă trecerea de calitate maximă, ca nume|decalaj-în-ms. */
    val refineQueue: List<String> = emptyList(),
) {
    fun speakerName(id: String?): String? = participants.firstOrNull { it.id == id }?.name

    val decisions get() = notes.filter { it.kind == Kind.DECISION }
    val actions get() = notes.filter { it.kind == Kind.ACTION }
}
