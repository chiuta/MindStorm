package tf.trom.mindstorm.core.vault

import org.json.JSONArray
import org.json.JSONObject
import tf.trom.mindstorm.core.Importance
import tf.trom.mindstorm.core.Kind
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.Util
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

// ---- Canvas: formatul deschis JSON Canvas 1.0 (noduri și muchii) -------------------------------

data class CNode(
    val id: String, val type: String, val x: Int, val y: Int, val w: Int, val h: Int,
    val text: String = "", val file: String = "", val url: String = "", val label: String = "", val color: String = "",
)
data class CEdge(val id: String, val from: String, val to: String, val label: String = "", val color: String = "")
data class Canvas(val nodes: List<CNode>, val edges: List<CEdge>)

object CanvasIo {
    fun parse(json: String): Canvas {
        val o = JSONObject(json)
        val nodes = ArrayList<CNode>()
        o.optJSONArray("nodes")?.let { a ->
            for (i in 0 until a.length()) {
                val n = a.getJSONObject(i)
                nodes.add(CNode(n.getString("id"), n.getString("type"), n.optInt("x"), n.optInt("y"), n.optInt("width", 250), n.optInt("height", 60),
                    n.optString("text"), n.optString("file"), n.optString("url"), n.optString("label"), n.optString("color")))
            }
        }
        val edges = ArrayList<CEdge>()
        o.optJSONArray("edges")?.let { a ->
            for (i in 0 until a.length()) {
                val e = a.getJSONObject(i)
                edges.add(CEdge(e.getString("id"), e.getString("fromNode"), e.getString("toNode"), e.optString("label"), e.optString("color")))
            }
        }
        return Canvas(nodes, edges)
    }

    fun write(c: Canvas): String {
        val o = JSONObject()
        o.put("nodes", JSONArray().also { a ->
            for (n in c.nodes) a.put(JSONObject().apply {
                put("id", n.id); put("type", n.type); put("x", n.x); put("y", n.y); put("width", n.w); put("height", n.h)
                if (n.text.isNotEmpty()) put("text", n.text)
                if (n.file.isNotEmpty()) put("file", n.file)
                if (n.url.isNotEmpty()) put("url", n.url)
                if (n.label.isNotEmpty()) put("label", n.label)
                if (n.color.isNotEmpty()) put("color", n.color)
            })
        })
        o.put("edges", JSONArray().also { a ->
            for (e in c.edges) a.put(JSONObject().apply {
                put("id", e.id); put("fromNode", e.from); put("toNode", e.to)
                if (e.label.isNotEmpty()) put("label", e.label)
                if (e.color.isNotEmpty()) put("color", e.color)
            })
        })
        return o.toString(2)
    }

    /** Canvas din graful local al unei note: o coloană de note în jurul ei. */
    fun fromGraph(g: Graph, center: String): Canvas {
        val ids = g.nodes.mapIndexed { i, p -> p to "n$i" }.toMap()
        val others = g.nodes.filter { it != center }
        val nodes = ArrayList<CNode>()
        nodes.add(CNode(ids.getValue(center), "file", 0, 0, 320, 80, file = center))
        others.forEachIndexed { i, p -> nodes.add(CNode(ids.getValue(p), "file", 420, i * 120, 320, 80, file = p)) }
        return Canvas(nodes, g.edges.mapIndexed { i, e -> CEdge("e$i", ids.getValue(e.from), ids.getValue(e.to)) })
    }
}

// ---- Kanban în Markdown: `## Coloană` + `- [ ] card` -------------------------------------------

data class Column(val name: String, val cards: List<String>)

object Kanban {
    fun parse(text: String): List<Column> {
        val cols = ArrayList<Column>()
        var name: String? = null
        var cards = ArrayList<String>()
        for (l in Md.body(text).split("\n")) {
            val h = Regex("""^##\s+(.*)$""").matchEntire(l.trim())
            if (h != null) { name?.let { cols.add(Column(it, cards)) }; name = h.groupValues[1].trim(); cards = ArrayList(); continue }
            val c = Regex("""^[-*+]\s+(?:\[.]\s+)?(.*)$""").matchEntire(l.trim())
            if (c != null && name != null) cards.add(c.groupValues[1].trim())
        }
        name?.let { cols.add(Column(it, cards)) }
        return cols
    }

