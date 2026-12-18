package tf.trom.mindstorm.core.vault

/** Analiza grafului de legături: grade, componente, PageRank, centralitate, comunități, drumuri și sugestii de legături. */
class GraphX(val v: Vault) {
    val nodes: List<String> = v.paths
    val n: Int = nodes.size
    private val idx: Map<String, Int> = nodes.withIndex().associate { it.value to it.index }
    val out: List<MutableSet<Int>> = List(n) { sortedSetOf<Int>() }
    val inn: List<MutableSet<Int>> = List(n) { sortedSetOf<Int>() }
    /** Vecinii fără sens, sortați. */
    val adj: List<List<Int>>
    val edges: Int

    init {
        var m = 0
        for (e in v.graph().edges) {
            val a = idx[e.from]; val b = idx[e.to]
            if (a == null || b == null || a == b) continue
            if (out[a].add(b)) m++
            inn[b].add(a)
        }
        edges = m
        adj = List(n) { i -> (out[i] + inn[i]).toSortedSet().toList() }
    }

    fun index(path: String): Int? = idx[path]

    /** Distanța (în legături, fără sens) de la [src] la fiecare notă; -1 = de neatins; oprit la [maxDepth]. */
    fun bfs(src: Int, maxDepth: Int = Int.MAX_VALUE): IntArray {
        val d = IntArray(n) { -1 }
        d[src] = 0
        val q = ArrayDeque<Int>(); q.add(src)
        while (q.isNotEmpty()) {
            val x = q.removeFirst()
            if (d[x] >= maxDepth) continue
            for (y in adj[x]) if (d[y] < 0) { d[y] = d[x] + 1; q.add(y) }
        }
        return d
    }

    /** Cel mai scurt drum între două note, sau null. */
    fun path(a: Int, b: Int): List<Int>? {
        if (a == b) return listOf(a)
        val prev = IntArray(n) { -1 }
        val seen = BooleanArray(n); seen[a] = true
        val q = ArrayDeque<Int>(); q.add(a)
        while (q.isNotEmpty()) {
            val x = q.removeFirst()
            for (y in adj[x]) if (!seen[y]) {
                seen[y] = true; prev[y] = x
                if (y == b) {
                    val r = ArrayList<Int>(); var k = b
                    while (k >= 0) { r.add(k); k = prev[k] }
                    return r.reversed()
                }
                q.add(y)
            }
        }
        return null
    }

    /** Componentele conexe, cele mai mari întâi. */
    fun components(): List<List<Int>> {
        val comp = IntArray(n) { -1 }
        val res = ArrayList<List<Int>>()
        for (s in 0 until n) if (comp[s] < 0) {
            val members = ArrayList<Int>()
            val q = ArrayDeque<Int>(); q.add(s); comp[s] = res.size
            while (q.isNotEmpty()) {
                val x = q.removeFirst(); members.add(x)
                for (y in adj[x]) if (comp[y] < 0) { comp[y] = res.size; q.add(y) }
            }
            res.add(members.sorted())
        }
        return res.sortedWith(compareBy({ -it.size }, { it[0] }))
    }

    fun pageRank(iter: Int = 40, d: Double = 0.85): DoubleArray {
        if (n == 0) return DoubleArray(0)
        var r = DoubleArray(n) { 1.0 / n }
        repeat(iter) {
            val nx = DoubleArray(n) { (1 - d) / n }
            var dangling = 0.0
            for (i in 0 until n) {
                if (out[i].isEmpty()) dangling += r[i]
                else { val share = d * r[i] / out[i].size; for (j in out[i]) nx[j] += share }
            }
            val add = d * dangling / n
            for (i in 0 until n) nx[i] += add
            r = nx
        }
        return r
    }

