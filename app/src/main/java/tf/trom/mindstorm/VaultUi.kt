@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package tf.trom.mindstorm

import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import tf.trom.mindstorm.core.vault.CanvasIo
import tf.trom.mindstorm.core.vault.Column as KColumn
import tf.trom.mindstorm.core.vault.Kanban
import tf.trom.mindstorm.core.vault.LineOps
import tf.trom.mindstorm.core.vault.Act
import tf.trom.mindstorm.core.vault.Cards
import tf.trom.mindstorm.core.vault.Commands
import tf.trom.mindstorm.core.vault.Out
import tf.trom.mindstorm.core.vault.Graph
import tf.trom.mindstorm.core.vault.Html
import tf.trom.mindstorm.core.vault.Md
import tf.trom.mindstorm.core.vault.Query
import tf.trom.mindstorm.core.vault.Sched
import tf.trom.mindstorm.core.vault.VaultStore
import kotlin.math.cos
import kotlin.math.sin

private enum class VTab { NOTES, TASKS, TAGS, GRAPH, CARDS, QUERY }

@Composable
fun VaultScreen(onBack: () -> Unit) {
    val rev by VaultRepo.rev.collectAsState()
    val ctx = LocalContext.current
    var tab by remember { mutableStateOf(if (Demo.shot == "vaultgraph") VTab.GRAPH else VTab.NOTES) }
    var open by remember { mutableStateOf<String?>(if (Demo.shot == "vaultnote" || Demo.shot == "vaultcmd") "Launch.md" else null) }
    var creating by remember { mutableStateOf(false) }
    var creatingBoard by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    var palette by remember { mutableStateOf(false) }
    var optionsOpen by remember { mutableStateOf(Demo.shot == "vaultopts") }
    var report by remember { mutableStateOf(demoReport()) }
    val v = VaultRepo.vault
    if (rev < 0) return

    val importer = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            val n = try { VaultRepo.importZip(ctx.contentResolver.openInputStream(uri)!!.use { it.readBytes() }) } catch (e: Exception) { -1 }
            Toast.makeText(ctx, if (n >= 0) "$n" else I18n.t("exp_failed"), Toast.LENGTH_SHORT).show()
        }
    }

    BackHandler { if (report != null) report = null else if (optionsOpen) optionsOpen = false else if (open != null) open = null else onBack() }
    val path = open
    if (optionsOpen) { OptionsScreen(onBack = { optionsOpen = false }); return }
    if (path != null) { NoteScreen(path, onBack = { open = null }, onOpen = { open = it }); return }
    val rp = report
    if (rp != null) {
        ReportScreen(rp, onOpen = { report = null; open = it }, onAct = { a -> runAct(ctx, a, onOpen = { report = null; open = it }, onReport = { report = it }) }, onClose = { report = null })
        return
    }

    Scaffold(topBar = {
        TopAppBar(
            title = { Text(I18n.t("v_vault")) },
            navigationIcon = { TextButton(onClick = onBack) { Text("←") } },
            actions = {
                TextButton(onClick = { palette = true }) { Text("⌘") }
                TextButton(onClick = { open = VaultRepo.daily() }) { Text(I18n.t("v_daily")) }
                TextButton(onClick = { creating = true }) { Text("+") }
                TextButton(onClick = { menu = true }) { Text("⋮") }
            },
        )
    }) { pad ->
        Column(Modifier.padding(pad).fillMaxSize()) {
            ScrollChips {
                VTab.entries.forEach { t ->
                    FilterChip(selected = tab == t, onClick = { tab = t }, label = { Text(I18n.t(when (t) {
                        VTab.NOTES -> "v_vault"; VTab.TASKS -> "v_tasks"; VTab.TAGS -> "v_tags"
                        VTab.GRAPH -> "v_graph"; VTab.CARDS -> "v_cards"; VTab.QUERY -> "v_query"
                    })) })
                }
            }
            when (tab) {
                VTab.NOTES -> NotesTab(onOpen = { open = it })
                VTab.TASKS -> TasksTab(onOpen = { open = it })
                VTab.TAGS -> TagsTab(onOpen = { open = it })
                VTab.GRAPH -> GraphView(v.graph(), null, onOpen = { open = it }, Modifier.fillMaxSize().padding(8.dp))
                VTab.CARDS -> CardsTab()
                VTab.QUERY -> QueryTab(onOpen = { open = it })
            }
        }
    }

    if (menu) AlertDialog(
        onDismissRequest = { menu = false },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(I18n.t("v_hint"), style = MaterialTheme.typography.bodySmall)
                OutlinedButton(onClick = { menu = false; Exporter.shareBytes(ctx, "vault.zip", VaultStore.zip(v), "application/zip") }, Modifier.fillMaxWidth()) { Text(I18n.t("v_export")) }
                OutlinedButton(onClick = { menu = false; importer.launch("application/zip") }, Modifier.fillMaxWidth()) { Text(I18n.t("v_import")) }
                OutlinedButton(onClick = {
                    menu = false
                    val z = java.io.ByteArrayOutputStream()
                    java.util.zip.ZipOutputStream(z).use { zo -> Html.site(v).forEach { (n, h) -> zo.putNextEntry(java.util.zip.ZipEntry(n)); zo.write(h.toByteArray()); zo.closeEntry() } }
                    Exporter.shareBytes(ctx, "vault-web.zip", z.toByteArray(), "application/zip")
                }, Modifier.fillMaxWidth()) { Text(I18n.t("v_publish")) }
                OutlinedButton(onClick = { menu = false; creatingBoard = true }, Modifier.fillMaxWidth()) { Text(I18n.t("v_board")) }
                OutlinedButton(onClick = { menu = false; VaultRepo.createMissing() }, Modifier.fillMaxWidth()) { Text(I18n.t("v_create_missing")) }
                OutlinedButton(onClick = { menu = false; optionsOpen = true }, Modifier.fillMaxWidth()) { Text(I18n.t("v_options")) }
                Text(I18n.t("v_mode_clean"), style = MaterialTheme.typography.bodySmall)
            }
        },
        confirmButton = { TextButton(onClick = { menu = false }) { Text(I18n.t("ok")) } },
    )
    if (palette) CommandPalette(
        ctx = { VaultRepo.ctx(null, "", 0, 0, VaultCmds.clip(ctx)) }, hasNote = false, onDismiss = { palette = false },
        onOut = { out -> VaultCmds.apply(ctx, out, onEdit = {}, onOpen = { open = it }, onReport = { report = it }) },
    )
    if (creating) NewNoteDialog(false, onDismiss = { creating = false }, onCreate = { p -> creating = false; open = p })
    if (creatingBoard) NewNoteDialog(true, onDismiss = { creatingBoard = false }, onCreate = { p -> creatingBoard = false; open = p })
}

