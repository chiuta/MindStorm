@file:OptIn(ExperimentalMaterial3Api::class)

package tf.trom.mindstorm

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import tf.trom.mindstorm.core.vault.Act
import tf.trom.mindstorm.core.vault.Cmd
import tf.trom.mindstorm.core.vault.Commands
import tf.trom.mindstorm.core.vault.Ctx
import tf.trom.mindstorm.core.vault.Opts
import tf.trom.mindstorm.core.vault.Out
import tf.trom.mindstorm.core.vault.RB
import tf.trom.mindstorm.core.vault.RItem
import tf.trom.mindstorm.core.vault.Report

/** Lipiciul dintre comenzile din nucleu (Commands) și ecran: contextul, aplicarea rezultatelor, clipboard. */
object VaultCmds {
    /** Texte care încep cu „@” sunt chei de traducere: `@cheie|arg1|@arg2` (argumentele cu „@” se traduc și ele). */
    fun tr(s: String): String {
        if (!s.startsWith("@")) return s
        val parts = s.substring(1).split("|")
        if (parts.size == 1) return I18n.t(parts[0])
        val args = parts.drop(1).map { if (it.startsWith("@")) I18n.t(it.substring(1)) else it }
        return I18n.t(parts[0], *args.toTypedArray())
    }

    /** Eticheta unei alegeri dintr-o listă: tradusă dacă există cheia `ch_<valoare>`, altfel valoarea însăși. */
    fun choice(ch: String): String {
        if (ch.isEmpty()) return "–"
        val k = "ch_$ch"
        val t = I18n.t(k)
        return if (t == k) ch else t
    }

    /** Comenzile care citesc un text din afară (import): primesc și butonul „Alege un fișier”. */
    fun takesFile(id: String): Boolean = id.startsWith("import_") || id == "bib_import"

    fun clip(c: Context): String = try {
        val cm = c.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(c)?.toString() ?: ""
    } catch (e: Exception) { "" }

    fun copy(c: Context, text: String) {
        val cm = c.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("MINDSTORM", text))
    }

    fun toast(c: Context, s: String) { Toast.makeText(c, tr(s), Toast.LENGTH_SHORT).show() }

    /** Aplică un rezultat. onEdit: înlocuiește textul din editor; onOpen: deschide o notă; onReport: arată un raport. */
    fun apply(c: Context, out: Out, onEdit: (Out.Edit) -> Unit, onOpen: (String) -> Unit, onReport: (Report) -> Unit, onPut: (Out.Put) -> Unit = {}, depth: Int = 0) {
        when (out) {
            is Out.Edit -> onEdit(out)
            is Out.Put -> {
                VaultRepo.applyPut(out)
                onPut(out)
                out.msg?.let { toast(c, it) }
                out.open?.let { onOpen(it) }
                val th = out.then
                if (th != null && depth < 3) apply(c, Commands.run(th.cmd, VaultRepo.ctx(null, "", 0, 0), th.args), onEdit, onOpen, onReport, onPut, depth + 1)
            }
            is Out.Show -> onReport(out.report)
            is Out.Msg -> toast(c, out.text)
            is Out.Share -> Exporter.shareBytes(c, out.name, out.bytes, out.mime)
            is Out.Clip -> { copy(c, out.text); toast(c, out.msg ?: "@m_copied") }
            is Out.Fail -> toast(c, out.text)
        }
    }
}