    /** Centralitatea de intermediere (Brandes, fără sens); peste [maxSources] note pornește doar din unele, uniform. */
    fun betweenness(maxSources: Int = 300): DoubleArray {
        val bc = DoubleArray(n)
        if (n < 3) return bc
        val step = Math.max(1, (n + maxSources - 1) / maxSources)
        var used = 0
        var s = 0
        while (s < n) {
            used++
            val stack = ArrayList<Int>()
            val pred = List(n) { ArrayList<Int>() }
            val sigma = DoubleArray(n); sigma[s] = 1.0
            val dist = IntArray(n) { -1 }; dist[s] = 0
            val q = ArrayDeque<Int>(); q.add(s)
            while (q.isNotEmpty()) {
                val x = q.removeFirst(); stack.add(x)
                for (y in adj[x]) {
                    if (dist[y] < 0) { dist[y] = dist[x] + 1; q.add(y) }
                    if (dist[y] == dist[x] + 1) { sigma[y] += sigma[x]; pred[y].add(x) }
                }
            }
            val delta = DoubleArray(n)
            for (i in stack.indices.reversed()) {
                val w = stack[i]
                for (p in pred[w]) delta[p] += sigma[p] / sigma[w] * (1 + delta[w])
                if (w != s) bc[w] += delta[w]
            }
            s += step
        }
        val scale = n.toDouble() / used / 2.0
        for (i in 0 until n) bc[i] *= scale
        return bc
    }

    /** Comunități prin propagarea etichetelor (determinist: noduri în ordine, la egalitate câștigă eticheta mai mică). */
    fun communities(): IntArray {
        val label = IntArray(n) { it }
        for (round in 0 until 20) {
            var changed = false
            for (i in 0 until n) {
                if (adj[i].isEmpty()) continue
                val cnt = HashMap<Int, Int>()
                for (j in adj[i]) cnt[label[j]] = (cnt[label[j]] ?: 0) + 1
                var best = label[i]; var bestCount = -1
                for (e in cnt.entries.sortedBy { it.key }) if (e.value > bestCount) { best = e.key; bestCount = e.value }
                if (best != label[i]) { label[i] = best; changed = true }
            }
            if (!changed) break
        }
        return label
    }

    class Sug(val to: Int, val jaccard: Double, val aa: Double, val common: Int)

    /** Note de legat cu [i]: au vecini comuni, dar nu sunt încă legate (Adamic–Adar, apoi Jaccard). */
    fun suggest(i: Int, limit: Int): List<Sug> {
        val ni = adj[i].toSet()
        val cand = HashSet<Int>()
        for (z in ni) for (y in adj[z]) if (y != i && y !in ni) cand.add(y)
        val res = ArrayList<Sug>()
        for (y in cand) {
            val ny = adj[y].toSet()
            val common = ni.filter { it in ny }
            val union = ni.size + ny.size - common.size
            var aa = 0.0
            for (z in common) { val d = adj[z].size; if (d > 1) aa += 1.0 / Math.log(d.toDouble()) }
            res.add(Sug(y, if (union == 0) 0.0 else common.size.toDouble() / union, aa, common.size))
        }
        return res.sortedWith(compareBy({ -it.aa }, { -it.jaccard }, { nodes[it.to] })).take(limit)
    }
}

/** Asemănarea dintre note după cuvintele lor (TF-IDF și cosinus), fără rețea și fără model: totul rămâne pe telefon. */
class Similar(val v: Vault) {
    val paths: List<String> = v.paths
    private val idx: Map<String, Int> = paths.withIndex().associate { it.value to it.index }
    private val vecs: List<Map<String, Double>>
    private val norm: DoubleArray

