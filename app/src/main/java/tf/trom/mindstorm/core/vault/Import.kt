package tf.trom.mindstorm.core.vault

import org.json.JSONArray
import org.json.JSONObject

/** O notă de importat: titlu, corp Markdown și proprietăți deja formatate ca YAML (cheie → valoare). */
class INote(val title: String, val body: String, val props: List<Pair<String, String>> = emptyList(), val folder: String? = null) {
    fun text(): String {
        val fm = if (props.isEmpty()) "" else "---\n" + props.joinToString("") { (k, v) -> "$k: $v\n" } + "---\n"
        return fm + body.trimEnd('\n') + "\n"
    }
}

/** Date și ore în formele din formatele de import. */
object Iso {
    /** `20240115T103000Z` → `2024-01-15` / `2024-01-15T10:30`. */
    fun compact(s: String): Pair<String, String> {
        val m = Regex("""^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?)?""").find(s.trim()) ?: return "" to ""
        val d = m.groupValues[1] + "-" + m.groupValues[2] + "-" + m.groupValues[3]
        return d to (if (m.groupValues[4].isEmpty()) "" else m.groupValues[4] + ":" + m.groupValues[5])
    }

    fun fromEpoch(sec: Long): Pair<String, String> {
        val days = Math.floorDiv(sec, 86400L).toInt(); val rem = Math.floorMod(sec, 86400L).toInt()
        return DateX.str(days) to DateX.pad(rem / 3600, 2) + ":" + DateX.pad(rem % 3600 / 60, 2)
    }

    /** `2024-01-15T10:30:00Z` / `2024-01-15 10:30` → (zi, oră). */
    fun parse(s: String): Pair<String, String> {
        val m = Regex("""^(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}))?""").find(s.trim()) ?: return "" to ""
        return m.groupValues[1] to m.groupValues[2]
    }

    private val months = listOf("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")

    /** „January 18th, 2025" / „Jan 18, 2025" → `2025-01-18` (altfel null). */
    fun human(s: String): String? {
        val m = Regex("""^\s*([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\s*$""").find(s) ?: return null
        val i = months.indexOf(m.groupValues[1].lowercase().take(3))
        if (i < 0) return null
        return m.groupValues[3] + "-" + DateX.pad(i + 1, 2) + "-" + DateX.pad(m.groupValues[2].toInt(), 2)
    }
}

object Enex {
    fun parse(xml: String): List<INote> {
        val root = Markup.parse(xml, false)
        return root.all("note").map { n ->
            val title = n.child("title")?.content()?.trim().orEmpty().ifEmpty { "Untitled" }
            val md = HtmlMd.convert(n.child("content")?.content().orEmpty()).trim()
            val props = ArrayList<Pair<String, String>>()
            n.child("created")?.content()?.let { Iso.compact(it) }?.takeIf { it.first.isNotEmpty() }?.let { props.add("created" to it.first) }
            n.child("updated")?.content()?.let { Iso.compact(it) }?.takeIf { it.first.isNotEmpty() }?.let { props.add("updated" to it.first) }
            val tags = n.children("tag").map { it.content().trim().replace(Regex("""\s+"""), "-") }.filter { it.isNotEmpty() }
            if (tags.isNotEmpty()) props.add("tags" to Props.list(tags))
            val a = n.child("note-attributes")
            a?.child("source-url")?.content()?.trim()?.takeIf { it.isNotEmpty() }?.let { props.add("source" to Props.scalar(it)) }
            a?.child("author")?.content()?.trim()?.takeIf { it.isNotEmpty() }?.let { props.add("author" to Props.scalar(it)) }
            val res = n.children("resource").size
            if (res > 0) props.add("attachments-skipped" to res.toString())
            INote(title, "# $title\n\n$md", props)
        }
    }
}

object OpmlIn {
    private fun label(o: XNode): String {
        val t = o.attr("text").ifEmpty { o.attr("title") }.replace(Regex("""\s+"""), " ").trim()
        val u = o.attr("htmlUrl").ifEmpty { o.attr("url").ifEmpty { o.attr("xmlUrl") } }
        return if (u.isNotEmpty()) "[" + t.ifEmpty { u } + "](" + u + ")" else t
    }

