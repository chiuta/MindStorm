package tf.trom.mindstorm.core

import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Serializare JSON a unei ședințe (formatul de pe disc și cel din pachetul de export). */
object SessionJson {
    const val VERSION = 1

    fun toJson(s: Session): String {
        val o = JSONObject()
        o.put("format", "mindstorm-session")
        o.put("version", VERSION)
        o.put("id", s.id)
        o.put("title", s.title)
        o.put("place", s.place)
        o.put("createdAt", s.createdAt)
        o.put("lang", s.lang)
        o.put("consent", s.consent)
        o.put("recordedMs", s.recordedMs)
        o.put("audioFiles", JSONArray(s.audioFiles))
        o.put("pendingAudio", JSONArray(s.pendingAudio))
        o.put("refineQueue", JSONArray(s.refineQueue))
        val ps = JSONArray()
        for (p in s.participants) ps.put(JSONObject().put("id", p.id).put("name", p.name))
        o.put("participants", ps)
        val ns = JSONArray()
        for (n in s.notes) {
            val j = JSONObject()
            j.put("id", n.id)
            j.put("atMs", n.atMs)
            j.put("text", n.text)
            if (n.speakerId != null) j.put("speaker", n.speakerId)
            j.put("importance", n.importance.key)
            j.put("kind", n.kind.key)
            j.put("tags", JSONArray(n.tags))
            j.put("starred", n.starred)
            j.put("createdAt", n.createdAt)
            j.put("source", n.source)
            ns.put(j)
        }
        o.put("notes", ns)
        return o.toString(2)
    }

    fun fromJson(text: String): Session {
        val o = JSONObject(text)
        val participants = o.optJSONArray("participants").toList { Participant(it.getString("id"), it.getString("name")) }
        val notes = o.optJSONArray("notes").toList { j ->
            Note(
                id = j.getString("id"),
                atMs = j.optLong("atMs", 0L),
                text = j.optString("text", ""),
                speakerId = j.optString("speaker", "").ifEmpty { null },
                importance = Importance.of(j.optString("importance", "none")),
                kind = Kind.of(j.optString("kind", "note")),
                tags = j.optJSONArray("tags").strings(),
                starred = j.optBoolean("starred", false),
                createdAt = j.optLong("createdAt", 0L),
                source = j.optString("source", "voice"),
            )
        }
        return Session(
            id = o.getString("id"),
            title = o.optString("title", ""),
            place = o.optString("place", ""),
            createdAt = o.optLong("createdAt", 0L),
            lang = o.optString("lang", "ro"),
            participants = participants,
            notes = notes,
            consent = o.optBoolean("consent", false),
            recordedMs = o.optLong("recordedMs", 0L),
            audioFiles = o.optJSONArray("audioFiles").strings(),
            pendingAudio = o.optJSONArray("pendingAudio").strings(),
            refineQueue = o.optJSONArray("refineQueue").strings(),
        )
    }

    private fun JSONArray?.strings(): List<String> =
        if (this == null) emptyList() else (0 until length()).map { getString(it) }

    private fun <T> JSONArray?.toList(f: (JSONObject) -> T): List<T> {
        if (this == null) return emptyList()
        val out = ArrayList<T>(length())
        for (i in 0 until length()) {
            val j = optJSONObject(i) ?: continue
            out.add(f(j))
        }
        return out
    }
}

/** Stocare pe disc: `<rădăcină>/<id>/session.json`, scriere atomică. */
class SessionStore(private val root: File) {
    init {
        root.mkdirs()
    }

    private val idRx = Regex("[A-Za-z0-9_-]{1,64}")

    fun dir(id: String): File {
        require(idRx.matches(id)) { "invalid session id" }
        return File(root, id)
    }

    fun list(): List<Session> =
        (root.listFiles() ?: emptyArray()).filter { it.isDirectory }
            .mapNotNull { d -> runCatching { SessionJson.fromJson(File(d, "session.json").readText()) }.getOrNull() }
            .sortedByDescending { it.createdAt }

    fun load(id: String): Session? =
        runCatching { SessionJson.fromJson(File(dir(id), "session.json").readText()) }.getOrNull()

    fun save(s: Session) {
        val d = dir(s.id)
        d.mkdirs()
        val json = SessionJson.toJson(s)
        val tmp = File(d, "session.json.tmp")
        val dst = File(d, "session.json")
        tmp.writeText(json)
        if (!tmp.renameTo(dst)) {
            dst.writeText(json)
            tmp.delete()
        }
    }

    fun delete(id: String): Boolean = dir(id).deleteRecursively()
}
