package tf.trom.mindstorm

import android.content.Context
import java.util.Locale

class Prefs(ctx: Context) {
    private val sp = ctx.getSharedPreferences("mindstorm", Context.MODE_PRIVATE)

    /** "auto" sau codul unei limbi din [I18n.LANGS]. */
    var uiLang: String
        get() = sp.getString("ui_lang", "auto") ?: "auto"
        set(v) = sp.edit().putString("ui_lang", v).apply()

    /** Limba vorbită în ședințe (la ședințele noi). */
    var recLang: String
        get() = sp.getString("rec_lang", null) ?: I18n.resolve(Locale.getDefault().language)
        set(v) = sp.edit().putString("rec_lang", v).apply()

    /** "vosk" (offline, text în direct), "system" (recunoscătorul telefonului), "record" (înregistrează, transcrie mai târziu). */
    var engine: String
        get() = sp.getString("engine", "vosk") ?: "vosk"
        set(v) = sp.edit().putString("engine", v).apply()

    /** "never" (implicit "always": audio rămâne pe telefon), "week", "always". */
    var keepAudio: String
        get() = sp.getString("keep_audio", "always") ?: "always"
        set(v) = sp.edit().putString("keep_audio", v).apply()

    /** După înregistrare: o trecere Whisper de calitate maximă peste tot audio-ul, care corectează textul din direct. */
    var refine: Boolean
        get() = sp.getBoolean("refine", false)
        set(v) = sp.edit().putBoolean("refine", v).apply()

    var voiceCommands: Boolean
        get() = sp.getBoolean("voice_cmds", true)
        set(v) = sp.edit().putBoolean("voice_cmds", v).apply()

    var autoTag: Boolean
        get() = sp.getBoolean("auto_tag", false)
        set(v) = sp.edit().putBoolean("auto_tag", v).apply()

    /** Calea folderului-părinte pe calculator, pentru `cartacolibri-export.json`. */
    var cartaPath: String
        get() = sp.getString("carta_path", "") ?: ""
        set(v) = sp.edit().putString("carta_path", v.trim()).apply()

    /** URI-ul folderului ales pentru export (SAF), sau gol. */
    var exportTree: String
        get() = sp.getString("export_tree", "") ?: ""
        set(v) = sp.edit().putString("export_tree", v).apply()
}