    init {
        val tfs = paths.map { p ->
            val m = HashMap<String, Int>()
            for (w in tokens(Md.baseName(p) + " " + Md.mask(Md.body(v.text(p) ?: "")))) m[w] = (m[w] ?: 0) + 1
            m
        }
        val df = HashMap<String, Int>()
        for (m in tfs) for (t in m.keys) df[t] = (df[t] ?: 0) + 1
        val nDocs = paths.size
        val cut = if (nDocs >= 8) 0.6 * nDocs else Double.MAX_VALUE
        vecs = tfs.map { m ->
            val r = HashMap<String, Double>()
            for ((t, c) in m) {
                val d = df[t] ?: 1
                if (d > cut) continue
                r[t] = (1 + Math.log(c.toDouble())) * (Math.log((nDocs + 1.0) / (d + 1.0)) + 1.0)
            }
            r
        }
        norm = DoubleArray(nDocs) { i -> Math.sqrt(vecs[i].values.sumOf { it * it }) }
    }

    companion object {
        private val tok = Regex("""[\p{L}\p{N}]{3,}""")
        fun tokens(s: String): List<String> = tok.findAll(s.lowercase()).map { it.value }.filter { w -> w.any { it.isLetter() } }.toList()
    }

    private fun dot(a: Map<String, Double>, b: Map<String, Double>): Double {
        val small = if (a.size <= b.size) a else b
        val large = if (a.size <= b.size) b else a
        var d = 0.0
        for ((t, w) in small) { val x = large[t]; if (x != null) d += w * x }
        return d
    }

    fun cosine(i: Int, j: Int): Double = if (norm[i] == 0.0 || norm[j] == 0.0) 0.0 else dot(vecs[i], vecs[j]) / (norm[i] * norm[j])

    fun similar(path: String, limit: Int = 15, minScore: Double = 0.05): List<Pair<String, Double>> {
        val i = idx[path] ?: return emptyList()
        return paths.indices.filter { it != i }.map { it to cosine(i, it) }.filter { it.second >= minScore }
            .sortedWith(compareBy({ -it.second }, { paths[it.first] })).take(limit).map { paths[it.first] to it.second }
    }

    fun keywords(path: String, limit: Int = 10): List<Pair<String, Double>> {
        val i = idx[path] ?: return emptyList()
        return vecs[i].entries.sortedWith(compareBy({ -it.value }, { it.key })).take(limit).map { it.key to it.value }
    }

    /** Perechi de note cu asemănare cel puțin [threshold]. */
    fun pairs(threshold: Double): List<Triple<String, String, Double>> {
        val post = HashMap<String, ArrayList<Int>>()
        for (i in paths.indices) for (t in vecs[i].keys) post.getOrPut(t) { ArrayList() }.add(i)
        val out = ArrayList<Triple<String, String, Double>>()
        for (i in paths.indices) {
            val seen = HashSet<Int>()
            for (t in vecs[i].keys) for (j in post[t].orEmpty()) if (j > i) seen.add(j)
            for (j in seen) { val c = cosine(i, j); if (c >= threshold) out.add(Triple(paths[i], paths[j], c)) }
        }
        return out.sortedWith(compareBy({ -it.third }, { it.first }, { it.second }))
    }
}

/** Statistici de text: cuvinte, propoziții, timp de citit, lizibilitate aproximativă (Flesch). */
object TextStats {
    class S(
        val words: Int, val chars: Int, val charsNoSpace: Int, val sentences: Int, val paragraphs: Int,
        val lines: Int, val unique: Int, val syllables: Int, val longest: Int,
    )

    private val wordRe = Regex("""[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*""")
    private val sentRe = Regex("""[^.!?…\n]*[\p{L}\p{N}][^.!?…\n]*[.!?…]*""")
    private const val VOWELS = "aeiouyàáâãäåæèéêëìíîïòóôõöøùúûüýÿăąęőűаеёиоуыэюяіїєαεηιουωάέήίόύώաեէըիոօ"

    fun words(t: String): List<String> = wordRe.findAll(t).map { it.value }.toList()

    fun syllables(w: String, lang: String = "en"): Int {
        val s = w.lowercase()
        var groups = 0; var prev = false
        for (ch in s) { val v = VOWELS.indexOf(ch) >= 0; if (v && !prev) groups++; prev = v }
        if (lang == "en" && groups > 1 && s.endsWith("e") && !s.endsWith("le") && VOWELS.indexOf(s[s.length - 2]) < 0) groups--
        return Math.max(1, groups)
    }