    private fun bullets(o: XNode, d: Int, b: StringBuilder) {
        val pad = "  ".repeat(d)
        b.append(pad).append("- ").append(label(o)).append('\n')
        val note = o.attr("_note").trim()
        if (note.isNotEmpty()) for (l in note.split("\n")) b.append(pad).append("  ").append(l.trim()).append('\n')
        for (k in o.children("outline")) bullets(k, d + 1, b)
    }

    private fun headings(o: XNode, d: Int, b: StringBuilder) {
        val kids = o.children("outline")
        if (kids.isNotEmpty() && d <= 6) {
            b.append("#".repeat(d)).append(' ').append(label(o)).append("\n\n")
            val note = o.attr("_note").trim(); if (note.isNotEmpty()) b.append(note).append("\n\n")
            for (k in kids) headings(k, d + 1, b)
        } else { bullets(o, 0, b) }
    }

    /** `list`: o notă cu liste imbricate; `headings`: niveluri → titluri; `notes`: câte o notă pentru fiecare nod de sus. */
    fun parse(xml: String, mode: String): List<INote> {
        val root = Markup.parse(xml, false)
        val body = root.first("body") ?: return emptyList()
        val title = root.first("head")?.child("title")?.content()?.trim().orEmpty().ifEmpty { "Outline" }
        val tops = body.children("outline")
        return when (mode) {
            "notes" -> tops.map { o ->
                val b = StringBuilder(); val t = o.attr("text").ifEmpty { o.attr("title") }.trim().ifEmpty { "Untitled" }
                b.append("# ").append(t).append("\n\n")
                val note = o.attr("_note").trim(); if (note.isNotEmpty()) b.append(note).append("\n\n")
                for (k in o.children("outline")) bullets(k, 0, b)
                INote(t, b.toString())
            }
            "headings" -> { val b = StringBuilder("# $title\n\n"); for (o in tops) headings(o, 2, b); listOf(INote(title, b.toString())) }
            else -> { val b = StringBuilder("# $title\n\n"); for (o in tops) bullets(o, 0, b); listOf(INote(title, b.toString())) }
        }
    }
}

object Csv {
    fun detect(text: String): Char {
        val first = text.lineSequence().firstOrNull { it.isNotBlank() } ?: return ','
        return listOf(',', ';', '\t', '|').maxByOrNull { d -> first.count { it == d } }?.takeIf { d -> first.contains(d) } ?: ','
    }

    fun parse(text: String, delim: Char = detect(text)): List<List<String>> {
        val rows = ArrayList<List<String>>(); var row = ArrayList<String>(); val cell = StringBuilder()
        var q = false; var i = 0
        val t = text.removePrefix("\uFEFF")
        fun endCell() { row.add(cell.toString()); cell.setLength(0) }
        fun endRow() { endCell(); if (!(row.size == 1 && row[0].isEmpty())) rows.add(row); row = ArrayList() }
        while (i < t.length) {
            val c = t[i]
            if (q) {
                if (c == '"') { if (i + 1 < t.length && t[i + 1] == '"') { cell.append('"'); i++ } else q = false } else cell.append(c)
            } else when {
                c == '"' && cell.isEmpty() -> q = true
                c == delim -> endCell()
                c == '\r' -> { if (i + 1 < t.length && t[i + 1] == '\n') i++; endRow() }
                c == '\n' -> endRow()
                else -> cell.append(c)
            }
            i++
        }
        if (cell.isNotEmpty() || row.isNotEmpty()) endRow()
        return rows
    }

    fun quote(s: String, delim: Char = ','): String = if (s.any { it == '"' || it == delim || it == '\n' || it == '\r' }) "\"" + s.replace("\"", "\"\"") + "\"" else s

    fun format(rows: List<List<String>>, delim: Char = ','): String = rows.joinToString("") { r -> r.joinToString(delim.toString()) { quote(it, delim) } + "\r\n" }

