@file:OptIn(ExperimentalMaterial3Api::class)

package tf.trom.mindstorm

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import tf.trom.mindstorm.core.Importance
import tf.trom.mindstorm.core.Kind
import tf.trom.mindstorm.core.Note
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.vault.Md
import tf.trom.mindstorm.core.Util

private enum class ViewMode { TIME, IMPORTANCE, KIND, SPEAKER, STARRED }

private sealed interface Row2 {
    data class Head(val title: String) : Row2
    data class Item(val note: Note) : Row2
}

/** Aranjarea notelor după criteriul ales: cronologic (cele noi sus), importanță, tip, vorbitor, favorite. */
private fun arrange(s: Session, mode: ViewMode): List<Row2> {
    val out = ArrayList<Row2>()
    fun group(title: String, list: List<Note>) {
        if (list.isEmpty()) return
        out.add(Row2.Head("$title · ${list.size}"))
        list.sortedBy { it.atMs }.forEach { out.add(Row2.Item(it)) }
    }
    when (mode) {
        ViewMode.TIME -> s.notes.sortedByDescending { it.atMs }.forEach { out.add(Row2.Item(it)) }
        ViewMode.STARRED -> s.notes.filter { it.starred }.sortedBy { it.atMs }.forEach { out.add(Row2.Item(it)) }
        ViewMode.IMPORTANCE -> Importance.entries.sortedBy { it.rank }.forEach { i ->
            group(I18n.t("imp_" + i.key), s.notes.filter { it.importance == i })
        }
        ViewMode.KIND -> listOf(Kind.DECISION, Kind.ACTION, Kind.QUESTION, Kind.RISK, Kind.NOTE).forEach { k ->
            group(I18n.t("kind_" + k.key + "_pl"), s.notes.filter { it.kind == k })
        }
        ViewMode.SPEAKER -> {
            s.participants.forEach { p -> group(p.name, s.notes.filter { it.speakerId == p.id }) }
            group(I18n.t("no_speaker"), s.notes.filter { n -> s.participants.none { it.id == n.speakerId } })
        }
    }
    return out
}