    fun of(text: String, lang: String = "en"): S {
        val ws = words(text)
        var syl = 0
        for (w in ws) syl += syllables(w, lang)
        var sentences = 0; var longest = 0
        for (m in sentRe.findAll(text)) { sentences++; longest = Math.max(longest, words(m.value).size) }
        val paragraphs = text.split(Regex("""\n\s*\n""")).count { it.isNotBlank() }
        return S(
            ws.size, text.length, text.count { !it.isWhitespace() }, sentences, paragraphs,
            if (text.isEmpty()) 0 else text.split("\n").size, ws.map { it.lowercase() }.toSet().size, syl, longest,
        )
    }

    fun reading(words: Int): Int = if (words == 0) 0 else Math.max(1, Math.ceil(words / 200.0).toInt())
    fun speaking(words: Int): Int = if (words == 0) 0 else Math.max(1, Math.ceil(words / 130.0).toInt())

    fun flesch(s: S): Double? = if (s.words == 0 || s.sentences == 0) null else 206.835 - 1.015 * s.words / s.sentences - 84.6 * s.syllables / s.words
    fun grade(s: S): Double? = if (s.words == 0 || s.sentences == 0) null else 0.39 * s.words / s.sentences + 11.8 * s.syllables / s.words - 15.59

    fun f1(x: Double): String = (Math.round(x * 10) / 10.0).toString()
    fun pct(a: Int, b: Int): Int = if (b <= 0) 0 else Math.round(a * 100.0 / b).toInt()
    fun bar(n: Int, max: Int, width: Int = 20): String = if (n <= 0 || max <= 0) "" else "█".repeat(Math.max(1, Math.round(n * width.toDouble() / max).toInt()))
}

/** Obiective de scris: proprietatea `goal` (sau `word-goal`) a unei note, în cuvinte. */
object Goals {
    fun of(v: Vault, p: String): Int? {
        val props = v.info(p)?.props ?: return null
        val x = props["goal"] ?: props["word-goal"] ?: return null
        val d = x.toString().trim().toDoubleOrNull() ?: return null
        return if (d > 0) d.toInt() else null
    }

    fun words(text: String): Int = TextStats.words(Md.body(text)).size
}

/** Rapoarte despre vault: cifre, sănătatea legăturilor, duplicate. */
object VaultStats {
    private fun kv(label: String, value: Any): RItem = RItem(label, sub = value.toString())