    /** `notes`: câte o notă pe rând (prima coloană sau [titleCol] = titlul); `table`: un tabel Markdown într-o singură notă. */
    fun import(text: String, mode: String, titleCol: String, bodyCol: String, name: String): List<INote> {
        val rows = parse(text)
        if (rows.size < 2) return emptyList()
        val head = rows[0].map { it.trim() }
        if (mode == "table") {
            fun cell(s: String) = s.replace("|", "\\|").replace(Regex("""\s*\n\s*"""), " ").trim()
            val b = StringBuilder("# $name\n\n| " + head.joinToString(" | ") { cell(it) } + " |\n|" + " --- |".repeat(head.size) + "\n")
            for (r in rows.drop(1)) b.append("| " + head.indices.joinToString(" | ") { cell(r.getOrElse(it) { "" }) } + " |\n")
            return listOf(INote(name, b.toString()))
        }
        val ti = head.indexOfFirst { it.equals(titleCol, true) }.let { if (it < 0) 0 else it }
        val bi = if (bodyCol.isBlank()) head.indexOfFirst { it.lowercase() in setOf("body", "content", "text", "notes", "description") } else head.indexOfFirst { it.equals(bodyCol, true) }
        return rows.drop(1).mapIndexed { n, r ->
            val title = r.getOrElse(ti) { "" }.trim().ifEmpty { "Row ${n + 1}" }
            val props = ArrayList<Pair<String, String>>()
            for (c in head.indices) {
                if (c == ti || c == bi) continue
                val v = r.getOrElse(c) { "" }.trim()
                if (v.isEmpty() || head[c].isEmpty()) continue
                val k = head[c].replace(Regex("""[:\n]"""), " ").trim()
                props.add(k to if (k.lowercase() == "tags") Props.list(v.split(Regex("""[,;]""")).map { it.trim().replace(' ', '-') }.filter { it.isNotEmpty() }) else Props.scalar(v.replace("\n", " ")))
            }
            INote(title, "# $title\n" + if (bi >= 0 && r.getOrElse(bi) { "" }.isNotBlank()) "\n" + r[bi].trim() + "\n" else "", props)
        }
    }
}

object Keep {
    private fun one(o: JSONObject, withTrashed: Boolean): INote? {
        if (o.optBoolean("isTrashed") && !withTrashed) return null
        var title = o.optString("title").trim()
        val body = StringBuilder()
        val text = o.optString("textContent")
        if (text.isNotBlank()) body.append(text.trim()).append('\n')
        val list = o.optJSONArray("listContent")
        if (list != null) { if (body.isNotEmpty()) body.append('\n'); for (i in 0 until list.length()) { val x = list.getJSONObject(i); body.append(if (x.optBoolean("isChecked")) "- [x] " else "- [ ] ").append(x.optString("text")).append('\n') } }
        val ann = o.optJSONArray("annotations")
        if (ann != null && ann.length() > 0) { body.append('\n'); for (i in 0 until ann.length()) { val a = ann.getJSONObject(i); val u = a.optString("url"); if (u.isNotEmpty()) body.append("- [").append(a.optString("title").ifEmpty { u }).append("](").append(u).append(")\n") } }
        if (title.isEmpty()) title = (text.ifBlank { list?.optJSONObject(0)?.optString("text").orEmpty() }).lineSequence().firstOrNull().orEmpty().trim().take(60).ifEmpty { "Keep" }
        val props = ArrayList<Pair<String, String>>()
        val c = o.optLong("createdTimestampUsec") / 1_000_000
        val u = o.optLong("userEditedTimestampUsec") / 1_000_000
        if (c > 0) props.add("created" to Iso.fromEpoch(c).first)
        if (u > 0) props.add("updated" to Iso.fromEpoch(u).first)
        val labels = o.optJSONArray("labels")
        if (labels != null && labels.length() > 0) props.add("tags" to Props.list((0 until labels.length()).map { labels.getJSONObject(it).optString("name").trim().replace(Regex("""\s+"""), "-") }.filter { it.isNotEmpty() }))
        if (o.optBoolean("isPinned")) props.add("pinned" to "true")
        if (o.optBoolean("isArchived")) props.add("archived" to "true")
        return INote(title, "# $title\n\n" + body.toString().trim(), props)
    }

    /** O notă (obiect) sau mai multe (listă); Google Takeout dă un fișier JSON pe notă. */
    fun parse(json: String, withTrashed: Boolean = false): List<INote> {
        val t = json.trim()
        return try {
            if (t.startsWith("[")) { val a = JSONArray(t); (0 until a.length()).mapNotNull { one(a.getJSONObject(it), withTrashed) } }
            else listOfNotNull(one(JSONObject(t), withTrashed))
        } catch (e: org.json.JSONException) { emptyList() }
    }
}

object DayOne {
    private fun unesc(s: String) = Regex("""\\([.!()\-\[\]#*_>+`{}|~])""").replace(s) { it.groupValues[1] }