/** Doar în modul demonstrativ (capturi): raportul unei vederi de tabel, deschis direct. */
private fun demoReport(): tf.trom.mindstorm.core.vault.Report? {
    if (Demo.shot != "vaultview") return null
    val o = Commands.run("view_table", VaultRepo.ctx(null, "", 0, 0, ""), mapOf("cols" to "file.name, status, due", "sort" to "file.name", "group" to "status"))
    return (o as? Out.Show)?.report
}

/** O atingere într-un raport: rulează comanda fără notă deschisă. */
private fun runAct(c: android.content.Context, a: Act, onOpen: (String) -> Unit, onReport: (tf.trom.mindstorm.core.vault.Report) -> Unit) {
    val out = Commands.run(a.cmd, VaultRepo.ctx(null, "", 0, 0, VaultCmds.clip(c)), a.args)
    VaultCmds.apply(c, out, onEdit = {}, onOpen = onOpen, onReport = onReport)
}

@Composable
private fun NewNoteDialog(board: Boolean, onDismiss: () -> Unit, onCreate: (String) -> Unit) {
    var title by remember { mutableStateOf("") }
    var tpl by remember { mutableStateOf<String?>(null) }
    val templates = if (board) emptyList() else VaultRepo.vault.paths.filter { it.startsWith("Templates/") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(I18n.t(if (board) "v_board" else "v_new")) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(title, { title = it }, label = { Text(I18n.t("v_title")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                if (templates.isNotEmpty()) ScrollChips {
                    templates.forEach { t -> FilterChip(selected = tpl == t, onClick = { tpl = if (tpl == t) null else t }, label = { Text(Md.baseName(t)) }) }
                }
            }
        },
        confirmButton = {
            TextButton(enabled = title.isNotBlank(), onClick = {
                val p = title.trim().replace(Regex("""[\\:*?"<>|#^\[\]]"""), " ").trim().let { if (it.endsWith(".md")) it else "$it.md" }
                if (VaultRepo.vault.text(p) == null) {
                    val body = when {
                        board -> Kanban.TEMPLATE
                        tpl != null -> VaultRepo.vault.applyTemplate(VaultRepo.vault.text(tpl!!) ?: "", Md.baseName(p), VaultRepo.today())
                        else -> "# ${Md.baseName(p)}\n\n"
                    }
                    VaultRepo.save(p, body)
                }
                onCreate(p)
            }) { Text(I18n.t("start")) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(I18n.t("cancel")) } },
    )
}

@Composable
private fun NotesTab(onOpen: (String) -> Unit) {
    var q by remember { mutableStateOf("") }
    val v = VaultRepo.vault
    val hits = if (q.isBlank()) v.paths.map { tf.trom.mindstorm.core.vault.Hit(it, 0, "", 0) } else v.search(q)
    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(q, { q = it }, label = { Text(I18n.t("v_search")) }, singleLine = true, modifier = Modifier.fillMaxWidth().padding(12.dp, 4.dp))
        if (hits.isEmpty()) {
            Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
                Text(I18n.t(if (v.size == 0) "v_empty" else "v_no_results"))
            }
        } else LazyColumn(contentPadding = PaddingValues(12.dp, 4.dp, 12.dp, 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(hits, key = { it.path }) { h ->
                Card(onClick = { onOpen(h.path) }, modifier = Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(12.dp)) {
                        Text(Md.baseName(h.path), style = MaterialTheme.typography.titleMedium)
                        Text(if (h.snippet.isNotBlank()) h.snippet else h.path, style = MaterialTheme.typography.bodySmall, maxLines = 2)
                    }
                }
            }
        }
    }
}