/** Paleta de comenzi: căutare în nume, apoi (dacă e nevoie) parametri; rezultatul merge la [onOut]. */
@Composable
fun CommandPalette(ctx: () -> Ctx, hasNote: Boolean, onOut: (Out) -> Unit, onDismiss: () -> Unit) {
    var q by remember { mutableStateOf("") }
    var picked by remember { mutableStateOf<Cmd?>(null) }
    @Suppress("UNUSED_VARIABLE") val rev by VaultRepo.rev.collectAsState()
    val p = picked
    if (p != null) {
        ParamsDialog(p, ctx(), onDismiss = { picked = null }, onRun = { args, file ->
            onDismiss()
            val c0 = ctx()
            onOut(Commands.run(p.id, if (file != null) c0.withClip(file) else c0, args))
        })
        return
    }
    val list = Commands.available(VaultRepo.options, hasNote)
    val shown = list.filter { q.isBlank() || I18n.t("c_" + it.id).contains(q, true) || it.id.contains(q, true) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { OutlinedTextField(q, { q = it }, label = { Text(I18n.t("v_commands")) }, singleLine = true, modifier = Modifier.fillMaxWidth()) },
        text = {
            if (shown.isEmpty()) Text(I18n.t("v_no_results")) else LazyColumn {
                items(shown, key = { it.id }) { c ->
                    Text(
                        I18n.t("c_" + c.id),
                        Modifier.fillMaxWidth().clickable {
                            if (c.params(ctx()).isEmpty() && !VaultCmds.takesFile(c.id)) { onDismiss(); onOut(Commands.run(c.id, ctx(), emptyMap())) } else picked = c
                        }.padding(vertical = 12.dp),
                    )
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(I18n.t("cancel")) } },
    )
}

@Composable
private fun ParamsDialog(cmd: Cmd, ctx: Ctx, onDismiss: () -> Unit, onRun: (Map<String, String>, String?) -> Unit) {
    val ps = cmd.params(ctx)
    val vals = remember { mutableStateMapOf<String, String>().also { m -> ps.forEach { m[it.key] = it.def } } }
    val lc = LocalContext.current
    var fileText by remember { mutableStateOf<String?>(null) }
    var fileName by remember { mutableStateOf("") }
    val chooser = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val txt = try { lc.contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) } } catch (e: Exception) { null }
            if (txt != null) { fileText = txt; fileName = uri.lastPathSegment?.substringAfterLast('/') ?: "" }
        }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(I18n.t("c_" + cmd.id)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.verticalScroll(rememberScrollState())) {
                if (VaultCmds.takesFile(cmd.id)) {
                    TextButton(onClick = { chooser.launch(arrayOf("*/*")) }) { Text(I18n.t("v_choose_file")) }
                    if (fileText != null) Text(I18n.t("v_file_chosen", fileName), style = MaterialTheme.typography.bodySmall)
                }
                ps.forEach { p ->
                    if (p.choices.isEmpty()) {
                        val secret = p.key == "password"
                        OutlinedTextField(
                            vals[p.key] ?: "", { vals[p.key] = it }, label = { Text(I18n.t("p_" + p.key)) }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                            visualTransformation = if (secret) PasswordVisualTransformation() else VisualTransformation.None,
                            keyboardOptions = if (secret) KeyboardOptions(keyboardType = KeyboardType.Password) else KeyboardOptions.Default,
                        )
                    } else {
                        Text(I18n.t("p_" + p.key), style = MaterialTheme.typography.bodySmall)
                        ScrollChips {
                            p.choices.forEach { ch -> FilterChip(selected = vals[p.key] == ch, onClick = { vals[p.key] = ch }, label = { Text(VaultCmds.choice(ch)) }) }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = { onRun(vals.toMap(), fileText) }) { Text(I18n.t("v_run")) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(I18n.t("cancel")) } },
    )
}

/** Ecranul de opțiuni: fiecare funcție a modului Vault are un comutator. */
@Composable
fun OptionsScreen(onBack: () -> Unit) {
    @Suppress("UNUSED_VARIABLE") val rev by VaultRepo.rev.collectAsState()
    Scaffold(topBar = {
        TopAppBar(title = { Text(I18n.t("v_options")) }, navigationIcon = { TextButton(onClick = onBack) { Text("←") } })
    }) { pad ->
        LazyColumn(Modifier.padding(pad).fillMaxSize(), contentPadding = androidx.compose.foundation.layout.PaddingValues(12.dp)) {
            for (g in Opts.groups) {
                val os = Opts.all.filter { it.group == g }
                if (os.isEmpty()) continue
                item(key = "g_$g") { Text(I18n.t("og_$g"), style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp)) }
                items(os, key = { it.id }) { o ->
                    Row(Modifier.fillMaxWidth().padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(I18n.t("o_" + o.id), Modifier.weight(1f))
                        Switch(checked = VaultRepo.options.on(o.id), onCheckedChange = { VaultRepo.setOption(o.id, it) })
                    }
                }
            }
        }
    }
}