    /** Intrări pe zile: (dată, text) — mai multe intrări în aceeași zi se unesc. */
    fun parse(json: String): List<Pair<String, String>> {
        val o = try { JSONObject(json.trim()) } catch (e: org.json.JSONException) { return emptyList() }
        val a = o.optJSONArray("entries") ?: return emptyList()
        val byDay = java.util.TreeMap<String, ArrayList<String>>()
        for (i in 0 until a.length()) {
            val e = a.getJSONObject(i)
            val (d, t) = Iso.parse(e.optString("creationDate"))
            if (d.isEmpty()) continue
            val b = StringBuilder()
            if (t.isNotEmpty()) b.append("**").append(t).append("**  ")
            val loc = e.optJSONObject("location")?.let { l -> listOf(l.optString("placeName"), l.optString("localityName")).filter { it.isNotBlank() }.joinToString(", ") }.orEmpty()
            if (loc.isNotEmpty()) b.append("📍 ").append(loc)
            b.append('\n')
            b.append(unesc(e.optString("text")).replace(Regex("""!\[]\(dayone-moment://[^)]*\)"""), "").trim())
            val tags = e.optJSONArray("tags")
            if (tags != null && tags.length() > 0) b.append("\n\n").append((0 until tags.length()).joinToString(" ") { "#" + tags.getString(it).replace(Regex("""\s+"""), "-") })
            byDay.getOrPut(d) { ArrayList() }.add(b.toString().trim())
        }
        return byDay.map { (d, l) -> d to l.joinToString("\n\n---\n\n") }
    }
}

/** todo.txt → sarcini în sintaxa cu emoji a modului Vault. */
object TodoTxt {
    fun convert(text: String): List<String> {
        val out = ArrayList<String>()
        for (raw in text.split("\n")) {
            var l = raw.trim(); if (l.isEmpty()) continue
            var done = false; var pri = ""; var doneDate = ""; var created = ""
            if (l.startsWith("x ")) { done = true; l = l.substring(2).trim(); Regex("""^(\d{4}-\d{2}-\d{2})\s+""").find(l)?.let { doneDate = it.groupValues[1]; l = l.substring(it.value.length) } }
            Regex("""^\(([A-Z])\)\s+""").find(l)?.let { pri = it.groupValues[1]; l = l.substring(it.value.length) }
            Regex("""^(\d{4}-\d{2}-\d{2})\s+""").find(l)?.let { created = it.groupValues[1]; l = l.substring(it.value.length) }
            var due = ""; var start = ""; var rec = ""
            val words = ArrayList<String>()
            for (w in l.split(Regex("""\s+"""))) {
                val kv = Regex("""^([A-Za-z]+):(\S+)$""").find(w)
                when {
                    kv != null && kv.groupValues[1] == "due" -> due = kv.groupValues[2]
                    kv != null && kv.groupValues[1] == "t" -> start = kv.groupValues[2]
                    kv != null && kv.groupValues[1] == "rec" -> rec = kv.groupValues[2]
                    w.startsWith("+") && w.length > 1 -> words.add("#" + w.substring(1))
                    w.startsWith("@") && w.length > 1 -> words.add("#" + w.substring(1))
                    else -> words.add(w)
                }
            }
            val b = StringBuilder(if (done) "- [x] " else "- [ ] ").append(words.joinToString(" "))
            when (pri) { "A" -> b.append(" ⏫"); "B" -> b.append(" 🔼"); "C", "" -> {}; "D" -> b.append(" 🔽"); else -> b.append(" ⏬") }
            if (rec.isNotEmpty()) Regex("""^(\+?)(\d+)([dwmy])$""").find(rec)?.let { b.append(" 🔁 every ").append(if (it.groupValues[2] == "1") "" else it.groupValues[2] + " ").append(when (it.groupValues[3]) { "d" -> "day"; "w" -> "week"; "m" -> "month"; else -> "year" }.let { u -> if (it.groupValues[2] == "1") u else u + "s" }) }
            if (created.isNotEmpty()) b.append(" ➕ ").append(created)
            if (start.isNotEmpty()) b.append(" 🛫 ").append(start)
            if (due.isNotEmpty()) b.append(" 📅 ").append(due)
            if (done && doneDate.isNotEmpty()) b.append(" ✅ ").append(doneDate)
            out.add(b.toString())
        }
        return out
    }
}