    fun report(v: Vault): Report {
        val g = GraphX(v)
        var words = 0; var chars = 0; var heads = 0; var open = 0; var done = 0; var links = 0; var withProps = 0
        val targets = HashSet<String>()
        val folders = HashSet<String>()
        val sizes = ArrayList<Pair<String, Int>>()
        for (p in v.paths) {
            val text = v.text(p) ?: ""
            val w = Goals.words(text)
            words += w; chars += text.length; sizes.add(p to w)
            val f = Names.folder(p); if (f.isNotEmpty()) folders.add(f)
            val info = v.info(p) ?: continue
            heads += info.headings.size
            for (t in info.tasks) if (t.done) done++ else open++
            for (l in info.links) { links++; targets.add(l.target.lowercase()) }
            if (info.props.isNotEmpty()) withProps++
        }
        val tags = v.tagCounts()
        val items = listOf(
            kv("@t_s_notes", v.size), kv("@t_s_folders", folders.size), kv("@t_s_words", words), kv("@t_s_chars", chars),
            kv("@t_s_avg_words", if (v.size == 0) 0 else words / v.size), kv("@t_s_links", links), kv("@t_s_link_targets", targets.size),
            kv("@t_s_unresolved", v.unresolved().size), kv("@t_s_orphans", v.orphans().size), kv("@t_s_tags", tags.size),
            kv("@t_s_tasks_open", open), kv("@t_s_tasks_done", done), kv("@t_s_headings", heads), kv("@t_s_with_props", withProps),
        )
        val buckets = listOf("0" to 0..0, "1–49" to 1..49, "50–199" to 50..199, "200–499" to 200..499, "500–999" to 500..999, "1000+" to 1000..Int.MAX_VALUE)
        val counts = buckets.map { b -> sizes.count { it.second in b.second } }
        val mx = counts.maxOrNull() ?: 0
        val rows = buckets.mapIndexed { i, b -> listOf(b.first, counts[i].toString(), TextStats.bar(counts[i], mx)) }
        val longest = sizes.sortedWith(compareBy({ -it.second }, { it.first })).take(10)
        val linked = v.paths.indices.map { i -> v.paths[i] to (g.index(v.paths[i])?.let { g.inn[it].size } ?: 0) }.sortedWith(compareBy({ -it.second }, { it.first })).take(10).filter { it.second > 0 }
        val topTags = tags.entries.sortedWith(compareBy({ -it.value }, { it.key })).take(10)
        val blocks = ArrayList<RB>()
        blocks.add(RB.L(items))
        blocks.add(RB.H("@t_s_sizes"))
        blocks.add(RB.T(listOf("@t_col_size", "@t_col_notes", "@t_col_bar"), rows))
        if (longest.isNotEmpty()) { blocks.add(RB.H("@t_s_longest")); blocks.add(RB.L(longest.map { RItem(Md.baseName(it.first), path = it.first, sub = "${it.second}") })) }
        if (linked.isNotEmpty()) { blocks.add(RB.H("@t_s_most_linked")); blocks.add(RB.L(linked.map { RItem(Md.baseName(it.first), path = it.first, sub = "${it.second}") })) }
        if (topTags.isNotEmpty()) { blocks.add(RB.H("@t_s_top_tags")); blocks.add(RB.L(topTags.map { RItem("#" + it.key, sub = "${it.value}", act = Act("tag_notes", mapOf("tag" to it.key))) })) }
        return Report("@c_vault_stats", blocks)
    }

    /** Luna (aaaa-LL) în care a fost scrisă nota: din `created` / `date`, altfel din începutul numelui. */
    fun monthOf(v: Vault, p: String): String? {
        val props = v.info(p)?.props.orEmpty()
        val cand = listOf(props["created"], props["date"], props["created-at"]).mapNotNull { it?.toString() } + Md.baseName(p)
        for (s in cand) { val m = Regex("""^(\d{4}-\d{2})""").find(s.trim()); if (m != null) return m.groupValues[1] }
        return null
    }

    fun timeline(v: Vault): Report {
        val counts = sortedMapOf<String, Int>()
        for (p in v.paths) { val m = monthOf(v, p) ?: continue; counts[m] = (counts[m] ?: 0) + 1 }
        val mx = counts.values.maxOrNull() ?: 0
        val rows = counts.entries.map { listOf(it.key, it.value.toString(), TextStats.bar(it.value, mx)) }
        return Report("@c_stats_timeline", listOf(if (rows.isEmpty()) RB.H("@t_nothing_here") else RB.T(listOf("@t_col_month", "@t_col_notes", "@t_col_bar"), rows)))
    }

    /** Frecvența cuvintelor din [paths]: cele mai folosite [top] cuvinte de cel puțin [minLen] litere. */
    fun frequency(v: Vault, paths: List<String>, top: Int, minLen: Int): Report {
        val m = HashMap<String, Int>()
        for (p in paths) for (w in TextStats.words(Md.mask(Md.body(v.text(p) ?: "")))) {
            val k = w.lowercase()
            if (k.length >= minLen && k.any { it.isLetter() }) m[k] = (m[k] ?: 0) + 1
        }
        val sorted = m.entries.sortedWith(compareBy({ -it.value }, { it.key })).take(top)
        val mx = sorted.firstOrNull()?.value ?: 0
        val rows = sorted.map { listOf(it.key, it.value.toString(), TextStats.bar(it.value, mx)) }
        return Report("@c_word_freq", listOf(if (rows.isEmpty()) RB.H("@t_nothing_here") else RB.T(listOf("@t_col_word", "@t_col_count", "@t_col_bar"), rows)))
    }
}

