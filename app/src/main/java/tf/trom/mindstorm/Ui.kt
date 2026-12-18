@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package tf.trom.mindstorm

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.Util

internal enum class Screen { HOME, SESSION, SETTINGS, VAULT }

@Composable
fun MindTheme(content: @Composable () -> Unit) {
    val scheme = if (isSystemInDarkTheme()) {
        darkColorScheme(primary = Color(0xFFB39DDB), secondary = Color(0xFF80CBC4), tertiary = Color(0xFFFFB74D))
    } else {
        lightColorScheme(primary = Color(0xFF5E35B1), secondary = Color(0xFF00796B), tertiary = Color(0xFFEF6C00))
    }
    MaterialTheme(colorScheme = scheme, content = content)
}

@Composable
fun MindApp() {
    var screen by remember { mutableStateOf(Demo.screen() ?: Screen.HOME) }
    val direction = if (I18n.rtl) LayoutDirection.Rtl else LayoutDirection.Ltr
    CompositionLocalProvider(LocalLayoutDirection provides direction) {
        MindTheme {
            Surface(Modifier.fillMaxSize()) {
                when (screen) {
                    Screen.HOME -> HomeScreen(
                        onOpen = { id -> Repo.open(id); screen = Screen.SESSION },
                        onSettings = { screen = Screen.SETTINGS },
                        onVault = { screen = Screen.VAULT },
                    )
                    Screen.SESSION -> {
                        BackHandler { Repo.close(); screen = Screen.HOME }
                        SessionScreen(onBack = { Repo.close(); screen = Screen.HOME })
                    }
                    Screen.VAULT -> VaultScreen(onBack = { screen = Screen.HOME })
                    Screen.SETTINGS -> {
                        BackHandler { screen = Screen.HOME }
                        SettingsScreen(onBack = { screen = Screen.HOME })
                    }
                }
            }
        }
    }
}

@Composable
private fun HomeScreen(onOpen: (String) -> Unit, onSettings: () -> Unit, onVault: () -> Unit) {
    val sessions by Repo.sessions.collectAsState()
    var creating by remember { mutableStateOf(Demo.shot == "new") }
    var deleting by remember { mutableStateOf<Session?>(null) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("MINDSTORM") },
                actions = {
                    TextButton(onClick = onVault) { Text(I18n.t("v_vault")) }
                    TextButton(onClick = onSettings) { Text(I18n.t("settings")) }
                },
            )
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(onClick = { creating = true }) { Text("+  " + I18n.t("new_session")) }
        },
    ) { pad ->
        if (sessions.isEmpty()) {
            Box(Modifier.padding(pad).fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
                Text(I18n.t("home_empty"), textAlign = TextAlign.Center, style = MaterialTheme.typography.bodyLarge)
            }
        } else {
            LazyColumn(
                Modifier.padding(pad).fillMaxSize(),
                contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                items(sessions, key = { it.id }) { s ->
                    Card(onClick = { onOpen(s.id) }, modifier = Modifier.fillMaxWidth()) {
                        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(s.title, style = MaterialTheme.typography.titleMedium)
                                Text(
                                    Util.isoDate(s.createdAt) + (if (s.place.isNotBlank()) " · ${s.place}" else "") +
                                        " · " + I18n.t("notes_count", s.notes.size),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.primary,
                                )
                                if (s.participants.isNotEmpty()) {
                                    Text(s.participants.joinToString(", ") { it.name }, style = MaterialTheme.typography.bodySmall)
                                }
                            }
                            TextButton(onClick = { deleting = s }) { Text("✕") }
                        }
                    }
                }
            }
        }
    }

    if (creating) {
        NewSessionDialog(onDismiss = { creating = false }, onCreate = { s -> creating = false; onOpen(s.id) })
    }
    deleting?.let { s ->
        ConfirmDialog(I18n.t("confirm_delete") + "\n" + s.title, onYes = { Repo.delete(s.id); deleting = null }, onNo = { deleting = null })
    }
}

@Composable
private fun NewSessionDialog(onDismiss: () -> Unit, onCreate: (Session) -> Unit) {
    var title by remember { mutableStateOf("") }
    var place by remember { mutableStateOf("") }
    var people by remember { mutableStateOf("") }
    var consent by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(I18n.t("new_session")) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(title, { title = it }, label = { Text(I18n.t("session_title")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(place, { place = it }, label = { Text(I18n.t("session_place")) }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(people, { people = it }, label = { Text(I18n.t("session_participants")) }, modifier = Modifier.fillMaxWidth())
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(consent, { consent = it })
                    Text(I18n.t("session_consent"), Modifier.weight(1f), style = MaterialTheme.typography.bodySmall)
                }
            }
        },
        confirmButton = {
            TextButton(enabled = consent, onClick = {
                onCreate(Repo.create(title, place, Util.splitNames(people), Repo.prefs.recLang, consent))
            }) { Text(I18n.t("start")) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(I18n.t("cancel")) } },
    )
}

@Composable
fun ConfirmDialog(message: String, onYes: () -> Unit, onNo: () -> Unit) {
    AlertDialog(
        onDismissRequest = onNo,
        text = { Text(message) },
        confirmButton = { TextButton(onClick = onYes) { Text(I18n.t("delete")) } },
        dismissButton = { TextButton(onClick = onNo) { Text(I18n.t("cancel")) } },
    )
}

/** Listă de limbi într-un meniu derulant; [auto] adaugă prima intrare „automat". */
@Composable
fun LangPicker(value: String, auto: Boolean, onPick: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        OutlinedButton(onClick = { open = true }) {
            Text((if (value == "auto") I18n.t("set_ui_auto") else I18n.nameOf(value)) + "  ▾")
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            if (auto) DropdownMenuItem(text = { Text(I18n.t("set_ui_auto")) }, onClick = { open = false; onPick("auto") })
            I18n.LANGS.forEach { l ->
                DropdownMenuItem(text = { Text(l.name) }, onClick = { open = false; onPick(l.code) })
            }
        }
    }
}

@Composable
fun ScrollChips(content: @Composable () -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        content()
    }
}