@Composable
fun SessionScreen(onBack: () -> Unit) {
    val ctx = LocalContext.current
    val cur by Repo.current.collectAsState()
    val session = cur
    if (session == null) {
        LaunchedEffect(Unit) { onBack() }
        return
    }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { NotePlayer.stop() } }
    val speaker by Repo.speaker.collectAsState()
    val rec by Rec.ui.collectAsState()
    val running = rec.running && rec.sessionId == session.id
    val busyElsewhere = rec.running && rec.sessionId != session.id

    var mode by remember { mutableStateOf(when (Demo.shot) { "importance" -> ViewMode.IMPORTANCE; "kind" -> ViewMode.KIND; "speaker" -> ViewMode.SPEAKER; "starred" -> ViewMode.STARRED; else -> ViewMode.TIME }) }
    var typed by remember { mutableStateOf("") }
    var editing by remember { mutableStateOf<Note?>(null) }
    var deleting by remember { mutableStateOf<Note?>(null) }
    var addingPerson by remember { mutableStateOf(false) }
    var exporting by remember { mutableStateOf(Demo.shot == "export") }

    fun startRecording() = RecordingService.start(ctx, session.id)

    val perms = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { res ->
        if (res[Manifest.permission.RECORD_AUDIO] == true) startRecording()
        else Rec.update { it.copy(error = "err_no_perm") }
    }

    fun toggleRecording() {
        if (running) {
            RecordingService.stop(ctx)
            return
        }
        Rec.update { it.copy(error = null) }
        val need = buildList {
            add(Manifest.permission.RECORD_AUDIO)
            if (Build.VERSION.SDK_INT >= 33) add(Manifest.permission.POST_NOTIFICATIONS)
        }.filter { ContextCompat.checkSelfPermission(ctx, it) != PackageManager.PERMISSION_GRANTED }
        if (need.isEmpty()) startRecording() else perms.launch(need.toTypedArray())
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(session.title, maxLines = 1) },
                navigationIcon = { TextButton(onClick = onBack) { Text("←") } },
                actions = { TextButton(onClick = { exporting = true }) { Text(I18n.t("export")) } },
            )
        },
    ) { pad ->
        LazyColumn(
            Modifier.padding(pad).fillMaxSize(),
            contentPadding = PaddingValues(16.dp, 4.dp, 16.dp, 32.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            // --- cine vorbește
            item {
                Column {
                    Text(I18n.t("who_speaks"), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
                    ScrollChips {
                        session.participants.forEach { p ->
                            FilterChip(
                                selected = speaker == p.id,
                                onClick = { Repo.speaker.value = if (speaker == p.id) null else p.id },
                                label = { Text(p.name) },
                            )
                        }
                        AssistChip(onClick = { addingPerson = true }, label = { Text("+") })
                    }
                }
            }
            // --- înregistrare
            item {
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Button(
                                onClick = { toggleRecording() },
                                enabled = !busyElsewhere && !(rec.loading && !running),
                            ) { Text(if (running) "■  " + I18n.t("rec_stop") else "●  " + I18n.t("rec_start")) }
                            Spacer(Modifier.width(16.dp))
                            Text(
                                Util.clock(session.recordedMs + if (running) rec.elapsedMs else 0),
                                style = MaterialTheme.typography.titleLarge,
                            )
                        }
                        if (running && rec.loading) Text(I18n.t("rec_loading"), style = MaterialTheme.typography.bodySmall)
                        if (running && rec.partial.isNotBlank()) {
                            Text(rec.partial, fontStyle = FontStyle.Italic, color = MaterialTheme.colorScheme.secondary)
                        }
                        rec.error?.let { Text(I18n.t(it), color = MaterialTheme.colorScheme.error) }
                    }
                }
            }
            // --- notă tastată
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        typed, { typed = it }, modifier = Modifier.weight(1f),
                        placeholder = { Text(I18n.t("typed_hint")) },
                    )
                    Spacer(Modifier.width(8.dp))
                    Button(enabled = typed.isNotBlank(), onClick = {
                        Repo.onUtterance(session.id, typed, Repo.nowMs(session.id), "typed")
                        typed = ""
                    }) { Text(I18n.t("add")) }
                }
            }
            // --- înregistrări în așteptare
            if (session.pendingAudio.isNotEmpty()) {
                item {
                    Card(Modifier.fillMaxWidth()) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(I18n.t("pending_audio", session.pendingAudio.size))
                            Button(enabled = !rec.transcribing, onClick = { Transcriber.run(ctx, session.id) }) {
                                Text(if (rec.transcribing) I18n.t("transcribing") + " ${rec.progress}%" else I18n.t("transcribe_now"))
                            }
                        }
                    }
                }
            }
            if (session.refineQueue.isNotEmpty() && !rec.running) {
                item {
                    Card(Modifier.fillMaxWidth()) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(I18n.t("set_refine"))
                            Button(enabled = !rec.transcribing, onClick = { Thread { Transcriber.refineSession(ctx.applicationContext, session.id) }.start() }) {
                                Text(if (rec.transcribing) I18n.t("transcribing") + " ${rec.progress}%" else I18n.t("transcribe_now"))
                            }
                        }
                    }
                }
            }
            // --- criteriul de ordonare
            item {
                ScrollChips {
                    ViewMode.entries.forEach { m ->
                        FilterChip(
                            selected = mode == m,
                            onClick = { mode = m },
                            label = { Text(I18n.t("view_" + m.name.lowercase())) },
                        )
                    }
                }
            }
            // --- notele
            val rows = arrange(session, mode)
            items(rows, key = { r -> if (r is Row2.Item) r.note.id else (r as Row2.Head).title }) { r ->
                when (r) {
                    is Row2.Head -> Text(
                        r.title, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.padding(top = 8.dp),
                    )
                    is Row2.Item -> NoteCard(session, r.note, onEdit = { editing = r.note }, onDelete = { deleting = r.note })
                }
            }
        }
    }

    editing?.let { n ->
        var text by remember(n.id) { mutableStateOf(n.text) }
        AlertDialog(
            onDismissRequest = { editing = null },
            title = { Text(I18n.t("edit")) },
            text = { OutlinedTextField(text, { text = it }, modifier = Modifier.fillMaxWidth()) },
            confirmButton = {
                TextButton(enabled = text.isNotBlank(), onClick = {
                    Repo.updateNote(n.id) { it.copy(text = text.trim(), source = if (it.source == "typed") "typed" else "edited") }
                    editing = null
                }) { Text(I18n.t("save")) }
            },
            dismissButton = { TextButton(onClick = { editing = null }) { Text(I18n.t("cancel")) } },
        )
    }
    deleting?.let { n ->
        ConfirmDialog(I18n.t("confirm_delete") + "\n" + n.text.take(80), onYes = { Repo.deleteNote(n.id); deleting = null }, onNo = { deleting = null })
    }
    if (addingPerson) {
        var name by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { addingPerson = false },
            title = { Text(I18n.t("add_participant")) },
            text = { OutlinedTextField(name, { name = it }, singleLine = true, label = { Text(I18n.t("participant_name")) }) },
            confirmButton = {
                TextButton(enabled = name.isNotBlank(), onClick = { Repo.addParticipant(name); addingPerson = false }) { Text(I18n.t("add")) }
            },
            dismissButton = { TextButton(onClick = { addingPerson = false }) { Text(I18n.t("cancel")) } },
        )
    }
    if (exporting) ExportDialog(session, onClose = { exporting = false })
}