/** Raportul generic: titluri, liste, tabele, table de carduri, calendar lunar, text fix, diferențe. */
@Composable
fun ReportScreen(r: Report, onOpen: (String) -> Unit, onAct: (Act) -> Unit, onClose: () -> Unit) {
    Scaffold(topBar = {
        TopAppBar(title = { Text(VaultCmds.tr(r.title), maxLines = 1) }, navigationIcon = { TextButton(onClick = onClose) { Text("←") } })
    }) { pad ->
        Column(Modifier.padding(pad).fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (b in r.blocks) {
                when (b) {
                    is RB.H -> Text(VaultCmds.tr(b.text), style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 8.dp))
                    is RB.L -> b.items.forEach { ItemRow(it, onOpen, onAct) }
                    is RB.T -> TableBlock(b, onOpen)
                    is RB.Board -> Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        b.cols.forEach { (name, cards) ->
                            Card(Modifier.width(210.dp)) {
                                Column(Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(VaultCmds.tr(name) + " (" + cards.size + ")", style = MaterialTheme.typography.titleSmall)
                                    cards.forEach { ItemRow(it, onOpen, onAct) }
                                }
                            }
                        }
                    }
                    is RB.Grid -> GridBlock(b, onOpen, onAct)
                    is RB.Mono -> Text(b.text, fontFamily = FontFamily.Monospace, style = MaterialTheme.typography.bodySmall, modifier = Modifier.horizontalScroll(rememberScrollState()))
                    is RB.Diff -> Column(Modifier.horizontalScroll(rememberScrollState())) {
                        b.lines.forEach { (k, t) ->
                            Text(
                                k.toString() + " " + t, fontFamily = FontFamily.Monospace, style = MaterialTheme.typography.bodySmall,
                                color = when (k) { '+' -> Color(0xFF2E7D32); '-' -> Color(0xFFC62828); else -> MaterialTheme.colorScheme.onSurface },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ItemRow(it: RItem, onOpen: (String) -> Unit, onAct: (Act) -> Unit) {
    val act = it.act
    val path = it.path
    val tap = act != null || path != null
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f).clickable(enabled = tap) { if (act != null) onAct(act) else if (path != null) onOpen(path) }) {
            Text(VaultCmds.tr(it.text), color = if (tap) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface)
            if (it.sub.isNotBlank()) Text(VaultCmds.tr(it.sub), style = MaterialTheme.typography.bodySmall)
        }
        if (act != null && path != null) TextButton(onClick = { onOpen(path) }) { Text("↗") }
    }
}

@Composable
private fun TableBlock(b: RB.T, onOpen: (String) -> Unit) {
    Column(Modifier.horizontalScroll(rememberScrollState())) {
        Row { b.cols.forEach { Text(VaultCmds.tr(it), Modifier.width(130.dp).padding(2.dp), style = MaterialTheme.typography.labelMedium) } }
        b.rows.forEachIndexed { i, row ->
            val path = b.paths.getOrNull(i)
            Row(Modifier.clickable(enabled = path != null) { path?.let(onOpen) }) {
                row.forEach { Text(it, Modifier.width(130.dp).padding(2.dp), maxLines = 2) }
            }
        }
    }
}

@Composable
private fun GridBlock(b: RB.Grid, onOpen: (String) -> Unit, onAct: (Act) -> Unit) {
    Column {
        Row(Modifier.fillMaxWidth()) { b.head.forEach { Text(VaultCmds.tr(it), Modifier.weight(1f), style = MaterialTheme.typography.labelSmall) } }
        b.cells.chunked(7).forEach { week ->
            Row(Modifier.fillMaxWidth()) {
                for (i in 0 until 7) {
                    val c = week.getOrNull(i)
                    Box(Modifier.weight(1f).padding(1.dp).clickable(enabled = c?.path != null || c?.act != null) { if (c?.path != null) onOpen(c.path) else c?.act?.let(onAct) }) {
                        if (c != null && c.label.isNotEmpty()) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                                Text(c.label, color = if (c.path != null) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface)
                                if (c.count > 0) Text("•".repeat(minOf(c.count, 3)), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.tertiary)
                            }
                        }
                    }
                }
            }
        }
    }
}
