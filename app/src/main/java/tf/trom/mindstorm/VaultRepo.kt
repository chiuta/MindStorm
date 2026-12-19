package tf.trom.mindstorm

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.Util
import tf.trom.mindstorm.core.vault.Ctx
import tf.trom.mindstorm.core.vault.History
import tf.trom.mindstorm.core.vault.Hooks
import tf.trom.mindstorm.core.vault.MeetingNote
import tf.trom.mindstorm.core.vault.Options
import tf.trom.mindstorm.core.vault.Out
import tf.trom.mindstorm.core.vault.Plan
import tf.trom.mindstorm.core.vault.Vault
import tf.trom.mindstorm.core.vault.VaultStore
import java.io.File

/** Vault-ul de note Markdown, în `files/vault/`. Citit de interfață prin [rev] (se schimbă la fiecare modificare). */
object VaultRepo {
    private lateinit var dir: File
    var vault = Vault()
        private set
    val rev = MutableStateFlow(0)

    /** Opțiunile Vault (ce funcții sunt pornite); se rețin în preferințe. */
    var options = Options()
        private set
    private lateinit var prefs: android.content.SharedPreferences

    @Synchronized
    fun init(ctx: Context) {
        if (::dir.isInitialized) return
        dir = File(ctx.applicationContext.filesDir, "vault").apply { mkdirs() }
        prefs = ctx.applicationContext.getSharedPreferences("vault", Context.MODE_PRIVATE)
        options = Options.load(prefs.getString("opts", "") ?: "")
        vault = VaultStore.load(dir)
        rev.update { it + 1 }
    }

    @Synchronized
    fun setOption(id: String, on: Boolean) {
        options.set(id, on)
        prefs.edit().putString("opts", options.dump()).apply()
        rev.update { it + 1 }
    }

    /** Istoricul se ține doar pentru note (nu pentru fișierele ascunse) și doar cu opțiunea `hist_auto` pornită. */
    private fun keepsHistory(path: String): Boolean = !path.startsWith(".") && options.on("hist_auto")

    /** Aplică un plan al istoricului: scrie și șterge fișierele `.history/…` pe disc și în vault. */
    private fun persist(plan: Plan) {
        if (plan.isEmpty) return
        for ((p, t) in plan.write) VaultStore.save(dir, p, t)
        for (p in plan.delete) VaultStore.delete(dir, p)
        plan.apply(vault)
    }

    @Synchronized
    fun save(path: String, text: String) {
        val old = vault.text(path)
        val t = Hooks.beforeSave(path, text, old, options, today())
        if (keepsHistory(path)) persist(History.onSave(vault, path, old, t, today(), time()))
        VaultStore.save(dir, path, t)
        vault.put(path, t)
        rev.update { it + 1 }
    }

    /** Aplică rezultatul unei comenzi care schimbă vault-ul: redenumiri, apoi scrieri, apoi ștergeri. */
    @Synchronized
    fun applyPut(p: Out.Put) {
        for ((a, b) in p.rename) rename(a, b)
        for ((path, text) in p.write) save(path, text)
        for (path in p.delete) delete(path)
    }

    fun time(): String = Util.isoDateTime(System.currentTimeMillis()).substring(11, 16)

    /** Contextul pentru o comandă: nota deschisă (sau null), textul și selecția din editor. */
    fun ctx(path: String?, text: String, s: Int, e: Int, clip: String = ""): Ctx =
        Ctx(vault, path, text, minOf(s, e).coerceIn(0, text.length), maxOf(s, e).coerceIn(0, text.length), today(), time(), I18n.code, options, clip, VaultCmds::tr)

    /** Scrie un fișier care nu e notă Markdown (de ex. .canvas), fără să-l pună în index. */
    @Synchronized
    fun saveRaw(path: String, text: String) { VaultStore.save(dir, path, text) }

    /** Doar pentru modul demo: golește vault-ul. */
    @Synchronized
    fun clear() {
        for (p in vault.paths + vault.hidden()) { VaultStore.delete(dir, p); vault.remove(p) }
        rev.update { it + 1 }
    }

    @Synchronized
    fun delete(path: String) {
        if (keepsHistory(path)) persist(History.onDelete(vault, path, today(), time()))
        VaultStore.delete(dir, path)
        vault.remove(path)
        rev.update { it + 1 }
    }

    /** Redenumește și rescrie pe disc toate notele ale căror legături s-au schimbat. */
    @Synchronized
    fun rename(old: String, new: String): Int {
        val before = vault.paths.associateWith { vault.text(it) }
        val n = vault.rename(old, new)
        if (keepsHistory(old)) persist(History.onRename(vault, old, new))
        VaultStore.delete(dir, old)
        for (p in vault.paths) if (p == new || before[p] != vault.text(p)) VaultStore.save(dir, p, vault.text(p) ?: "")
        rev.update { it + 1 }
        return n
    }

    fun today(): String = Util.isoDate(System.currentTimeMillis())

    @Synchronized
    fun daily(): String {
        val p = vault.dailyPath(today())
        if (vault.text(p) == null) save(vault.ensureDaily(today()), vault.text(vault.dailyPath(today())) ?: "")
        return p
    }

    @Synchronized
    fun fromSession(s: Session): String {
        val p = MeetingNote.path(s)
        save(p, MeetingNote.render(s))
        return p
    }

    @Synchronized
    fun createMissing(): Int {
        val made = vault.createMissing()
        for (p in made) VaultStore.save(dir, p, vault.text(p) ?: "")
        rev.update { it + 1 }
        return made.size
    }

    @Synchronized
    fun importZip(data: ByteArray): Int {
        val v = VaultStore.unzip(data)
        for (p in v.paths) { VaultStore.save(dir, p, v.text(p) ?: ""); vault.put(p, v.text(p) ?: "") }
        rev.update { it + 1 }
        return v.size
    }
}
