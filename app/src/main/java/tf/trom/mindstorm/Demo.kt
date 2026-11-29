package tf.trom.mindstorm

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import tf.trom.mindstorm.core.Importance
import tf.trom.mindstorm.core.Kind
import tf.trom.mindstorm.core.Note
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
        if (shot == "live") {
            Rec.update { it.copy(running = true, sessionId = s.id, elapsedMs = 90_000, partial = I18n.t("s_d4").take(28)) }
        }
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
        else -> Screen.SESSION
    }
}
