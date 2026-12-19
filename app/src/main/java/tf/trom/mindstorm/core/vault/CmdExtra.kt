package tf.trom.mindstorm.core.vault

/** Coduri scurte pentru emoji, cu numele obișnuite (`:smile:`, `:+1:`, `:tada:`). */
object Emoji {
    private const val V = "\uFE0F"

    val table: Map<String, String> = linkedMapOf(
        // fețe
        "smile" to "😄", "grinning" to "😀", "smiley" to "😃", "laughing" to "😆", "joy" to "😂", "sweat_smile" to "😅",
        "slightly_smiling_face" to "🙂", "upside_down_face" to "🙃", "wink" to "😉", "blush" to "😊", "innocent" to "😇",
        "heart_eyes" to "😍", "kissing_heart" to "😘", "sunglasses" to "😎", "nerd_face" to "🤓", "partying_face" to "🥳",
        "thinking" to "🤔", "neutral_face" to "😐", "expressionless" to "😑", "unamused" to "😒", "roll_eyes" to "🙄",
        "relieved" to "😌", "sleeping" to "😴", "confused" to "😕", "worried" to "😟", "disappointed" to "😞",
        "flushed" to "😳", "cry" to "😢", "sob" to "😭", "angry" to "😠", "rage" to "😡", "scream" to "😱",
        "hugs" to "🤗", "zany_face" to "🤪", "exploding_head" to "🤯", "skull" to "💀", "ghost" to "👻", "robot" to "🤖",
        // gesturi
        "thumbsup" to "👍", "+1" to "👍", "thumbsdown" to "👎", "-1" to "👎", "clap" to "👏", "pray" to "🙏", "ok_hand" to "👌",
        "wave" to "👋", "raised_hands" to "🙌", "muscle" to "💪", "point_right" to "👉", "point_left" to "👈",
        "point_down" to "👇", "point_up" to "☝$V", "v" to "✌$V", "crossed_fingers" to "🤞", "handshake" to "🤝", "fist" to "👊",
        "eyes" to "👀", "brain" to "🧠",
        // inimi, scântei, sărbători
        "heart" to "❤$V", "orange_heart" to "🧡", "yellow_heart" to "💛", "green_heart" to "💚", "blue_heart" to "💙",
        "purple_heart" to "💜", "black_heart" to "🖤", "broken_heart" to "💔", "sparkling_heart" to "💖", "100" to "💯",
        "fire" to "🔥", "star" to "⭐", "star2" to "🌟", "sparkles" to "✨", "zap" to "⚡", "boom" to "💥", "tada" to "🎉",
        "confetti_ball" to "🎊", "balloon" to "🎈", "gift" to "🎁", "trophy" to "🏆", "crown" to "👑", "gem" to "💎",
        "rocket" to "🚀", "bulb" to "💡", "dart" to "🎯", "art" to "🎨", "musical_note" to "🎵", "video_game" to "🎮",
        // simboluri
        "white_check_mark" to "✅", "heavy_check_mark" to "✔$V", "x" to "❌", "warning" to "⚠$V", "no_entry" to "⛔",
        "question" to "❓", "exclamation" to "❗", "bangbang" to "‼$V", "information_source" to "ℹ$V",
        "arrow_right" to "➡$V", "arrow_left" to "⬅$V", "arrow_up" to "⬆$V", "arrow_down" to "⬇$V", "repeat" to "🔁",
        "recycle" to "♻$V", "heavy_plus_sign" to "➕", "heavy_minus_sign" to "➖", "red_circle" to "🔴",
        "large_blue_circle" to "🔵", "green_circle" to "🟢", "yellow_circle" to "🟡", "orange_circle" to "🟠",
        "purple_circle" to "🟣", "black_circle" to "⚫", "white_circle" to "⚪", "new" to "🆕", "free" to "🆓", "ok" to "🆗", "sos" to "🆘",
        // obiecte și birou
        "memo" to "📝", "pencil2" to "✏$V", "book" to "📖", "books" to "📚", "notebook" to "📓", "bookmark" to "🔖",
        "calendar" to "📅", "date" to "📆", "pushpin" to "📌", "paperclip" to "📎", "link" to "🔗", "lock" to "🔒",
        "unlock" to "🔓", "key" to "🔑", "bell" to "🔔", "mag" to "🔍", "hourglass" to "⌛", "alarm_clock" to "⏰",
        "email" to "📧", "envelope" to "✉$V", "phone" to "☎$V", "iphone" to "📱", "computer" to "💻", "bug" to "🐛",
        "wrench" to "🔧", "hammer" to "🔨", "gear" to "⚙$V", "package" to "📦", "briefcase" to "💼", "file_folder" to "📁",
        "open_file_folder" to "📂", "page_facing_up" to "📄", "clipboard" to "📋", "scissors" to "✂$V", "wastebasket" to "🗑$V",
        "bar_chart" to "📊", "chart_with_upwards_trend" to "📈", "chart_with_downwards_trend" to "📉", "moneybag" to "💰",
        "credit_card" to "💳", "microphone" to "🎤", "headphones" to "🎧", "camera" to "📷", "movie_camera" to "🎥",
        "battery" to "🔋", "telescope" to "🔭", "microscope" to "🔬", "dna" to "🧬", "test_tube" to "🧪", "pill" to "💊",
        "magnet" to "🧲", "jigsaw" to "🧩", "shield" to "🛡$V",
        // natură, hrană, locuri
        "sunny" to "☀$V", "cloud" to "☁$V", "umbrella" to "☔", "snowflake" to "❄$V", "rainbow" to "🌈",
        "earth_africa" to "🌍", "earth_americas" to "🌎", "globe_with_meridians" to "🌐", "moon" to "🌙", "seedling" to "🌱",
        "evergreen_tree" to "🌲", "deciduous_tree" to "🌳", "fallen_leaf" to "🍂", "cherry_blossom" to "🌸", "rose" to "🌹",
        "sunflower" to "🌻", "mushroom" to "🍄", "dog" to "🐶", "cat" to "🐱", "bee" to "🐝", "butterfly" to "🦋",
        "coffee" to "☕", "tea" to "🍵", "beer" to "🍺", "pizza" to "🍕", "apple" to "🍎", "cake" to "🍰", "hamburger" to "🍔",
        "car" to "🚗", "airplane" to "✈$V", "train" to "🚆", "bike" to "🚲", "ship" to "🚢", "house" to "🏠", "office" to "🏢",
        "school" to "🏫", "hospital" to "🏥",
    )