@Composable
private fun TasksTab(onOpen: (String) -> Unit) {
    val ts = VaultRepo.vault.tasks(open = true)
    if (ts.isEmpty()) { Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) { Text(I18n.t("v_no_results")) }; return }
    LazyColumn(contentPadding = PaddingValues(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        items(ts, key = { it.first + ":" + it.second.line }) { (p, t) ->
            Column(Modifier.fillMaxWidth().clickable { onOpen(p) }.padding(4.dp)) {
                Text("☐ " + t.text)
                Text(Md.baseName(p) + (t.due?.let { " · $it" } ?: ""), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.primary)
            }
        }
    }
}

@Composable
private fun TagsTab(onOpen: (String) -> Unit) {
    val v = VaultRepo.vault
    var sel by remember { mutableStateOf<String?>(null) }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp)) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            v.tagCounts().forEach { (t, n) -> FilterChip(selected = sel == t, onClick = { sel = if (sel == t) null else t }, label = { Text("#$t ($n)") }) }
        }
        sel?.let { t -> v.withTag(t).forEach { p -> TextButton(onClick = { onOpen(p) }) { Text(Md.baseName(p)) } } }
    }
}

@Composable
private fun CardsTab() {
    val v = VaultRepo.vault
    val cards = remember(VaultRepo.rev.value) { v.paths.flatMap { Cards.extract(it, v.text(it) ?: "") } }
    var i by remember { mutableStateOf(0) }
    var shown by remember { mutableStateOf(false) }
    var sched by remember { mutableStateOf(mapOf<String, Sched>()) }
    if (cards.isEmpty() || i >= cards.size) {
        Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
            Text(I18n.t(if (cards.isEmpty()) "v_no_cards" else "v_no_results"))
        }
        return
    }
    val c = cards[i]
    fun grade(q: Int) {
        val key = c.path + "|" + c.front
        sched = sched + (key to Cards.review(sched[key] ?: Sched(0, 2.5, 0), q))
        shown = false; i++
    }
    Column(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("${i + 1}/${cards.size} · ${Md.baseName(c.path)}", style = MaterialTheme.typography.bodySmall)
        Card(Modifier.fillMaxWidth()) { Text(c.front, Modifier.padding(20.dp), style = MaterialTheme.typography.titleLarge) }
        if (!shown) Button(onClick = { shown = true }, Modifier.fillMaxWidth()) { Text(I18n.t("v_show")) }
        else {
            Card(Modifier.fillMaxWidth()) { Text(c.back, Modifier.padding(20.dp), style = MaterialTheme.typography.titleMedium) }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { grade(1) }) { Text(I18n.t("v_again")) }
                OutlinedButton(onClick = { grade(4) }) { Text(I18n.t("v_good")) }
                OutlinedButton(onClick = { grade(5) }) { Text(I18n.t("v_easy")) }
            }
        }
    }
}