    fun write(cols: List<Column>, title: String = "Board"): String =
        "---\nkanban-plugin: board\n---\n\n# $title\n\n" + cols.joinToString("\n") { c -> "## ${c.name}\n\n" + c.cards.joinToString("") { "- [ ] $it\n" } }

    /** Pune coloanele înapoi în text: păstrează proprietățile și tot ce e înainte de prima secțiune `## `. */
    fun rewrite(text: String, cols: List<Column>): String {
        val lines = text.split("\n")
        val start = Md.frontmatter(text).second
        val idx = (start until lines.size).firstOrNull { lines[it].trim().startsWith("## ") } ?: lines.size
        val head = lines.subList(0, idx).joinToString("\n").trimEnd()
        return head + "\n\n" + cols.joinToString("\n") { c -> "## ${c.name}\n\n" + c.cards.joinToString("") { "- [ ] $it\n" } }
    }

    fun isBoard(text: String): Boolean = Md.frontmatter(text).first.containsKey("kanban-plugin")

    const val TEMPLATE = "---\nkanban-plugin: board\n---\n\n## To do\n\n## Doing\n\n## Done\n"

    fun move(cols: List<Column>, from: Int, card: Int, to: Int, at: Int = Int.MAX_VALUE): List<Column> {
        if (from !in cols.indices || to !in cols.indices || card !in cols[from].cards.indices) return cols
        val item = cols[from].cards[card]
        return cols.mapIndexed { i, c ->
            var l = c.cards
            if (i == from) l = l.filterIndexed { j, _ -> j != card }
            if (i == to) { val m = l.toMutableList(); m.add(at.coerceIn(0, m.size), item); l = m }
            Column(c.name, l)
        }
    }
}

// ---- Outliner (blocuri cu indentare, referințe ((id)), TODO/DOING/DONE, proprietăți::) ---------

data class Block(val text: String, val depth: Int, val id: String? = null) {
    val marker: String? get() = listOf("TODO", "DOING", "DONE", "LATER", "NOW", "WAIT", "CANCELED").firstOrNull { text.startsWith("$it ") }
}

object Outline {
    fun parse(text: String): List<Block> = Md.body(text).split("\n").mapNotNull { l ->
        val m = Regex("""^(\s*)[-*+]\s+(.*)$""").matchEntire(l.replace("\t", "  ")) ?: return@mapNotNull null
        val raw = m.groupValues[2]
        val id = Regex("""\sid:: ([A-Za-z0-9\-]+)\s*$""").find(raw)?.groupValues?.get(1) ?: Regex("""\s\^([A-Za-z0-9\-]+)\s*$""").find(raw)?.groupValues?.get(1)
        Block(raw.replace(Regex("""\s(id:: |\^)[A-Za-z0-9\-]+\s*$"""), ""), m.groupValues[1].length / 2, id)
    }

    fun write(b: List<Block>): String = b.joinToString("\n") { "  ".repeat(it.depth) + "- " + it.text + (it.id?.let { id -> " ^$id" } ?: "") } + "\n"

    /** Indentează blocul [i] (și copiii lui); nu poate depăși copilul blocului de mai sus. */
    fun indent(b: List<Block>, i: Int): List<Block> {
        if (i <= 0 || i >= b.size || b[i].depth > b[i - 1].depth) return b
        return shift(b, i, +1)
    }

    fun outdent(b: List<Block>, i: Int): List<Block> = if (i !in b.indices || b[i].depth == 0) b else shift(b, i, -1)

    private fun shift(b: List<Block>, i: Int, d: Int): List<Block> {
        var end = i + 1
        while (end < b.size && b[end].depth > b[i].depth) end++
        return b.mapIndexed { j, x -> if (j in i until end) x.copy(depth = x.depth + d) else x }
    }

