package tf.trom.mindstorm

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import tf.trom.mindstorm.core.Importance
import tf.trom.mindstorm.core.Kind
import tf.trom.mindstorm.core.Note
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.WavWriter
import java.io.File
import kotlin.math.PI
import kotlin.math.sin

/**
 * Mod demonstrativ, doar în build-ul de depanare (nu există în APK-ul de lansare): pornit cu
 * `--es shot <ecran> --es lang <cod>`, pune o ședință-exemplu și deschide direct ecranul cerut,
 * ca CI-ul să facă capturi reale în toate limbile.
 */
object Demo {
    var shot: String? = null
        private set
    var sessionId: String? = null
        private set

    fun init(ctx: Context, intent: Intent?) {
        val debuggable = ctx.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        val s = intent?.getStringExtra("shot")
        if (!debuggable || s == null) return
        shot = s
        val lang = intent.getStringExtra("lang") ?: "en"
        Repo.prefs.uiLang = lang
        Repo.prefs.keepAudio = "always"
        I18n.load(ctx, lang)
        seed(lang)
    }

    private fun seed(lang: String) {
        Repo.sessions.value.map { it.id }.forEach { Repo.delete(it) }
        val older = Repo.create("MINDSTORM · 2026-11-20", "", listOf("Ana", "Mihai"), lang, true)
        val s = Repo.create("MINDSTORM", "Bucharest", listOf("Ana", "Mihai", "Elena"), lang, true)
        val (ana, mihai, elena) = s.participants
        val now = System.currentTimeMillis()
        fun n(i: Int, at: Long, key: String, sp: String, imp: Importance, k: Kind, star: Boolean = false) =
            Note("d$i", at, I18n.t(key), sp, imp, k, emptyList(), star, now + i, "voice")
        val notes = listOf(
            n(1, 12_000, "s_d1", ana.id, Importance.IMPORTANT, Kind.DECISION, true),
            n(2, 31_000, "s_d2", mihai.id, Importance.PRINCIPLE, Kind.RISK),
            n(3, 52_000, "s_d3", elena.id, Importance.TRIAL, Kind.NOTE),
            n(4, 74_000, "s_d4", ana.id, Importance.NONE, Kind.ACTION),
        )
        val wav = "audio-1-0.wav"
        writeTone(File(Repo.audioDir(s.id), wav), 90)
        Repo.updateById(s.id) { it.copy(notes = notes, recordedMs = 90_000, audioFiles = listOf(wav)) }
        Repo.updateById(older.id) { it.copy(notes = notes.take(2), recordedMs = 40_000) }
        sessionId = s.id
        Repo.open(s.id)
        Repo.speaker.value = ana.id
        seedVault(Repo.load(s.id) ?: s)
        if (shot == "live") {
            Rec.update { it.copy(running = true, sessionId = s.id, elapsedMs = 90_000, partial = I18n.t("s_d4").take(28)) }
        }
    }

    /** Un vault mic, cu legături între note, ca să arate bine lista, previzualizarea și graful. */
    private fun seedVault(meeting: Session) {
        VaultRepo.clear()
        val day = VaultRepo.today()
        val pages = linkedMapOf(
            "Welcome.md" to "# Welcome\nA local notebook next to your meetings. Start with [[Projects]] and [[Ideas]].\n\n#start\n",
            "Projects.md" to "---\ntags: [project]\nstatus: active\n---\n# Projects\n- [[Launch]]\n- [[Guide]]\n",
            "Launch.md" to "---\ntags: [project]\nstatus: active\ndue: 2026-12-24\n---\n# Launch\n## Goals\nShip the guide and the video. See [[Guide]] and [[Welcome]].\n\n- [ ] Write the guide 📅 2026-12-24\n- [x] Record the tutorial\n\n![[Guide#Steps]]\n",
            "Guide.md" to "---\ntags: [project]\nstatus: draft\n---\n# Guide\n## Steps\n1. Record with [[Videos]]\n2. Check the notes\n3. Publish\n",
            "Videos.md" to "# Videos\nTutorial for [[Guide]]. Screenshots come from the real app.\n",
            "Ideas.md" to "# Ideas\nBack to [[Welcome]].\nCapital of Romania::Bucharest\nThe {{c1::vault}} is plain Markdown #idea\n",
            "Daily/$day.md" to "# $day\n\n## Tasks\n\n- [ ] Review [[Launch]]\n\n## Notes\nThought for [[Ideas]].\n",
            "Ana.md" to "# Ana\nDesign lead. Joins the [[Launch]] meetings.\n",
            "Mihai.md" to "# Mihai\nEngineering. Owns [[Guide]].\n",
            "Elena.md" to "# Elena\nProduct.\n",
        )
        for ((p, t) in pages) VaultRepo.save(p, t)
        VaultRepo.fromSession(meeting)
    }

    private fun writeTone(f: File, seconds: Int) {
        WavWriter(f, 16000).use { w ->
            val buf = ShortArray(16000)
            for (sec in 0 until seconds) {
                for (i in buf.indices) buf[i] = (sin(2 * PI * 220 * (i + sec * 16000) / 16000) * 3000).toInt().toShort()
                w.write(buf, buf.size)
            }
        }
    }

    internal fun screen(): Screen? = when (shot) {
        null -> null
        "settings", "settings2" -> Screen.SETTINGS
        "home", "new" -> Screen.HOME
        "vault", "vaultnote", "vaultgraph", "vaultopts", "vaultcmd", "vaultview" -> Screen.VAULT
        else -> Screen.SESSION
    }
}