/** Un eveniment sau o sarcină dintr-un fișier iCalendar. */
class IcsItem(val kind: String, val summary: String, val date: String, val time: String, val endDate: String, val endTime: String, val place: String, val desc: String, val rrule: String, val status: String)

object Ics {
    fun unfold(text: String): List<String> {
        val out = ArrayList<String>()
        for (l in text.replace("\r\n", "\n").replace("\r", "\n").split("\n")) { if ((l.startsWith(" ") || l.startsWith("\t")) && out.isNotEmpty()) out[out.size - 1] = out.last() + l.substring(1) else out.add(l) }
        return out
    }

    private fun unesc(s: String) = s.replace("\\n", "\n").replace("\\N", "\n").replace("\\,", ",").replace("\\;", ";").replace("\\\\", "\\")

    private fun date(v: String): Pair<String, String> = Iso.compact(v)

    fun parse(text: String): List<IcsItem> {
        val out = ArrayList<IcsItem>()
        var kind = ""; var m = HashMap<String, String>()
        for (l in unfold(text)) {
            val u = l.trim()
            if (u.startsWith("BEGIN:VEVENT") || u.startsWith("BEGIN:VTODO")) { kind = if (u.endsWith("VEVENT")) "event" else "todo"; m = HashMap(); continue }
            if (u.startsWith("END:VEVENT") || u.startsWith("END:VTODO")) {
                val s = date(m["DTSTART"] ?: m["DUE"] ?: ""); val e = date(m["DTEND"] ?: m["DUE"] ?: "")
                out.add(IcsItem(kind, unesc(m["SUMMARY"] ?: ""), s.first, s.second, e.first, e.second, unesc(m["LOCATION"] ?: ""), unesc(m["DESCRIPTION"] ?: ""), m["RRULE"] ?: "", m["STATUS"] ?: "")); kind = ""; continue
            }
            if (kind.isEmpty()) continue
            val c = u.indexOf(':'); if (c < 0) continue
            val key = u.substring(0, c).substringBefore(';').uppercase()
            m.putIfAbsent(key, u.substring(c + 1))
        }
        return out
    }

    private fun d(x: String) = x.replace("-", "")

    private fun fold(l: String): String {
        val b = StringBuilder(); var n = 0
        for (cp in l.codePoints().toArray()) {
            val s = String(Character.toChars(cp)); val w = s.toByteArray(Charsets.UTF_8).size
            if (n + w > 74) { b.append("\r\n "); n = 1 }
            b.append(s); n += w
        }
        return b.toString()
    }

    private fun esc(s: String) = s.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")

    /** Evenimente (dată/dată sfârșit/oră/loc) și sarcini cu scadență → iCalendar. */
    fun build(events: List<Triple<String, String, String>>, todos: List<Triple<String, String, Boolean>>, today: String, name: String): String {
        val l = ArrayList<String>()
        l.add("BEGIN:VCALENDAR"); l.add("VERSION:2.0"); l.add("PRODID:-//MINDSTORM//Vault//EN"); l.add("CALSCALE:GREGORIAN"); l.add("X-WR-CALNAME:" + esc(name))
        events.forEachIndexed { i, (summary, start, endIn) ->
            val (sd, st) = Iso.parse(start); val (ed, et) = Iso.parse(endIn)
            l.add("BEGIN:VEVENT"); l.add("UID:ev$i-${Zip.crc32(summary.toByteArray()).toUInt().toString(16)}@mindstorm"); l.add("DTSTAMP:${d(today)}T000000Z")
            if (st.isEmpty()) { l.add("DTSTART;VALUE=DATE:${d(sd)}"); l.add("DTEND;VALUE=DATE:${d(DateX.addDays(ed.ifEmpty { sd }, 1))}") }
            else { l.add("DTSTART:${d(sd)}T${st.replace(":", "")}00"); l.add("DTEND:${d(ed.ifEmpty { sd })}T${(et.ifEmpty { st }).replace(":", "")}00") }
            l.add("SUMMARY:" + esc(summary)); l.add("END:VEVENT")
        }
        todos.forEachIndexed { i, (summary, due, done) ->
            l.add("BEGIN:VTODO"); l.add("UID:td$i-${Zip.crc32(summary.toByteArray()).toUInt().toString(16)}@mindstorm"); l.add("DTSTAMP:${d(today)}T000000Z")
            l.add("DUE;VALUE=DATE:${d(due)}"); l.add("SUMMARY:" + esc(summary)); l.add("STATUS:" + if (done) "COMPLETED" else "NEEDS-ACTION"); l.add("END:VTODO")
        }
        l.add("END:VCALENDAR")
        return l.joinToString("") { fold(it) + "\r\n" }
    }
}