    /** Mută blocul cu subarborele lui în sus (-1) sau în jos (+1) printre frații săi. */
    fun move(b: List<Block>, i: Int, dir: Int): List<Block> {
        if (i !in b.indices) return b
        fun end(k: Int): Int { var e = k + 1; while (e < b.size && b[e].depth > b[k].depth) e++; return e }
        val e = end(i)
        val me = b.subList(i, e)
        if (dir < 0) {
            var p = i - 1
            while (p >= 0 && b[p].depth > b[i].depth) p--
            if (p < 0 || b[p].depth < b[i].depth) return b
            return b.subList(0, p) + me + b.subList(p, i) + b.subList(e, b.size)
        }
        if (e >= b.size || b[e].depth < b[i].depth) return b
        val ne = end(e)
        return b.subList(0, i) + b.subList(e, ne) + me + b.subList(ne, b.size)
    }

    /** Textul blocului referit de ((id)) în vault. */
    fun resolveRef(v: Vault, id: String): String? = v.paths.firstNotNullOfOrNull { p -> parse(v.text(p) ?: "").firstOrNull { it.id == id }?.text }

    fun cycle(marker: String?): String? = when (marker) { null -> "TODO"; "TODO" -> "DOING"; "DOING" -> "DONE"; else -> null }
}

/** Operații pe liniile unui text cu liste (pentru butoanele editorului): fiecare întoarce (text nou, linia nouă). */
object LineOps {
    private fun depth(l: String): Int { var d = 0; for (c in l) { if (c == ' ') d++ else if (c == '\t') d += 2 else break }; return d }

    private fun end(lines: List<String>, i: Int): Int {
        var e = i + 1
        while (e < lines.size && lines[e].isNotBlank() && depth(lines[e]) > depth(lines[i])) e++
        return e
    }

    private fun out(lines: List<String>, line: Int) = lines.joinToString("\n") to line

    fun indent(text: String, line: Int): Pair<String, Int> {
        val l = text.split("\n")
        if (line <= 0 || line >= l.size || l[line].isBlank() || l[line - 1].isBlank()) return text to line
        val e = end(l, line)
        return out(l.mapIndexed { j, x -> if (j in line until e) "  $x" else x }, line)
    }

    fun outdent(text: String, line: Int): Pair<String, Int> {
        val l = text.split("\n")
        if (line !in l.indices || depth(l[line]) == 0) return text to line
        val e = end(l, line)
        return out(l.mapIndexed { j, x -> if (j in line until e) x.removePrefix("  ").let { y -> if (y.length == x.length && x.startsWith("\t")) x.substring(1) else y } else x }, line)
    }

    fun move(text: String, line: Int, dir: Int): Pair<String, Int> {
        val l = text.split("\n")
        if (line !in l.indices || l[line].isBlank()) return text to line
        val e = end(l, line)
        val me = l.subList(line, e)
        if (dir < 0) {
            var p = line - 1
            while (p >= 0 && l[p].isNotBlank() && depth(l[p]) > depth(l[line])) p--
            if (p < 0 || l[p].isBlank() || depth(l[p]) < depth(l[line])) return text to line
            return out(l.subList(0, p) + me + l.subList(p, line) + l.subList(e, l.size), p)
        }
        if (e >= l.size || l[e].isBlank() || depth(l[e]) < depth(l[line])) return text to line
        val ne = end(l, e)
        return out(l.subList(0, line) + l.subList(e, ne) + me + l.subList(ne, l.size), line + (ne - e))
    }

    /** Bifează ciclic: nimic -> TODO -> DOING -> DONE -> nimic, pe o linie de listă. */
    fun cycleTodo(text: String, line: Int): Pair<String, Int> {
        val l = text.split("\n").toMutableList()
        if (line !in l.indices) return text to line
        val m = Regex("""^(\s*(?:[-*+]\s+)?)(TODO|DOING|DONE) (.*)$""").matchEntire(l[line])
        l[line] = if (m != null) {
            val next = Outline.cycle(m.groupValues[2])
            m.groupValues[1] + (if (next != null) "$next " else "") + m.groupValues[3]
        } else {
            val b = Regex("""^(\s*[-*+]\s+)(.*)$""").matchEntire(l[line])
            if (b != null) b.groupValues[1] + "TODO " + b.groupValues[2] else "- TODO " + l[line].trimStart()
        }
        return out(l, line)
    }

    /** Numărul liniei (de la 0) în care se află cursorul. */
    fun lineAt(text: String, cursor: Int): Int = text.substring(0, cursor.coerceIn(0, text.length)).count { it == '\n' }

