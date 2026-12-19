package tf.trom.mindstorm.core.vault

/** Istoric de versiuni (instantanee, diferențe, restaurare, note șterse) și criptarea textului. */
object CmdSafety {
    private val YESNO = listOf("no", "yes")
    private val noParams: (Ctx) -> List<Param> = { emptyList() }
    private fun note(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, true, params, run)) }
    private fun glob(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) { l.add(Cmd(id, opt, false, params, run)) }
    private fun arg(a: Map<String, String>, k: String): String = (a[k] ?: "").trim()

    private fun vid(path: String, x: Version): String = x.file.removePrefix(History.dir(path)).removeSuffix(".md")

    private fun restore(c: Ctx, path: String, ver: Version): Out {
        val old = c.vault.text(ver.file) ?: return Out.Fail("@m_hist_missing")
        val cur = if (path == c.path) c.text else c.vault.text(path) ?: ""
        val w = ArrayList<Pair<String, String>>()
        if (cur.isNotBlank() && cur != old) w.add(History.file(path, History.stamp(c.today, c.time), "before-restore") to cur)
        w.add(path to old)
        return Out.Put(write = w, open = path, msg = "@m_hist_restored|${ver.date} ${ver.time}")
    }

    private fun bodyStart(text: String): Int = text.split("\n").take(Md.frontmatter(text).second).sumOf { it.length + 1 }.coerceAtMost(text.length)

    fun add(l: MutableList<Cmd>) {
        note(l, "hist_list", "hist_list", noParams) { c, _ -> Out.Show(History.report(c.vault, c.path!!, c.text)) }

        note(l, "hist_snapshot", "hist_snapshot", { listOf(Param("label", "")) }) { c, a ->
            val f = History.file(c.path!!, History.stamp(c.today, c.time), arg(a, "label").ifEmpty { "manual" })
            Out.Put(write = listOf(f to c.text), msg = "@m_hist_saved")
        }

        note(l, "hist_restore", "hist_restore", { c ->
            val p = c.path ?: ""
            val vs = History.versions(c.vault, p).take(30).map { vid(p, it) }
            listOf(Param("version", vs.firstOrNull() ?: "", vs))
        }) { c, a ->
            val p = c.path!!
            val ver = History.versions(c.vault, p).firstOrNull { vid(p, it) == arg(a, "version") } ?: return@note Out.Fail("@m_hist_missing")
            restore(c, p, ver)
        }

        glob(l, "hist_deleted", "hist_deleted", noParams) { c, _ ->
            val d = History.deleted(c.vault)
            Out.Show(Report("@c_hist_deleted", if (d.isEmpty()) listOf(RB.H("@t_hist_none_deleted")) else listOf(
                RB.L(d.map { (p, v) -> RItem(p.removeSuffix(".md"), null, v.date + " " + v.time, Act("act_hist_undelete", mapOf("path" to p))) }))))
        }

        note(l, "hist_clear", "hist_clear", { listOf(Param("confirm", "no", YESNO)) }) { c, a ->
            if (arg(a, "confirm") != "yes") return@note Out.Fail("@m_confirm")
            val vs = History.versions(c.vault, c.path!!)
            if (vs.isEmpty()) Out.Fail("@m_nothing_changed") else Out.Put(delete = vs.map { it.file }, msg = "@m_hist_cleared|${vs.size}")
        }

        l.add(Cmd("act_hist_diff", "hist_list", false, noParams) { c, a ->
            val path = arg(a, "path")
            val file = arg(a, "file")
            val ver = History.versions(c.vault, path).firstOrNull { it.file == file } ?: return@Cmd Out.Fail("@m_hist_missing")
            val cur = if (path == c.path) c.text else c.vault.text(path) ?: ""
            val d = LineDiff.context(LineDiff.lines(c.vault.text(file) ?: "", cur))
            Out.Show(Report("@t_hist_diff|${ver.date} ${ver.time}", listOf(
                RB.Diff(d), RB.L(listOf(RItem("@t_hist_restore", act = Act("act_hist_restore", mapOf("path" to path, "file" to file))))))))
        })
        l.add(Cmd("act_hist_restore", "hist_restore", false, noParams) { c, a ->
            val path = arg(a, "path")
            val ver = History.versions(c.vault, path).firstOrNull { it.file == arg(a, "file") } ?: return@Cmd Out.Fail("@m_hist_missing")
            restore(c, path, ver)
        })
        l.add(Cmd("act_hist_undelete", "hist_deleted", false, noParams) { c, a ->
            val path = arg(a, "path")
            val ver = History.versions(c.vault, path).firstOrNull() ?: return@Cmd Out.Fail("@m_hist_missing")
            if (c.vault.text(path) != null) return@Cmd Out.Fail("@m_exists")
            Out.Put(write = listOf(path to (c.vault.text(ver.file) ?: "")), open = path, msg = "@m_hist_restored|${ver.date} ${ver.time}")
        })

        note(l, "encrypt_text", "crypt", { listOf(Param("password")) }) { c, a ->
            val pw = a["password"] ?: ""
            if (pw.isEmpty()) return@note Out.Fail("@m_password_empty")
            val (s, e) = if (c.s != c.e) c.s to c.e else bodyStart(c.text) to c.text.length
            if (s >= e || c.text.substring(s, e).isBlank()) return@note Out.Fail("@m_nothing_changed")
            val (t, pos) = Crypt.encryptRange(c.text, s, e, pw)
            Out.Edit(t, pos, pos)
        }
        note(l, "decrypt_text", "crypt", { listOf(Param("password")) }) { c, a ->
            val pw = a["password"] ?: ""
            if (pw.isEmpty()) return@note Out.Fail("@m_password_empty")
            val (t, ok, bad) = Crypt.decryptAll(c.text, c.s, c.e, pw)
            when {
                ok == 0 && bad == 0 -> Out.Fail("@m_crypt_none")
                ok == 0 -> Out.Fail("@m_wrong_password")
                else -> { val p = c.s.coerceAtMost(t.length); Out.Edit(t, p, p) }
            }
        }
    }
}
