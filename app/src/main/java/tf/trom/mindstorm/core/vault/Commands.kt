package tf.trom.mindstorm.core.vault

/** Un parametru cerut înainte de rularea unei comenzi; `choices` nevid = alegere dintr-o listă. */
data class Param(val key: String, val def: String = "", val choices: List<String> = emptyList())

/** Contextul unei comenzi: vault-ul, nota deschisă (dacă e cazul), selecția (indici în text), data și ora curente. */
class Ctx(
    val vault: Vault,
    val path: String?,
    val text: String,
    val s: Int,
    val e: Int,
    val today: String,
    val time: String = "00:00",
    val lang: String = "en",
    val opts: Options = Options(),
    val clip: String = "",
    /** Traduce un text de raport (`@cheie|arg`); în teste e identitatea. */
    val tr: (String) -> String = { it },
) {
    /** Aceeași situație, cu alt conținut al clipboardului (de ex. textul unui fișier ales pentru import). */
    fun withClip(text: String): Ctx = Ctx(vault, path, this.text, s, e, today, time, lang, opts, text, tr)
}

/** Rezultatul unei comenzi; aplicarea lui (în editor, pe disc, în ecran) o face stratul de platformă. */
sealed class Out {
    class Edit(val text: String, val s: Int, val e: Int) : Out()
    class Put(
        val write: List<Pair<String, String>> = emptyList(),
        val delete: List<String> = emptyList(),
        val rename: List<Pair<String, String>> = emptyList(),
        val open: String? = null,
        val msg: String? = null,
        /** Comanda de rulat după aplicare (de ex. refacerea raportului din care s-a făcut atingerea). */
        val then: Act? = null,
    ) : Out()
    class Show(val report: Report) : Out()
    class Msg(val text: String) : Out()
    class Share(val name: String, val bytes: ByteArray, val mime: String) : Out()
    class Clip(val text: String, val msg: String? = null) : Out()
    class Fail(val text: String) : Out()
}

/** `needsNote`: comanda lucrează pe nota deschisă; celelalte merg pe tot vault-ul. `opt`: opțiunea care o activează. */
class Cmd(val id: String, val opt: String, val needsNote: Boolean, val params: (Ctx) -> List<Param>, val run: (Ctx, Map<String, String>) -> Out)

object Commands {
    val all: List<Cmd> by lazy {
        val l = ArrayList<Cmd>()
        CmdEdit.add(l)
        CmdTasks.add(l)
        CmdPeriodic.add(l)
        CmdOps.add(l)
        CmdAnalysis.add(l)
        CmdViews.add(l)
        CmdIo.add(l)
        CmdSafety.add(l)
        CmdCite.add(l)
        CmdLearn.add(l)
        CmdNav.add(l)
        CmdExtra.add(l)
        l
    }

    fun find(id: String): Cmd? = all.firstOrNull { it.id == id }

    /** Comenzile disponibile: opțiunea pornită, nota deschisă dacă e nevoie, și (opțional) un filtru pe nume tradus. */
    fun available(opts: Options, hasNote: Boolean): List<Cmd> = all.filter { opts.on(it.opt) && (hasNote || !it.needsNote) && !it.id.startsWith("act_") }

    fun run(id: String, ctx: Ctx, args: Map<String, String>): Out {
        val c = find(id) ?: return Out.Fail("?")
        if (c.needsNote && ctx.path == null) return Out.Fail("?")
        return try { c.run(ctx, args) } catch (e: Exception) { Out.Fail(e.message ?: e.toString()) }
    }
}