    private val code = Regex(""":([a-z0-9_+\-]{1,32}):""")

    /** Înlocuiește codurile cunoscute; blocurile de cod și textul între `backticks` rămân neatinse. Întoarce (text, câte). */
    fun replace(text: String): Pair<String, Int> {
        var n = 0
        var fence = false
        val out = text.split("\n").map { line ->
            val t = line.trimStart()
            if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; line }
            else if (fence) line
            else {
                val parts = line.split("`")
                parts.mapIndexed { i, s ->
                    if (i % 2 == 1 && i < parts.size - 1) s
                    else code.replace(s) { m -> table[m.groupValues[1]]?.also { n++ } ?: m.value }
                }.joinToString("`")
            }
        }
        return out.joinToString("\n") to n
    }

    /** Numele care conțin [q], cele care încep cu [q] întâi. */
    fun find(q: String): List<String> {
        val s = q.trim().trim(':').lowercase()
        if (s.isEmpty()) return emptyList()
        return table.keys.filter { it.contains(s) }.sortedWith(compareBy({ if (it.startsWith(s)) 0 else 1 }, { it }))
    }
}

/** Căutare și înlocuire în text: literal sau expresie regulată, cu o limită de timp pentru tipare scrise prost. */
object FindReplace {
    class Bad : Exception()