object VCard {
    private fun unesc(s: String) = s.replace("\\n", "\n").replace("\\N", "\n").replace("\\,", ",").replace("\\;", ";").replace("\\\\", "\\")

    fun parse(text: String): List<INote> {
        val out = ArrayList<INote>()
        var cur: HashMap<String, MutableList<String>>? = null
        for (l in Ics.unfold(text)) {
            val u = l.trim()
            if (u.uppercase() == "BEGIN:VCARD") { cur = HashMap(); continue }
            if (u.uppercase() == "END:VCARD") {
                val m = cur ?: continue; cur = null
                val n = m["N"]?.firstOrNull()?.split(';')?.map { unesc(it).trim() }.orEmpty()
                val name = (m["FN"]?.firstOrNull()?.let { unesc(it).trim() } ?: "").ifEmpty { listOfNotNull(n.getOrNull(1), n.getOrNull(0)).filter { it.isNotEmpty() }.joinToString(" ") }.ifEmpty { m["ORG"]?.firstOrNull()?.let { unesc(it).replace(";", " ").trim() } ?: "Contact" }
                val props = ArrayList<Pair<String, String>>()
                fun add(k: String, vs: List<String>?, f: (String) -> String = { unesc(it).trim() }) { val x = vs?.map(f)?.filter { it.isNotEmpty() }; if (!x.isNullOrEmpty()) props.add(k to if (x.size == 1) Props.scalar(x[0]) else Props.list(x)) }
                add("phone", m["TEL"]); add("email", m["EMAIL"]); add("org", m["ORG"]) { unesc(it).replace(";", " ").trim() }; add("title", m["TITLE"])
                m["BDAY"]?.firstOrNull()?.let { b -> val x = Iso.compact(b.replace("-", "")); if (x.first.isNotEmpty()) props.add("birthday" to x.first) }
                add("address", m["ADR"]) { unesc(it).split(';').map { p -> p.trim() }.filter { p -> p.isNotEmpty() }.joinToString(", ") }; add("url", m["URL"])
                val cats = m["CATEGORIES"]?.flatMap { it.split(',') }?.map { unesc(it).trim().replace(' ', '-') }?.filter { it.isNotEmpty() }
                if (!cats.isNullOrEmpty()) props.add("tags" to Props.list(cats))
                val note = m["NOTE"]?.firstOrNull()?.let { unesc(it).trim() }.orEmpty()
                out.add(INote(name, "# $name\n" + if (note.isNotEmpty()) "\n$note\n" else "", props))
                continue
            }
            val m = cur ?: continue
            val c = u.indexOf(':'); if (c < 0) continue
            val key = u.substring(0, c).substringBefore(';').uppercase().substringAfterLast('.')
            m.getOrPut(key) { ArrayList() }.add(u.substring(c + 1))
        }
        return out
    }
}

/** Favoritele exportate de browsere (format Netscape) → dosare și legături. */
object Bookmarks {
    class Mark(val folder: List<String>, val title: String, val url: String, val added: String)

    fun parse(html: String): List<Mark> {
        val out = ArrayList<Mark>()
        fun walk(n: XNode, stack: List<String>) {
            var pending: String? = null
            for (k in n.kids) {
                when (k.name) {
                    "h3", "h1" -> pending = k.content().trim()
                    "a" -> if (k.attr("href").isNotEmpty() && !k.attr("href").startsWith("place:")) {
                        val ts = k.attr("add_date").toLongOrNull()
                        out.add(Mark(stack, k.content().replace(Regex("""\s+"""), " ").trim().ifEmpty { k.attr("href") }, k.attr("href"), if (ts != null && ts > 0) Iso.fromEpoch(ts).first else ""))
                    }
                    "dl" -> { walk(k, if (pending != null) stack + pending else stack); pending = null }
                    else -> if (!k.isText) walk(k, stack).also { if (k.name == "dt" && pending != null && k.first("h3") != null) pending = null }
                }
            }
        }
        walk(Markup.parse(html, true), emptyList())
        return out
    }
}