@Composable
private fun QueryTab(onOpen: (String) -> Unit) {
    var q by remember { mutableStateOf("table file.name, status from #project sort file.name") }
    var result by remember { mutableStateOf<tf.trom.mindstorm.core.vault.QueryResult?>(null) }
    var err by remember { mutableStateOf<String?>(null) }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedTextField(q, { q = it }, modifier = Modifier.fillMaxWidth())
        Button(onClick = {
            try { result = Query.run(VaultRepo.vault, q); err = null } catch (e: Exception) { result = null; err = e.message }
        }) { Text(I18n.t("v_run")) }
        err?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        result?.let { r ->
            if (r.rows.isEmpty()) Text(I18n.t("v_no_results"))
            Text(r.columns.joinToString("  |  "), style = MaterialTheme.typography.labelMedium)
            r.rows.forEachIndexed { i, row ->
                Text(row.joinToString("  |  "), Modifier.fillMaxWidth().clickable { onOpen(r.paths[i]) }.padding(vertical = 4.dp))
            }
        }
    }
}

private enum class NTab { EDIT, PREVIEW, BOARD, LINKS, GRAPH }

@Composable
private fun NoteScreen(path: String, onBack: () -> Unit, onOpen: (String) -> Unit) {
    val rev by VaultRepo.rev.collectAsState()
    val v = VaultRepo.vault
    var tab by remember { mutableStateOf(if (Demo.shot == "vaultnote") NTab.PREVIEW else NTab.EDIT) }
    var field by remember(path) { mutableStateOf(TextFieldValue(v.text(path) ?: "")) }
    val text = field.text
    var renaming by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }
    var palette by remember { mutableStateOf(Demo.shot == "vaultcmd") }
    var report by remember { mutableStateOf<tf.trom.mindstorm.core.vault.Report?>(null) }
    val lc = LocalContext.current
    if (rev < 0) return
    BackHandler { if (report != null) report = null else { VaultRepo.save(path, field.text); onBack() } }
    fun applyOut(out: Out) = VaultCmds.apply(lc, out,
        onEdit = { e -> field = TextFieldValue(e.text, TextRange(e.s.coerceIn(0, e.text.length), e.e.coerceIn(0, e.text.length))) },
        onOpen = { VaultRepo.save(path, field.text); onOpen(it) },
        onReport = { report = it },
        onPut = { p ->
            // dacă o comandă a rescris nota deschisă, editorul preia textul nou
            if (p.write.any { it.first == path }) VaultRepo.vault.text(path)?.let { t -> field = TextFieldValue(t, TextRange(field.selection.start.coerceIn(0, t.length))) }
        })
    fun runCmd(id: String) = applyOut(Commands.run(id, VaultRepo.ctx(path, field.text, field.selection.start, field.selection.end, VaultCmds.clip(lc)), emptyMap()))
    val rp = report
    if (rp != null) {
        ReportScreen(rp, onOpen = { report = null; VaultRepo.save(path, field.text); onOpen(it) },
            onAct = { a -> VaultRepo.save(path, field.text); applyOut(Commands.run(a.cmd, VaultRepo.ctx(path, field.text, field.selection.start, field.selection.end, VaultCmds.clip(lc)), a.args)) },
            onClose = { report = null })
        return
    }
    Scaffold(topBar = {
        TopAppBar(
            title = { Text(Md.baseName(path), maxLines = 1) },
            navigationIcon = { TextButton(onClick = { VaultRepo.save(path, text); onBack() }) { Text("←") } },
            actions = {
                TextButton(onClick = { VaultRepo.save(path, field.text); palette = true }) { Text("⌘") }
                TextButton(onClick = { renaming = true }) { Text("✎") }
                TextButton(onClick = { deleting = true }) { Text("✕") }
            },
        )
    }) { pad ->
        Column(Modifier.padding(pad).fillMaxSize()) {
            ScrollChips {
                NTab.entries.filter { it != NTab.BOARD || Kanban.isBoard(text) }.forEach { t ->
                    FilterChip(selected = tab == t, onClick = { if (tab == NTab.EDIT) VaultRepo.save(path, text); tab = t }, label = { Text(I18n.t(when (t) {
                        NTab.EDIT -> "v_edit"; NTab.PREVIEW -> "v_preview"; NTab.BOARD -> "v_board"; NTab.LINKS -> "v_links"; NTab.GRAPH -> "v_graph"
                    })) })
                }
            }
            when (tab) {
                NTab.EDIT -> Column(Modifier.fillMaxSize()) {
                    ScrollChips {
                        OutlinedButton(onClick = { VaultRepo.save(path, field.text); palette = true }) { Text("⌘") }
                        if (VaultRepo.options.on("format")) {
                            OutlinedButton(onClick = { runCmd("bold") }) { Text("B") }
                            OutlinedButton(onClick = { runCmd("italic") }) { Text("I") }
                            OutlinedButton(onClick = { runCmd("wikilink") }) { Text("[[ ]]") }
                            OutlinedButton(onClick = { runCmd("code") }) { Text("<>") }
                        }
                        fun edit(op: (String, Int) -> Pair<String, Int>) {
                            val (nt, nl) = op(field.text, LineOps.lineAt(field.text, field.selection.start))
                            val end = LineOps.offsetOf(nt, nl) + nt.split("\n")[nl].length
                            field = TextFieldValue(nt, TextRange(end.coerceAtMost(nt.length)))
                        }
                        OutlinedButton(onClick = { edit { t, l -> LineOps.indent(t, l) } }) { Text("⇥") }
                        OutlinedButton(onClick = { edit { t, l -> LineOps.outdent(t, l) } }) { Text("⇤") }
                        OutlinedButton(onClick = { edit { t, l -> LineOps.move(t, l, -1) } }) { Text("↑") }
                        OutlinedButton(onClick = { edit { t, l -> LineOps.move(t, l, 1) } }) { Text("↓") }
                        OutlinedButton(onClick = { edit { t, l -> LineOps.cycleTodo(t, l) } }) { Text("☑") }
                    }
                    OutlinedTextField(field, { field = it }, modifier = Modifier.fillMaxSize().padding(8.dp))
                }
                NTab.BOARD -> BoardView(text, onChange = { nt -> field = TextFieldValue(nt); VaultRepo.save(path, nt) })
                NTab.PREVIEW -> Preview(path, text, onOpen)
                NTab.LINKS -> Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp)) {
                    Text(I18n.t("v_words", v.words(path)), style = MaterialTheme.typography.bodySmall)
                    val ctx = LocalContext.current
                    OutlinedButton(onClick = {
                        val name = Md.baseName(path) + ".canvas"
                        VaultRepo.saveRaw(name, CanvasIo.write(CanvasIo.fromGraph(v.localGraph(path, 2), path)))
                        Toast.makeText(ctx, I18n.t("v_saved", name), Toast.LENGTH_SHORT).show()
                    }) { Text(I18n.t("v_canvas")) }
                    LinkList(I18n.t("v_backlinks"), v.backlinks(path).map { it.from }.distinct(), onOpen)
                    LinkList(I18n.t("v_outgoing"), v.outgoing(path).mapNotNull { v.resolve(it.target, path) }.distinct(), onOpen)
                    LinkList(I18n.t("v_unlinked"), v.unlinkedMentions(path), onOpen)
                    val missing = v.outgoing(path).filter { v.resolve(it.target, path) == null }.map { it.target }.distinct()
                    if (missing.isNotEmpty()) { Text(I18n.t("v_unresolved"), style = MaterialTheme.typography.titleSmall); Text(missing.joinToString(", ")) }
                }
                NTab.GRAPH -> GraphView(v.localGraph(path, 2), path, onOpen, Modifier.fillMaxSize().padding(8.dp))
            }
        }
    }
    if (renaming) {
        var name by remember { mutableStateOf(path.removeSuffix(".md")) }
        AlertDialog(
            onDismissRequest = { renaming = false },
            title = { Text(I18n.t("v_rename")) },
            text = { OutlinedTextField(name, { name = it }, singleLine = true, modifier = Modifier.fillMaxWidth()) },
            confirmButton = {
                TextButton(onClick = {
                    renaming = false
                    VaultRepo.save(path, text)
                    val np = name.trim().trim('/').let { if (it.endsWith(".md")) it else "$it.md" }
                    if (np != path && VaultRepo.vault.text(np) == null && !np.split('/').contains("..")) { VaultRepo.rename(path, np); onOpen(np) }
                }) { Text(I18n.t("ok")) }
            },
            dismissButton = { TextButton(onClick = { renaming = false }) { Text(I18n.t("cancel")) } },
        )
    }
    if (deleting) ConfirmDialog(I18n.t("confirm_delete") + "\n" + Md.baseName(path), onYes = { deleting = false; VaultRepo.delete(path); onBack() }, onNo = { deleting = false })
    if (palette) CommandPalette(
        ctx = { VaultRepo.ctx(path, field.text, field.selection.start, field.selection.end, VaultCmds.clip(lc)) }, hasNote = true,
        onDismiss = { palette = false }, onOut = { applyOut(it) },
    )
}