    private class Timed(private val s: String) : CharSequence {
        private val t0 = System.nanoTime()
        private var n = 0
        override val length: Int get() = s.length
        override fun get(index: Int): Char {
            if ((++n and 0x3FFF) == 0 && System.nanoTime() - t0 > 2_000_000_000L) throw IllegalStateException("timeout")
            return s[index]
        }
        override fun subSequence(startIndex: Int, endIndex: Int): CharSequence = s.subSequence(startIndex, endIndex)
        override fun toString(): String = s
    }

    fun regex(find: String, regex: Boolean, matchCase: Boolean): Regex {
        if (find.isEmpty()) throw Bad()
        return try { Regex(if (regex) find else Regex.escape(find), if (matchCase) emptySet() else setOf(RegexOption.IGNORE_CASE)) } catch (e: Exception) { throw Bad() }
    }

    /** (text nou, număr de înlocuiri). În modul literal, [with] se pune întocmai; în modul regex, `$1` și `${nume}` se înțeleg. */
    fun apply(text: String, rx: Regex, with: String, literal: Boolean): Pair<String, Int> {
        return try {
            val n = rx.findAll(Timed(text)).count()
            if (n == 0) text to 0 else rx.replace(Timed(text), if (literal) Regex.escapeReplacement(with) else with) to n
        } catch (e: Bad) { throw e } catch (e: Exception) { throw Bad() }
    }

    /** Linia în care e prima potrivire, scurtată. */
    fun excerpt(text: String, rx: Regex): String {
        val m = try { rx.find(Timed(text)) } catch (e: Exception) { null } ?: return ""
        val a = text.lastIndexOf('\n', m.range.first - 1) + 1
        val b = text.indexOf('\n', m.range.first).let { if (it < 0) text.length else it }
        val s = text.substring(a, b).trim()
        return if (s.length > 90) s.take(89) + "…" else s
    }
}

/** Adrese web din vault. */
object Urls {
    private val url = Regex("""https?://[^\s<>"'`\]\[(){}|\\^]+""")
    private val tail = Regex("""[.,;:!?*_~'"»”’)]+$""")

    class Use(val url: String, val path: String)

    fun host(u: String): String = u.substringAfter("://").substringBefore('/').substringBefore('?').substringBefore('#').substringBefore(':').removePrefix("www.").lowercase()

    /** Adresele dintr-un text, fără cele din blocurile de cod. */
    fun inText(text: String): List<String> {
        val out = ArrayList<String>()
        var fence = false
        for (line in text.split("\n")) {
            val t = line.trimStart()
            if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; continue }
            if (fence) continue
            for (m in url.findAll(line)) {
                val u = m.value.replace(tail, "")
                if (host(u).contains('.')) out.add(u)
            }
        }
        return out
    }

    fun all(v: Vault): List<Use> = v.paths.flatMap { p -> inText(v.text(p) ?: "").map { Use(it, p) } }
}

/** Câte sarcini sunt făcute din cele care contează (cele anulate nu se numără). */
object Progress {
    class P(val done: Int, val total: Int) {
        val pct: Int get() = if (total == 0) 0 else Math.round(done * 100.0 / total).toInt()
    }

    fun bar(p: P, width: Int = 10): String {
        val full = if (p.total == 0) 0 else Math.round(p.done * width.toDouble() / p.total).toInt().coerceIn(0, width)
        return "▰".repeat(full) + "▱".repeat(width - full)
    }

    fun line(p: P): String = bar(p) + " " + p.done + "/" + p.total + " (" + p.pct + "%)"

