@file:OptIn(ExperimentalMaterial3Api::class)

package tf.trom.mindstorm

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import tf.trom.mindstorm.core.Recog
import tf.trom.mindstorm.core.VoiceCommands

@Composable
private fun Section(title: String) {
    Text(title, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(top = 12.dp))
}

@Composable
private fun Choice(selected: Boolean, label: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick), verticalAlignment = Alignment.CenterVertically) {
        RadioButton(selected = selected, onClick = onClick)
        Text(label)
    }
}

@Composable
fun SettingsScreen(onBack: () -> Unit) {
    val ctx = LocalContext.current
    val p = Repo.prefs
    var uiLang by remember { mutableStateOf(p.uiLang) }
    var recLang by remember { mutableStateOf(p.recLang) }
    var engine by remember { mutableStateOf(p.engine) }
    var keep by remember { mutableStateOf(p.keepAudio) }
    var voice by remember { mutableStateOf(p.voiceCommands) }
    var auto by remember { mutableStateOf(p.autoTag) }
    var refine by remember { mutableStateOf(p.refine) }
    var carta by remember { mutableStateOf(p.cartaPath) }
    var progress by remember { mutableStateOf<Int?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var tick by remember { mutableIntStateOf(0) }

    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val lang = recLang
            progress = 0
            Thread {
                message = try {
                    ctx.contentResolver.openInputStream(uri)?.use { Models.importZip(ctx, lang, it) }
                    I18n.t("model_imported")
                } catch (e: Exception) {
                    I18n.t("model_fail")
                }
                progress = null
                tick++
            }.start()
        }
    }

    val installed = remember(recLang, tick) { Models.installed(ctx, recLang) != null }
    val entry = Models.entry(recLang)
    val version = remember { runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "" }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(I18n.t("settings")) },
                navigationIcon = { TextButton(onClick = onBack) { Text("←") } },
            )
        },
    ) { pad ->
        Column(
            Modifier.padding(pad).verticalScroll(rememberScrollState(if (Demo.shot == "settings2") 100000 else 0)).padding(horizontal = 16.dp).padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Section(I18n.t("set_ui_lang"))
            LangPicker(uiLang, auto = true) { v ->
                uiLang = v; p.uiLang = v; I18n.load(ctx, v)
            }

            Section(I18n.t("set_rec_lang"))
            LangPicker(recLang, auto = false) { v -> recLang = v; p.recLang = v }

            Section(I18n.t("set_engine"))
            Choice(engine == "vosk", I18n.t("eng_vosk")) { engine = "vosk"; p.engine = "vosk" }
            Choice(engine == "system", I18n.t("eng_system")) { engine = "system"; p.engine = "system" }
            Choice(engine == "record", I18n.t("eng_record")) { engine = "record"; p.engine = "record" }
            Text(I18n.t("eng_hint"), style = MaterialTheme.typography.bodySmall)

            Section(I18n.t("set_model") + " — " + I18n.nameOf(recLang))
            when {
                installed -> Text(I18n.t("model_ok"))
                // fără model Vosk: dacă Whisper e disponibil, secțiunea Whisper de mai jos e calea; altfel mesajul vechi
                entry == null -> if (!(Recog.whisperCode(recLang) != null && WhisperLib.available())) Text(I18n.t("model_none"))
                else -> Text(I18n.t("model_missing"))
            }
            val pr = progress
            if (pr != null) Text(I18n.t("model_dl", pr))
            if (entry != null && !installed && pr == null) {
                Button(onClick = {
                    progress = 0
                    Thread {
                        message = try {
                            Models.download(ctx, entry) { progress = it }
                            I18n.t("model_ok")
                        } catch (e: Exception) {
                            I18n.t("model_fail")
                        }
                        progress = null
                        tick++
                    }.start()
                }) { Text(I18n.t("model_get", entry.mb)) }
            }
            OutlinedButton(enabled = pr == null, onClick = { importer.launch(arrayOf("application/zip", "application/octet-stream")) }) {
                Text(I18n.t("model_import"))
            }

            Recog.approxOf(recLang)?.let { Text(I18n.t("model_approx", I18n.nameOf(it)), style = MaterialTheme.typography.bodySmall) }
            if (Recog.whisperCode(recLang) != null && WhisperLib.available()) {
                Section(I18n.t("model_whisper"))
                for (w in Models.whisperCatalog) {
                    val have = remember(tick) { Models.whisperInstalledEntry(ctx, w) }
                    if (have) {
                        Text("${w.file} — " + I18n.t("model_ok"))
                    } else if (pr == null) {
                        Button(onClick = {
                            progress = 0
                            Thread {
                                message = try {
                                    Models.downloadWhisper(ctx, w) { progress = it }
                                    I18n.t("model_ok")
                                } catch (e: Exception) {
                                    I18n.t("model_fail")
                                }
                                progress = null
                                tick++
                            }.start()
                        }) { Text("${w.file} — " + I18n.t("model_get", w.mb)) }
                    }
                }
            }
            if (WhisperLib.available()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(I18n.t("set_refine"), Modifier.weight(1f))
                    Switch(refine, { refine = it; p.refine = it })
                }
                Text(I18n.t("set_refine_hint"), style = MaterialTheme.typography.bodySmall)
            }
            message?.let { Text(it, style = MaterialTheme.typography.bodySmall) }

            Section(I18n.t("set_audio"))
            Choice(keep == "never", I18n.t("aud_never")) { keep = "never"; p.keepAudio = "never" }
            Choice(keep == "week", I18n.t("aud_week")) { keep = "week"; p.keepAudio = "week" }
            Choice(keep == "always", I18n.t("aud_always")) { keep = "always"; p.keepAudio = "always" }

            Section(I18n.t("set_sorting"))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(I18n.t("set_voice"), Modifier.weight(1f))
                Switch(voice, { voice = it; p.voiceCommands = it })
            }
            Text(
                I18n.t("set_voice_hint", VoiceCommands.example(recLang)),
                style = MaterialTheme.typography.bodySmall,
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(I18n.t("set_autotag"), Modifier.weight(1f))
                Switch(auto, { auto = it; p.autoTag = it })
            }

            Section(I18n.t("set_carta"))
            OutlinedTextField(
                carta, { carta = it; p.cartaPath = it }, label = { Text(I18n.t("set_carta_path")) },
                singleLine = true, modifier = Modifier.fillMaxWidth(),
            )
            Text(I18n.t("exp_hint"), style = MaterialTheme.typography.bodySmall)

            HorizontalDivider(Modifier.padding(vertical = 8.dp))
            Section(I18n.t("about"))
            Text("MINDSTORM $version · Apache-2.0", style = MaterialTheme.typography.bodyMedium)
            Text(I18n.t("about_text"), style = MaterialTheme.typography.bodySmall)
        }
    }
}