@Composable
private fun LinkList(title: String, items: List<String>, onOpen: (String) -> Unit) {
    if (items.isEmpty()) return
    Text(title, style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(top = 8.dp))
    items.forEach { p -> Text(Md.baseName(p), Modifier.fillMaxWidth().clickable { onOpen(p) }.padding(vertical = 6.dp), color = MaterialTheme.colorScheme.primary) }
}

/** Previzualizare simplă, pe linii: titluri, liste, sarcini, încorporări; legăturile [[…]] se deschid. */
@Composable
private fun Preview(path: String, text: String, onOpen: (String) -> Unit) {
    val v = VaultRepo.vault
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        var inCode = false
        for (l in Md.body(text).split("\n")) {
            if (l.trimStart().startsWith("```")) { inCode = !inCode; continue }
            if (inCode) { Text(l, style = MaterialTheme.typography.bodySmall); continue }
            val h = Regex("""^(#{1,6})\s+(.*)$""").matchEntire(l)
            val t = Regex("""^\s*[-*+]\s+\[(.)]\s+(.*)$""").matchEntire(l)
            val clean = l.replace(Regex("""%%.*?%%"""), "").replace("==", "").replace("**", "")
            when {
                h != null -> Text(h.groupValues[2], style = if (h.groupValues[1].length == 1) MaterialTheme.typography.headlineSmall else MaterialTheme.typography.titleMedium)
                t != null -> Text((if (t.groupValues[1] == " ") "☐ " else "☑ ") + t.groupValues[2])
                l.isNotBlank() -> Text(clean)
            }
            Md.parse(l).links.forEach { lk ->
                val tgt = v.resolve(lk.target, path)
                if (lk.embed && tgt != null) {
                    val body = v.embed(lk, path)
                    if (body.isNotBlank()) Card(Modifier.fillMaxWidth()) { Text(body, Modifier.padding(8.dp), style = MaterialTheme.typography.bodySmall) }
                } else if (tgt != null) TextButton(onClick = { onOpen(tgt) }) { Text("→ " + (lk.alias ?: Md.baseName(tgt))) }
                else Text("? " + lk.target, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}

/** Graful desenat pe cerc; atingerea unui nod deschide nota. */
@Composable
private fun GraphView(g: Graph, center: String?, onOpen: (String) -> Unit, modifier: Modifier) {
    val color = MaterialTheme.colorScheme.primary
    val edgeColor = MaterialTheme.colorScheme.outline
    val dot = MaterialTheme.colorScheme.tertiary
    val n = g.nodes.size
    if (n == 0) { Box(modifier, contentAlignment = Alignment.Center) { Text(I18n.t("v_no_results")) }; return }
    fun pos(i: Int, w: Float, h: Float): Offset {
        if (g.nodes[i] == center) return Offset(w / 2, h / 2)
        val others = g.nodes.filter { it != center }
        val k = others.indexOf(g.nodes[i])
        val a = 2 * Math.PI * k / others.size.coerceAtLeast(1)
        val r = minOf(w, h) * 0.38f
        return Offset(w / 2 + (r * cos(a)).toFloat(), h / 2 + (r * sin(a)).toFloat())
    }
    Canvas(modifier.pointerInput(g, center) {
        detectTapGestures { tap ->
            var best = -1; var bd = 1e9f
            for (i in 0 until n) { val p = pos(i, size.width.toFloat(), size.height.toFloat()); val d = (p - tap).getDistance(); if (d < bd) { bd = d; best = i } }
            if (best >= 0 && bd < 60f) onOpen(g.nodes[best])
        }
    }) {
        val idx = g.nodes.withIndex().associate { it.value to it.index }
        for (e in g.edges) {
            val a = idx[e.from] ?: continue; val b = idx[e.to] ?: continue
            drawLine(edgeColor, pos(a, size.width, size.height), pos(b, size.width, size.height), strokeWidth = 2f)
        }
        val paint = android.graphics.Paint().apply { textSize = 28f; isAntiAlias = true; this.color = android.graphics.Color.GRAY }
        for (i in 0 until n) {
            val p = pos(i, size.width, size.height)
            drawCircle(if (g.nodes[i] == center) dot else color, if (g.nodes[i] == center) 18f else 11f, p)
            drawContext.canvas.nativeCanvas.drawText(Md.baseName(g.nodes[i]).take(18), p.x + 14f, p.y - 12f, paint)
        }
    }
}

/** Tablă Kanban: coloane `## Nume` cu carduri `- [ ] text`; mutarea unui card rescrie nota. */
@Composable
private fun BoardView(text: String, onChange: (String) -> Unit) {
    val cols = Kanban.parse(text)
    var adding by remember { mutableStateOf(mapOf<Int, String>()) }
    Row(Modifier.fillMaxSize().horizontalScroll(rememberScrollState()).padding(8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        cols.forEachIndexed { ci, c ->
            Card(Modifier.width(230.dp)) {
                Column(Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(c.name + " (" + c.cards.size + ")", style = MaterialTheme.typography.titleSmall)
                    c.cards.forEachIndexed { i, card ->
                        Card(Modifier.fillMaxWidth()) {
                            Column(Modifier.padding(8.dp)) {
                                Text(card)
                                Row {
                                    if (ci > 0) TextButton(onClick = { onChange(Kanban.rewrite(text, Kanban.move(cols, ci, i, ci - 1))) }) { Text("←") }
                                    if (ci < cols.size - 1) TextButton(onClick = { onChange(Kanban.rewrite(text, Kanban.move(cols, ci, i, ci + 1))) }) { Text("→") }
                                    TextButton(onClick = { onChange(Kanban.rewrite(text, cols.mapIndexed { k, x -> if (k == ci) KColumn(x.name, x.cards.filterIndexed { j, _ -> j != i }) else x })) }) { Text("✕") }
                                }
                            }
                        }
                    }
                    OutlinedTextField(adding[ci] ?: "", { adding = adding + (ci to it) }, singleLine = true, label = { Text("+") }, modifier = Modifier.fillMaxWidth())
                    TextButton(enabled = (adding[ci] ?: "").isNotBlank(), onClick = {
                        val add = (adding[ci] ?: "").trim()
                        adding = adding - ci
                        onChange(Kanban.rewrite(text, cols.mapIndexed { k, x -> if (k == ci) KColumn(x.name, x.cards + add) else x }))
                    }) { Text(I18n.t("add")) }
                }
            }
        }
    }
}