    /** Poziția de început a liniei [line]. */
    fun offsetOf(text: String, line: Int): Int {
        var off = 0
        val l = text.split("\n")
        for (j in 0 until line.coerceIn(0, l.size)) off += l[j].length + 1
        return off.coerceAtMost(text.length)
    }
}

// ---- Flashcards cu repetare spațiată (SM-2) ---------------------------------------------------

data class Card(val path: String, val front: String, val back: String)
data class Sched(val interval: Int, val ease: Double, val reps: Int)

object Cards {
    /** `Întrebare::Răspuns` pe o linie, sau `{{c1::ascuns}}` (cloze). */
    fun extract(path: String, text: String): List<Card> {
        val out = ArrayList<Card>()
        for (l in Md.mask(Md.body(text)).split("\n")) {
            val line = l.trim().removePrefix("- ").trim()
            if (line.contains("::") && !line.startsWith("id::") && !Regex("""\{\{c\d+::""").containsMatchIn(line) && !line.contains("[[")) {
                val (q, a) = line.split("::", limit = 2)
                if (q.isNotBlank() && a.isNotBlank()) out.add(Card(path, q.trim(), a.trim()))
            }
            for (m in Regex("""\{\{c\d+::([^}]+)}}""").findAll(line)) {
                out.add(Card(path, line.replace(m.value, "[…]").replace(Regex("""\{\{c\d+::([^}]+)}}"""), "$1"), m.groupValues[1]))
            }
        }
        return out
    }

    /** SM-2: [q] de la 0 (am uitat) la 5 (perfect). */
    fun review(s: Sched, q: Int): Sched {
        if (q < 3) return Sched(1, s.ease, 0)
        val ease = (s.ease + 0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)).coerceAtLeast(1.3)
        val interval = when (s.reps) { 0 -> 1; 1 -> 6; else -> Math.round(s.interval * ease).toInt() }
        return Sched(interval, ease, s.reps + 1)
    }
}

// ---- Sesiune MINDSTORM -> notă de ședință în vault -------------------------------------------

object MeetingNote {
    fun path(s: Session, folder: String = "Meetings"): String {
        val safe = s.title.ifBlank { "Meeting" }.replace(Regex("""[\\/:*?"<>|#^\[\]]"""), " ").trim()
        return folder.trimEnd('/') + "/" + Util.isoDate(s.createdAt) + " " + safe + ".md"
    }

    /** Participanții devin legături [[Nume]]; deciziile, acțiunile și ideile importante primesc secțiuni. */
    fun render(s: Session): String {
        val sb = StringBuilder()
        sb.append("---\ntype: meeting\ndate: ").append(Util.isoDate(s.createdAt)).append('\n')
        if (s.place.isNotBlank()) sb.append("place: ").append(s.place).append('\n')
        if (s.participants.isNotEmpty()) sb.append("participants: [").append(s.participants.joinToString(", ") { "\"[[${it.name}]]\"" }).append("]\n")
        sb.append("lang: ").append(s.lang).append("\ntags: [meeting]\n---\n\n# ").append(s.title.ifBlank { "Meeting" }).append("\n\n")
        val dec = s.notes.filter { it.kind == Kind.DECISION }
        val act = s.notes.filter { it.kind == Kind.ACTION }
        if (dec.isNotEmpty()) { sb.append("## Decisions\n\n"); dec.forEach { sb.append("- ").append(it.text).append('\n') }; sb.append('\n') }
        if (act.isNotEmpty()) {
            sb.append("## Actions\n\n")
            act.forEach { n -> sb.append("- [ ] ").append(n.text); s.speakerName(n.speakerId)?.let { sb.append(" [[").append(it).append("]]") }; sb.append('\n') }
            sb.append('\n')
        }
        val imp = s.notes.filter { it.importance != Importance.NONE && it.kind == Kind.NOTE }.sortedBy { it.importance.rank }
        if (imp.isNotEmpty()) { sb.append("## Key ideas\n\n"); imp.forEach { sb.append("- ").append(it.text).append(" #").append(it.importance.key).append('\n') }; sb.append('\n') }
        sb.append("## Notes\n\n")
        s.notes.sortedBy { it.atMs }.forEach { n ->
            sb.append("- ").append(Util.clock(n.atMs)).append(' ')
            s.speakerName(n.speakerId)?.let { sb.append("**").append(it).append(":** ") }
            sb.append(n.text).append('\n')
        }
        return sb.toString()
    }
}

