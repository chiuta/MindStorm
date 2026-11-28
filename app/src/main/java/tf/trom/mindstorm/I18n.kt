package tf.trom.mindstorm

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import org.json.JSONObject
import tf.trom.mindstorm.core.ReportLabels
import java.util.Locale

data class Lang(val code: String, val name: String)

/**
 * Traduceri proprii: `assets/i18n/<cod>.json`, independente de sistemul de resurse Android, ca să
 * meargă și limbile pe care Android nu le cunoaște (crh, rmy, rue, yi...). Cheile lipsă cad pe engleză.
 */
object I18n {
    /** Cele 27 de limbi: nucleul de 8, apoi celelalte, ca la ERATA. */
    val LANGS = listOf(
        Lang("ro", "Română"), Lang("en", "English"), Lang("fr", "Français"), Lang("it", "Italiano"),
        Lang("es", "Español"), Lang("pt", "Português"), Lang("de", "Deutsch"), Lang("hu", "Magyar"),
        Lang("bg", "Български"), Lang("crh", "Qırımtatarca"), Lang("cs", "Čeština"), Lang("el", "Ελληνικά"),
        Lang("eo", "Esperanto"), Lang("hr", "Hrvatski"), Lang("hy", "Հայերեն"), Lang("la", "Latina"),
        Lang("mk", "Македонски"), Lang("pl", "Polski"), Lang("rmy", "Romani"), Lang("ru", "Русский"),
        Lang("rue", "Русиньскый"), Lang("sk", "Slovenčina"), Lang("sq", "Shqip"), Lang("sr", "Српски"),
        Lang("tr", "Türkçe"), Lang("uk", "Українська"), Lang("yi", "ייִדיש"),
    )

    private val RTL = setOf("yi")

    private var en: Map<String, String> = emptyMap()
    private var cur: Map<String, String> = emptyMap()
    private var version by mutableIntStateOf(0)

    var code: String = "en"
        private set

    val rtl: Boolean
        get() {
            @Suppress("UNUSED_VARIABLE") val v = version // reactiv la schimbarea limbii
            return code in RTL
        }

    fun nameOf(code: String): String = LANGS.firstOrNull { it.code == code }?.name ?: code

    /** „auto" -> limba telefonului dacă o știm, altfel engleză. */
    fun resolve(pref: String): String {
        // Android vechi dă „ji" pentru idiș
        val want = if (pref == "auto") Locale.getDefault().language.let { if (it == "ji") "yi" else it } else pref
        return LANGS.firstOrNull { it.code == want }?.code ?: "en"
    }

    fun load(ctx: Context, pref: String) {
        val c = resolve(pref)
        if (en.isEmpty()) en = read(ctx, "en")
        cur = if (c == "en") en else read(ctx, c)
        code = c
        version++
    }

    private fun read(ctx: Context, c: String): Map<String, String> = try {
        val o = JSONObject(ctx.assets.open("i18n/$c.json").bufferedReader(Charsets.UTF_8).use { it.readText() })
        o.keys().asSequence().associateWith { o.getString(it) }
    } catch (e: Exception) {
        emptyMap()
    }

    fun t(key: String): String {
        @Suppress("UNUSED_VARIABLE") val v = version // face compoziția să reacționeze la schimbarea limbii
        return cur[key] ?: en[key] ?: key
    }

    fun t(key: String, vararg args: Any): String = try {
        String.format(Locale.ROOT, t(key), *args)
    } catch (e: Exception) {
        t(key)
    }

    fun reportLabels() = ReportLabels(
        date = t("rep_date"), place = t("rep_place"), participants = t("rep_participants"),
        duration = t("rep_duration"), decisions = t("kind_decision_pl"), actions = t("kind_action_pl"),
        questions = t("kind_question_pl"), risks = t("kind_risk_pl"), byImportance = t("rep_by_importance"),
        important = t("imp_important"), principle = t("imp_principle"), trial = t("imp_trial"),
        unsorted = t("imp_none"), transcript = t("rep_transcript"), noSpeaker = t("no_speaker"),
        generated = t("rep_generated"), summary = t("rep_summary"),
    )
}