    /** Sarcinile din liniile [from, to) ale textului. */
    fun count(text: String, from: Int = 0, to: Int = Int.MAX_VALUE): P {
        var done = 0
        var total = 0
        var fence = false
        val lines = text.split("\n")
        for ((i, raw) in lines.withIndex()) {
            val t = raw.trimStart()
            if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; continue }
            if (fence || i < from || i >= to) continue
            val x = TaskParse.parse("", i, raw, "") ?: continue
            if (x.isCancelled) continue
            total++
            if (x.isDone) done++
        }
        return P(done, total)
    }

    /** Liniile secțiunii în care e linia [line]: de la cel mai apropiat titlu de deasupra până la următorul titlu de același nivel sau mai sus. */
    fun section(text: String, line: Int): Pair<Int, Int> {
        val lines = text.split("\n")
        val head = Regex("""^(#{1,6})\s""")
        var start = -1
        var lvl = 0
        var fence = false
        for (i in 0..minOf(line, lines.size - 1)) {
            val t = lines[i].trimStart()
            if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; continue }
            if (fence) continue
            head.find(lines[i])?.let { start = i; lvl = it.groupValues[1].length }
        }
        if (start < 0) return 0 to lines.size
        fence = false
        for (i in start + 1 until lines.size) {
            val t = lines[i].trimStart()
            if (t.startsWith("```") || t.startsWith("~~~")) { fence = !fence; continue }
            if (fence) continue
            val m = head.find(lines[i])
            if (m != null && m.groupValues[1].length <= lvl) return start to i
        }
        return start to lines.size
    }
}

/** Export pentru Anki: text separat prin tabulator, cu antete pe care Anki le înțelege. */
object AnkiExport {
    private fun cell(s: String): String {
        val e = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\t", " ")
        return e.replace(Regex("""\*\*(.+?)\*\*"""), "<b>$1</b>").replace("\n", "<br>")
    }

    fun tsv(cards: List<Flash>): String {
        val sb = StringBuilder("#separator:tab\n#html:true\n#tags column:3\n")
        for (c in cards) sb.append(cell(c.front)).append('\t').append(cell(c.back)).append('\t').append(c.deck.replace(' ', '_')).append('\n')
        return sb.toString()
    }
}