// ---- Randare HTML (previzualizare și export „publicare") ---------------------------------------

object Html {
    fun esc(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

    private fun inline(s: String, v: Vault?, from: String?): String {
        var t = esc(s)
        t = Regex("""`([^`]+)`""").replace(t) { "<code>${it.groupValues[1]}</code>" }
        t = Regex("""\*\*([^*]+)\*\*""").replace(t) { "<strong>${it.groupValues[1]}</strong>" }
        t = Regex("""(?<![*\w])\*([^*\n]+)\*(?![*\w])""").replace(t) { "<em>${it.groupValues[1]}</em>" }
        t = Regex("""~~([^~]+)~~""").replace(t) { "<del>${it.groupValues[1]}</del>" }
        t = Regex("""==([^=]+)==""").replace(t) { "<mark>${it.groupValues[1]}</mark>" }
        t = Regex("""%%.*?%%""").replace(t, "")
        t = Regex("""\[\[([^\]|#^]*)(?:[#^][^\]|]*)?(?:\|([^\]]*))?]]""").replace(t) {
            val target = it.groupValues[1].trim(); val label = it.groupValues[2].ifBlank { target }
            val ok = v == null || v.resolve(target, from) != null
            if (target.isEmpty()) label else "<a class=\"${if (ok) "wl" else "wl missing"}\" href=\"${esc(target.replace(' ', '-'))}.html\">${label}</a>"
        }
        t = Regex("""\[([^\]]+)]\((https?://[^)\s]+)\)""").replace(t) { "<a href=\"${it.groupValues[2]}\">${it.groupValues[1]}</a>" }
        t = Regex("""(?<![\w/&])#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)""").replace(t) { "<span class=\"tag\">#${it.groupValues[1]}</span>" }
        return t
    }

    fun render(text: String, vault: Vault? = null, path: String? = null): String {
        val out = StringBuilder()
        var inList = false
        var inCode = false
        var callout = false
        fun closeList() { if (inList) { out.append("</ul>\n"); inList = false } }
        fun closeCallout() { if (callout) { out.append("</div>\n"); callout = false } }
        for (l in Md.body(text).split("\n")) {
            if (l.trimStart().startsWith("```")) { closeList(); out.append(if (inCode) "</pre>\n" else "<pre>"); inCode = !inCode; continue }
            if (inCode) { out.append(esc(l)).append('\n'); continue }
            val cm = Regex("""^>\s*\[!(\w+)][+-]?\s*(.*)$""").matchEntire(l)
            if (cm != null) { closeList(); closeCallout(); callout = true; out.append("<div class=\"callout ${esc(cm.groupValues[1].lowercase())}\"><strong>${inline(cm.groupValues[2].ifBlank { cm.groupValues[1] }, vault, path)}</strong>\n"); continue }
            if (callout && l.startsWith(">")) { out.append("<p>").append(inline(l.removePrefix(">").trim(), vault, path)).append("</p>\n"); continue }
            closeCallout()
            val h = Regex("""^(#{1,6})\s+(.*)$""").matchEntire(l)
            val t = Regex("""^\s*[-*+]\s+\[(.)]\s+(.*)$""").matchEntire(l)
            val li = Regex("""^\s*[-*+]\s+(.*)$""").matchEntire(l)
            when {
                h != null -> { closeList(); out.append("<h${h.groupValues[1].length}>").append(inline(h.groupValues[2], vault, path)).append("</h${h.groupValues[1].length}>\n") }
                t != null -> { if (!inList) { out.append("<ul>\n"); inList = true }; out.append("<li class=\"task\"><input type=\"checkbox\" disabled").append(if (t.groupValues[1] != " ") " checked" else "").append("> ").append(inline(t.groupValues[2], vault, path)).append("</li>\n") }
                li != null -> { if (!inList) { out.append("<ul>\n"); inList = true }; out.append("<li>").append(inline(li.groupValues[1], vault, path)).append("</li>\n") }
                l.isBlank() -> closeList()
                l.trim() == "---" -> { closeList(); out.append("<hr>\n") }
                else -> { closeList(); out.append("<p>").append(inline(l, vault, path)).append("</p>\n") }
            }
        }
        closeList(); closeCallout()
        if (inCode) out.append("</pre>\n")
        return out.toString()
    }

    /** Site static din tot vault-ul: o pagină pe notă + index. */
    fun site(v: Vault): Map<String, String> {
        val pages = LinkedHashMap<String, String>()
        val css = "<style>body{font:16px/1.6 system-ui;max-width:42rem;margin:2rem auto;padding:0 1rem}.wl{color:#5e35b1}.missing{color:#b00020}.tag{color:#00796b}.callout{border-left:4px solid #5e35b1;padding:.2rem 1rem;background:#f3effa}pre{background:#f5f5f5;padding:.8rem;overflow:auto}</style>"
        for (p in v.paths) {
            val name = Md.baseName(p).replace(' ', '-') + ".html"
            val bl = v.backlinks(p)
            val back = if (bl.isEmpty()) "" else "<hr><h4>Backlinks</h4><ul>" + bl.map { it.from }.distinct().joinToString("") { "<li><a href=\"${esc(Md.baseName(it).replace(' ', '-'))}.html\">${esc(Md.baseName(it))}</a></li>" } + "</ul>"
            pages[name] = "<!doctype html><meta charset=utf-8><title>${esc(Md.baseName(p))}</title>$css" + render(v.text(p) ?: "", v, p) + back
        }
        pages["index.html"] = "<!doctype html><meta charset=utf-8><title>Vault</title>$css<h1>Vault</h1><ul>" + v.paths.joinToString("") { "<li><a href=\"${esc(Md.baseName(it).replace(' ', '-'))}.html\">${esc(Md.baseName(it))}</a></li>" } + "</ul>"
        return pages
    }
}

// ---- Stocare pe disc și arhivă .zip -------------------------------------------------------------

object VaultStore {
    fun load(dir: File): Vault {
        val v = Vault()
        if (!dir.isDirectory) return v
        val root = dir.canonicalFile
        root.walkTopDown().filter { it.isFile && it.extension.equals("md", true) && (!it.relativeTo(root).path.startsWith(".") || it.relativeTo(root).path.startsWith(".history")) }.forEach {
            v.put(it.relativeTo(root).path.replace(File.separatorChar, '/'), it.readText())
        }
        return v
    }