@Composable
private fun NoteCard(session: Session, n: Note, onEdit: () -> Unit, onDelete: () -> Unit) {
    var menu by remember { mutableStateOf(false) }
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    Util.clock(n.atMs) + if (n.source == "typed") " ✎" else "",
                    style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary,
                )
                Spacer(Modifier.width(8.dp))
                Box {
                    TextButton(onClick = { menu = true }, contentPadding = PaddingValues(horizontal = 8.dp)) {
                        Text((session.speakerName(n.speakerId) ?: I18n.t("no_speaker")) + " ▾")
                    }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(text = { Text(I18n.t("no_speaker")) }, onClick = {
                            menu = false; Repo.updateNote(n.id) { it.copy(speakerId = null) }
                        })
                        session.participants.forEach { p ->
                            DropdownMenuItem(text = { Text(p.name) }, onClick = {
                                menu = false; Repo.updateNote(n.id) { it.copy(speakerId = p.id) }
                            })
                        }
                    }
                }
                Spacer(Modifier.weight(1f))
                val spot = remember(session.audioFiles, n.atMs) { NotePlayer.spot(session, n.atMs) }
                if (spot != null) {
                    TextButton(onClick = { NotePlayer.toggle(n.id, spot) }) { Text(if (NotePlayer.playing == n.id) "⏹" else "▶") }
                    TextButton(onClick = { NotePlayer.cycleSpeed() }, contentPadding = PaddingValues(horizontal = 4.dp)) { Text(NotePlayer.speedLabel, style = MaterialTheme.typography.labelSmall) }
                }
                TextButton(onClick = { Repo.updateNote(n.id) { it.copy(starred = !it.starred) } }) { Text(if (n.starred) "★" else "☆") }
            }
            Text(n.text, style = MaterialTheme.typography.bodyLarge)
            ScrollChips {
                listOf(Importance.IMPORTANT, Importance.PRINCIPLE, Importance.TRIAL).forEach { i ->
                    FilterChip(
                        selected = n.importance == i,
                        onClick = { Repo.updateNote(n.id) { it.copy(importance = if (it.importance == i) Importance.NONE else i) } },
                        label = { Text(I18n.t("imp_" + i.key)) },
                    )
                }
            }
            ScrollChips {
                listOf(Kind.DECISION, Kind.ACTION, Kind.QUESTION, Kind.RISK).forEach { k ->
                    FilterChip(
                        selected = n.kind == k,
                        onClick = { Repo.updateNote(n.id) { it.copy(kind = if (it.kind == k) Kind.NOTE else k) } },
                        label = { Text(I18n.t("kind_" + k.key)) },
                    )
                }
            }
            Row {
                TextButton(onClick = onEdit) { Text(I18n.t("edit")) }
                TextButton(onClick = onDelete) { Text(I18n.t("delete")) }
            }
        }
    }
}

@Composable
private fun ExportDialog(session: Session, onClose: () -> Unit) {
    val ctx = LocalContext.current
    var tree by remember { mutableStateOf(Repo.prefs.exportTree) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri: Uri? ->
        if (uri != null) {
            runCatching {
                ctx.contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
            }
            Repo.prefs.exportTree = uri.toString()
            tree = uri.toString()
        }
    }
    fun toast(msg: String) = Toast.makeText(ctx, msg, Toast.LENGTH_LONG).show()

    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(I18n.t("export")) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(I18n.t("exp_hint"), style = MaterialTheme.typography.bodySmall)
                Button(onClick = { Exporter.shareBundle(ctx, session) }, modifier = Modifier.fillMaxWidth()) { Text(I18n.t("exp_zip")) }
                if (tree.isNotEmpty()) {
                    Button(onClick = {
                        try {
                            toast(I18n.t("exp_done", Exporter.saveToTree(ctx, session, Uri.parse(tree))))
                        } catch (e: Exception) {
                            toast(I18n.t("exp_failed"))
                        }
                    }, modifier = Modifier.fillMaxWidth()) { Text(I18n.t("exp_folder_save")) }
                }
                OutlinedButton(onClick = { pick.launch(null) }, modifier = Modifier.fillMaxWidth()) { Text(I18n.t("exp_folder_pick")) }
                OutlinedButton(onClick = { toast(I18n.t("v_saved", Md.baseName(VaultRepo.fromSession(session)))) }, modifier = Modifier.fillMaxWidth()) { Text(I18n.t("v_from_session")) }
                OutlinedButton(onClick = { Exporter.shareReport(ctx, session, "md") }, modifier = Modifier.fillMaxWidth()) { Text(I18n.t("exp_md")) }
                OutlinedButton(onClick = { Exporter.shareReport(ctx, session, "html") }, modifier = Modifier.fillMaxWidth()) { Text(I18n.t("exp_html")) }
                OutlinedButton(onClick = { Exporter.shareReport(ctx, session, "txt") }, modifier = Modifier.fillMaxWidth()) { Text(I18n.t("exp_txt")) }
            }
        },
        confirmButton = { TextButton(onClick = onClose) { Text(I18n.t("ok")) } },
    )
}