/** Funcții în plus: înlocuire, comparare de note, export Anki, emoji, adrese web, progresul sarcinilor, totaluri în tabele. */
object CmdExtra {
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private val YESNO = listOf("no", "yes")
    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }
    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()
    private fun raw(a: Map<String, String>, k: String): String = a[k] ?: ""

    private val replaceNoteParams: (Ctx) -> List<Param> = { listOf(Param("find"), Param("replace"), Param("regex", "no", YESNO), Param("case", "no", YESNO)) }
    private val replaceVaultParams: (Ctx) -> List<Param> = { listOf(Param("find"), Param("replace"), Param("regex", "no", YESNO), Param("case", "no", YESNO), Param("folder")) }

    private fun rx(a: Map<String, String>): Regex = FindReplace.regex(raw(a, "find"), arg(a, "regex") == "yes", arg(a, "case") == "yes")

    private fun inFolder(p: String, folder: String): Boolean {
        val f = folder.trim().trim('/')
        return f.isEmpty() || p.startsWith("$f/")
    }

    private fun d(x: Double): String = Fields.show(Math.round(x * 1_000_000.0) / 1_000_000.0)

    fun add(l: MutableList<Cmd>) {
        // ---- înlocuire ----
        note(l, "replace_note", "replace", replaceNoteParams) { c, a ->
            if (raw(a, "find").isEmpty()) return@note Out.Fail("@m_no_find")
            try {
                val r = rx(a)
                val sel = c.s != c.e
                val part = if (sel) c.text.substring(c.s, c.e) else c.text
                val (nt, n) = FindReplace.apply(part, r, raw(a, "replace"), arg(a, "regex") != "yes")
                if (n == 0) Out.Fail("@m_nothing_changed")
                else if (sel) Out.Edit(c.text.substring(0, c.s) + nt + c.text.substring(c.e), c.s, c.s + nt.length)
                else Out.Edit(nt, minOf(c.s, nt.length), minOf(c.e, nt.length))
            } catch (e: FindReplace.Bad) { Out.Fail("@m_bad_pattern") }
        }

        glob(l, "replace_preview", "replace", replaceVaultParams) { c, a ->
            if (raw(a, "find").isEmpty()) return@glob Out.Fail("@m_no_find")
            try {
                val r = rx(a)
                val rows = ArrayList<RItem>()
                var total = 0
                for (p in c.vault.paths) {
                    if (!inFolder(p, arg(a, "folder"))) continue
                    val t = c.vault.text(p) ?: continue
                    val (_, n) = FindReplace.apply(t, r, raw(a, "replace"), arg(a, "regex") != "yes")
                    if (n == 0) continue
                    total += n
                    rows.add(RItem(p.removeSuffix(".md"), p, n.toString() + "× " + FindReplace.excerpt(t, r)))
                }
                if (rows.isEmpty()) Out.Fail("@m_nothing_changed")
                else Out.Show(Report("@c_replace_preview", listOf(
                    RB.H("@t_replace_found|$total|${rows.size}"),
                    RB.L(listOf(RItem("@t_replace_apply", act = Act("replace_vault", a)))),
                    RB.L(rows),
                )))
            } catch (e: FindReplace.Bad) { Out.Fail("@m_bad_pattern") }
        }

        glob(l, "replace_vault", "replace", replaceVaultParams) { c, a ->
            if (raw(a, "find").isEmpty()) return@glob Out.Fail("@m_no_find")
            try {
                val r = rx(a)
                val writes = ArrayList<Pair<String, String>>()
                var total = 0
                for (p in c.vault.paths) {
                    if (!inFolder(p, arg(a, "folder"))) continue
                    val t = c.vault.text(p) ?: continue
                    val (nt, n) = FindReplace.apply(t, r, raw(a, "replace"), arg(a, "regex") != "yes")
                    if (n == 0 || nt == t) continue
                    total += n
                    writes.add(p to nt)
                }
                if (writes.isEmpty()) Out.Fail("@m_nothing_changed") else Out.Put(write = writes, msg = "@m_replaced|$total|${writes.size}")
            } catch (e: FindReplace.Bad) { Out.Fail("@m_bad_pattern") }
        }

        // ---- compararea a două note ----
        note(l, "diff_notes", "note_diff", { c -> listOf(Param("other", "", listOf("") + c.vault.paths.filter { it != c.path }.map { it.removeSuffix(".md") })) }) { c, a ->
            val op = c.vault.resolve(arg(a, "other"), c.path) ?: return@note Out.Fail("@m_no_note")
            val other = c.vault.text(op) ?: return@note Out.Fail("@m_no_note")
            val diff = LineDiff.lines(c.text, other)
            val (add, del) = LineDiff.stat(diff)
            Out.Show(Report("@c_diff_notes", if (add == 0 && del == 0) listOf(RB.H("@t_diff_same")) else listOf(
                RB.H("@t_diff_head|${Md.baseName(op)}|$add|$del"), RB.Diff(LineDiff.context(diff)))))
        }

        // ---- export pentru Anki ----
        glob(l, "srs_export", "srs_export", { c -> listOf(Param("deck", "", listOf("") + Srs.decks(c.vault))) }) { c, a ->
            val cards = Srs.cards(c.vault, arg(a, "deck"))
            if (cards.isEmpty()) Out.Fail("@m_no_cards")
            else Out.Share("flashcards.txt", AnkiExport.tsv(cards).toByteArray(Charsets.UTF_8), "text/tab-separated-values")
        }

        // ---- emoji ----
        note(l, "emoji_replace", "emoji", noParams) { c, _ ->
            val sel = c.s != c.e
            val part = if (sel) c.text.substring(c.s, c.e) else c.text
            val (nt, n) = Emoji.replace(part)
            if (n == 0) Out.Fail("@m_nothing_changed")
            else if (sel) Out.Edit(c.text.substring(0, c.s) + nt + c.text.substring(c.e), c.s, c.s + nt.length)
            else Out.Edit(nt, minOf(c.s, nt.length), minOf(c.e, nt.length))
        }

        note(l, "emoji_insert", "emoji", { listOf(Param("name")) }) { c, a ->
            val q = arg(a, "name").trim(':').lowercase()
            val key = if (Emoji.table.containsKey(q)) q else Emoji.find(q).firstOrNull() ?: return@note Out.Fail("@m_no_find")
            val e = Emoji.table.getValue(key)
            Out.Edit(c.text.substring(0, c.s) + e + c.text.substring(c.e), c.s + e.length, c.s + e.length)
        }

        // ---- adrese web ----
        glob(l, "urls_report", "urls", noParams) { c, _ ->
            val uses = Urls.all(c.vault)
            if (uses.isEmpty()) return@glob Out.Fail("@m_urls_none")
            val byUrl = uses.groupBy { it.url }
            val rows = byUrl.entries.sortedWith(compareBy({ -it.value.size }, { it.key })).map { (u, us) -> Triple(u, us.size, us.first().path) }
            val sites = uses.groupBy { Urls.host(it.url) }.entries.sortedWith(compareBy({ -it.value.size }, { it.key })).take(30)
            Out.Show(Report("@c_urls_report", listOf(
                RB.H("@t_urls_head|${uses.size}|${byUrl.size}|${uses.map { it.path }.distinct().size}"),
                RB.T(listOf("@t_col_url", "@t_col_uses", "@t_col_note"), rows.map { listOf(it.first, it.second.toString(), it.third.removeSuffix(".md")) }, rows.map { it.third }),
                RB.H("@t_urls_sites"),
                RB.T(listOf("@t_col_domain", "@t_col_uses"), sites.map { listOf(it.key, it.value.size.toString()) }),
            )))
        }

        // ---- progresul sarcinilor ----
        note(l, "progress_insert", "task_progress", { listOf(Param("part", "note", listOf("note", "section"))) }) { c, a ->
            val line = c.text.substring(0, c.s.coerceIn(0, c.text.length)).count { it == '\n' }
            val p = if (arg(a, "part") == "section") Progress.section(c.text, line).let { (f, t) -> Progress.count(c.text, f, t) } else Progress.count(c.text)
            if (p.total == 0) return@note Out.Fail("@m_not_task")
            val ins = Progress.line(p)
            Out.Edit(c.text.substring(0, c.s) + ins + c.text.substring(c.e), c.s + ins.length, c.s + ins.length)
        }

        glob(l, "progress_report", "task_progress", noParams) { c, _ ->
            val rows = c.vault.paths.mapNotNull { p -> Progress.count(c.vault.text(p) ?: "").takeIf { it.total > 0 }?.let { p to it } }
                .sortedWith(compareBy({ -(it.second.total - it.second.done) }, { it.first }))
            if (rows.isEmpty()) return@glob Out.Fail("@m_progress_none")
            val sum = Progress.P(rows.sumOf { it.second.done }, rows.sumOf { it.second.total })
            Out.Show(Report("@c_progress_report", listOf(
                RB.H(Progress.line(sum)),
                RB.T(listOf("@t_col_note", "@t_col_done", "@t_col_total", "@t_col_pct", "@t_col_bar"),
                    rows.map { (p, x) -> listOf(p.removeSuffix(".md"), x.done.toString(), x.total.toString(), x.pct.toString() + "%", Progress.bar(x)) }, rows.map { it.first }),
            )))
        }

        // ---- rând de totaluri într-un tabel ----
        note(l, "table_total", "tables", { listOf(Param("op", "sum", listOf("sum", "avg", "min", "max", "count"))) }) { c, a ->
            val e = Tables.total(c.text, c.s, arg(a, "op"))
            if (e == null) Out.Fail("@m_no_table") else Out.Edit(e.text, e.s, e.e)
        }
    }
}