    /** Scrie o notă; refuză căile care ies din vault (`..`, căi absolute). */
    fun save(dir: File, path: String, text: String) {
        val f = safe(dir, path)
        f.parentFile?.mkdirs()
        f.writeText(text)
    }

    fun delete(dir: File, path: String) { safe(dir, path).delete() }

    fun safe(dir: File, path: String): File {
        require(!path.startsWith("/") && !path.split('/').contains("..")) { "cale nepermisă" }
        val f = File(dir, path).canonicalFile
        require(f.path.startsWith(dir.canonicalPath + File.separator)) { "cale în afara vault-ului" }
        return f
    }

    fun zip(v: Vault): ByteArray {
        val bo = ByteArrayOutputStream()
        ZipOutputStream(bo).use { z ->
            for (p in v.paths) { z.putNextEntry(ZipEntry(p)); z.write((v.text(p) ?: "").toByteArray()); z.closeEntry() }
        }
        return bo.toByteArray()
    }

    /** Citește o arhivă (de ex. un vault Obsidian arhivat); ignoră `.obsidian/`, fișierele ascunse și căile periculoase. */
    fun unzip(data: ByteArray): Vault {
        val v = Vault()
        ZipInputStream(ByteArrayInputStream(data)).use { z ->
            while (true) {
                val e = z.nextEntry ?: break
                val name = e.name.replace('\\', '/')
                if (e.isDirectory || !name.endsWith(".md", true) || name.startsWith("/") || name.split('/').any { it == ".." || it.startsWith(".") }) continue
                v.put(name, z.readBytes().toString(Charsets.UTF_8))
            }
        }
        return v
    }
}