object Health {
    private const val CAP = 30

    private fun section(blocks: MutableList<RB>, key: String, items: List<RItem>) {
        if (items.isEmpty()) return
        blocks.add(RB.H("@$key|${items.size}"))
        blocks.add(RB.L(if (items.size > CAP) items.take(CAP) + RItem("@t_more|${items.size - CAP}") else items))
    }

    private fun note(v: Vault, p: String, sub: String = ""): RItem = RItem(Md.baseName(p), path = p, sub = sub.ifEmpty { Names.folder(p) })

    /** Corpul normalizat, pentru a găsi note identice. */
    private fun norm(text: String): String = Md.body(text).lowercase().replace(Regex("""\s+"""), " ").trim()

    fun duplicates(v: Vault): List<List<String>> {
        val by = LinkedHashMap<String, MutableList<String>>()
        for (p in v.paths) { val t = norm(v.text(p) ?: ""); if (TextStats.words(t).size >= 5) by.getOrPut(t) { ArrayList() }.add(p) }
        return by.values.filter { it.size > 1 }
    }

    fun report(v: Vault): Report {
        val blocks = ArrayList<RB>()
        val missing = v.unresolved().entries.map { (t, from) -> RItem(t, sub = "@t_used_in|" + from.joinToString(", ") { Md.baseName(it) }.take(80), act = Act("act_create_note", mapOf("name" to t))) }
        section(blocks, "t_h_missing", missing)
        val badHeads = ArrayList<RItem>()
        for (p in v.paths) for (l in v.outgoing(p)) {
            val t = v.resolve(l.target, p) ?: continue
            if (l.heading != null && v.section(t, l.heading) == null) badHeads.add(RItem(Md.baseName(p) + " → " + Md.baseName(t) + "#" + l.heading, path = p))
            else if (l.block != null && v.block(t, l.block) == null) badHeads.add(RItem(Md.baseName(p) + " → " + Md.baseName(t) + "#^" + l.block, path = p))
        }
        section(blocks, "t_h_bad_anchor", badHeads)
        section(blocks, "t_h_orphans", v.orphans().map { note(v, it) })
        val dead = v.paths.filter { p -> v.outgoing(p).none { l -> v.resolve(l.target, p).let { it != null && it != p } } }
        section(blocks, "t_h_dead_ends", dead.map { note(v, it) })
        section(blocks, "t_h_empty", v.paths.filter { Goals.words(v.text(it) ?: "") == 0 }.map { note(v, it) })
        section(blocks, "t_h_untagged", v.paths.filter { v.info(it)?.tags.orEmpty().isEmpty() }.map { note(v, it) })
        section(blocks, "t_h_long", v.paths.filter { Goals.words(v.text(it) ?: "") > 3000 }.map { note(v, it, "${Goals.words(v.text(it) ?: "")}") })
        section(blocks, "t_h_dups", duplicates(v).map { g -> RItem(g.joinToString(" = ") { Md.baseName(it) }, path = g[0], sub = g.joinToString(", ") { Names.folder(it).ifEmpty { "/" } }) })
        val byName = v.paths.groupBy { Md.baseName(it).lowercase() }.filter { it.value.size > 1 }
        section(blocks, "t_h_same_title", byName.values.map { g -> RItem(Md.baseName(g[0]), path = g[0], sub = g.joinToString(", ") { Names.folder(it).ifEmpty { "/" } }) })
        if (blocks.isEmpty()) blocks.add(RB.H("@t_h_ok"))
        return Report("@c_health_report", blocks)
    }
}
