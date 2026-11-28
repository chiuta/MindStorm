package tf.trom.mindstorm

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.AutoTagger
import tf.trom.mindstorm.core.CartaBundle
import tf.trom.mindstorm.core.Importance
import tf.trom.mindstorm.core.Kind
import tf.trom.mindstorm.core.Note
import tf.trom.mindstorm.core.Participant
import tf.trom.mindstorm.core.Recog
import tf.trom.mindstorm.core.Report
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.SessionJson
import tf.trom.mindstorm.core.SessionStore
import tf.trom.mindstorm.core.Util
import tf.trom.mindstorm.core.VoiceCommands
import tf.trom.mindstorm.core.WavReader
import tf.trom.mindstorm.core.WavWriter
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipInputStream

class LogicTest {
    private fun sample(): Session = Session(
        id = "s1", title = "Ședința asociaților: buget \"2027\"", place = "București", createdAt = 1_800_000_000_000L,
        lang = "ro", consent = true, recordedMs = 125_000,
        participants = listOf(Participant("p1", "Ana"), Participant("p2", "Bogdan")),
        notes = listOf(
            Note("n1", 5_000, "Bugetul trebuie aprobat până vineri", "p1", Importance.IMPORTANT, Kind.ACTION),
            Note("n2", 20_000, "În principiu nu cheltuim fără ofertă", "p2", Importance.PRINCIPLE, Kind.NOTE, starred = true),
            Note("n3", 40_000, "Putem încerca un pilot cu doi clienți", null, Importance.TRIAL, Kind.NOTE),
            Note("n4", 61_000, "Am decis să amânăm achiziția", "p1", Importance.NONE, Kind.DECISION),
        ),
    )

    // ---- comenzi vocale
    @Test fun voiceMarksImportantAndStripsCommand() {
        val r = VoiceCommands.parse("marcaj important am văzut cifrele", "ro")
        assertEquals(Importance.IMPORTANT, r.importance)
        assertEquals("am văzut cifrele", r.text)
        assertFalse(r.forPrevious)
    }

    @Test fun voiceMultiWordLabelsAndKind() {
        val r = VoiceCommands.parse("Marchează idee de probă decizie testăm pe doi clienți", "ro")
        assertEquals(Importance.TRIAL, r.importance)
        assertEquals(Kind.DECISION, r.kind)
        assertEquals("testăm pe doi clienți", r.text)
    }

    @Test fun voiceCommandWithoutTextTargetsPreviousNote() {
        val r = VoiceCommands.parse("marcaj de principiu", "ro")
        assertEquals(Importance.PRINCIPLE, r.importance)
        assertTrue(r.forPrevious)
        assertEquals("", r.text)
    }

    @Test fun voiceIgnoresOrdinarySpeech() {
        val r = VoiceCommands.parse("important este să terminăm", "ro")
        assertFalse(r.isCommand)
        assertEquals("important este să terminăm", r.text)
        assertFalse(VoiceCommands.parse("marcaj nimic util aici", "ro").isCommand)
    }

    @Test fun voiceEnglishAndUnsupportedLanguage() {
        val r = VoiceCommands.parse("mark trial idea ship a pilot", "en")
        assertEquals(Importance.TRIAL, r.importance)
        assertEquals("ship a pilot", r.text)
        assertFalse(VoiceCommands.parse("marcaj important x", "xx").isCommand)
    }

    // ---- clasare automată
    @Test fun autoTagRomanian() {
        assertEquals(Importance.IMPORTANT, AutoTagger.suggest("Este foarte important să plătim furnizorul", "ro").importance)
        assertEquals(Importance.PRINCIPLE, AutoTagger.suggest("În principiu nu cheltuim fără ofertă", "ro").importance)
        assertEquals(Importance.TRIAL, AutoTagger.suggest("Putem încerca un pilot", "ro").importance)
        assertEquals(Kind.DECISION, AutoTagger.suggest("Am decis să amânăm", "ro").kind)
        assertEquals(Kind.QUESTION, AutoTagger.suggest("Cum finanțăm proiectul", "ro").kind)
        assertEquals(Kind.RISK, AutoTagger.suggest("Există un risc de întârziere", "ro").kind)
    }

    @Test fun autoTagNoSignalAndEnglish() {
        val none = AutoTagger.suggest("Bună ziua tuturor", "ro")
        assertEquals(Importance.NONE, none.importance)
        assertEquals(Kind.NOTE, none.kind)
        assertEquals(Kind.DECISION, AutoTagger.suggest("We decided to wait", "en").kind)
        assertEquals(Importance.NONE, AutoTagger.suggest("important", "xx").importance)
    }

    // ---- JSON și stocare
    @Test fun jsonRoundTrip() {
        val s = sample().copy(audioFiles = listOf("a.wav"), pendingAudio = listOf("b.wav"))
        assertEquals(s, SessionJson.fromJson(SessionJson.toJson(s)))
    }

    @Test fun storeSavesListsDeletes() {
        val dir = createTempDir("mindstorm-test")
        try {
            val st = SessionStore(dir)
            st.save(sample())
            st.save(sample().copy(id = "s2", createdAt = 1_900_000_000_000L))
            assertEquals(listOf("s2", "s1"), st.list().map { it.id })
            assertEquals(sample(), st.load("s1"))
            assertTrue(st.delete("s1"))
            assertNull(st.load("s1"))
            assertFalse(runCatching { st.dir("../x") }.isSuccess)
        } finally {
            dir.deleteRecursively()
        }
    }

    // ---- WAV
    @Test fun wavHeaderAndReadBack() {
        val f = File.createTempFile("mindstorm", ".wav")
        try {
            WavWriter(f).use { it.write(shortArrayOf(1, -2, 300, 4), 4) }
            val bytes = f.readBytes()
            assertEquals(44 + 8, bytes.size)
            assertEquals("RIFF", String(bytes, 0, 4))
            assertEquals("WAVE", String(bytes, 8, 4))
            assertEquals("data", String(bytes, 36, 4))
            WavReader(f).use { r ->
                assertEquals(4L, r.totalSamples)
                val out = ShortArray(10)
                assertEquals(4, r.read(out))
                assertEquals(listOf<Short>(1, -2, 300, 4), out.take(4))
                assertEquals(0, r.read(out))
            }
        } finally {
            f.delete()
        }
    }

    // ---- raport și pachet
    @Test fun markdownReportHasFrontMatterAndSections() {
        val md = Report.markdown(sample(), now = 1_800_000_100_000L)
        assertTrue(md.startsWith("---\ntitle: \"Ședința asociaților: buget \\\"2027\\\"\"\n"))
        assertTrue(md.contains("tags: [mindstorm, meeting, important, principle, trial-idea, decision, action]"))
        assertTrue(md.contains("## Decisions"))
        assertTrue(md.contains("## Actions"))
        assertTrue(md.contains("### In principle"))
        assertTrue(md.contains("- **00:05 · Ana** — Bugetul trebuie aprobat până vineri"))
        assertTrue(md.contains("★ În principiu"))
        assertTrue(md.indexOf("## Decisions") < md.indexOf("## Full transcript"))
    }

    @Test fun htmlEscapes() {
        val s = sample().copy(title = "<b>x</b> & y")
        val html = Report.html(s)
        assertTrue(html.contains("&lt;b&gt;x&lt;/b&gt; &amp; y"))
        assertFalse(html.contains("<b>x</b>"))
    }

    @Test fun bundleHasCartaColibriExport() {
        val b = CartaBundle.build(sample(), libraryPath = "/home/alex/Carta/", now = 1_800_000_100_000L)
        assertEquals("mindstorm/${Util.isoDate(sample().createdAt)}-sedinta-asociatilor-buget-2027-${sample().id.take(4)}", b.folder)
        assertTrue(b.files.containsKey(b.reportPath))
        assertTrue(b.files.containsKey("cartacolibri-export.json"))
        val j = JSONObject(String(b.files.getValue("cartacolibri-export.json"), Charsets.UTF_8))
        assertEquals("cartacolibri-export", j.getString("format"))
        assertEquals(1, j.getInt("version"))
        val it = j.getJSONArray("items").getJSONObject(0)
        assertEquals("/home/alex/Carta/${b.reportPath}", it.getString("path"))
        assertEquals("md", it.getString("ext"))
        assertTrue(it.getBoolean("starred"))
        assertTrue((0 until it.getJSONArray("tags").length()).map { i -> it.getJSONArray("tags").getString(i) }.contains("mindstorm"))
        assertNotNull(b.files.keys.firstOrNull { it.endsWith(".mindstorm/session.json") })
    }

    @Test fun bundleWindowsPathAndZip() {
        val b = CartaBundle.build(sample(), libraryPath = "D:\\Carta")
        val j = JSONObject(String(b.files.getValue("cartacolibri-export.json"), Charsets.UTF_8))
        assertTrue(j.getJSONArray("items").getJSONObject(0).getString("path").startsWith("D:\\Carta\\mindstorm\\"))
        val out = ByteArrayOutputStream()
        CartaBundle.zip(b, out)
        val names = ArrayList<String>()
        ZipInputStream(out.toByteArray().inputStream()).use { z ->
            while (true) names.add((z.nextEntry ?: break).name)
        }
        assertEquals(b.files.keys.toList(), names)
    }

    // ---- utilitare
    @Test fun utilities() {
        assertEquals("sedinta-asociatilor", Util.slug("Ședința asociaților!"))
        assertEquals("session", Util.slug("???"))
        assertEquals("01:15", Util.clock(75_000))
        assertEquals("1:02:03", Util.clock(3_723_000))
        assertEquals(listOf("Ana", "Bogdan", "Cezar"), Util.splitNames("Ana, Bogdan;\nCezar, ana"))
    }

    @Test fun voiceCommandsExistForAll27Languages() {
        val all = listOf(
            "ro", "en", "fr", "it", "es", "pt", "de", "hu", "bg", "crh", "cs", "el", "eo", "hr", "hy", "la",
            "mk", "pl", "rmy", "ru", "rue", "sk", "sq", "sr", "tr", "uk", "yi",
        )
        assertEquals(27, VoiceCommands.languages.size)
        for (l in all) {
            val ex = VoiceCommands.example(l)
            assertTrue("example for $l", ex.isNotEmpty())
            val r = VoiceCommands.parse("$ex hello world", l)
            assertEquals(l, Importance.IMPORTANT, r.importance)
            assertEquals(l, "hello world", r.text)
        }
    }

    @Test fun threeLetterLanguageCodesAreNotTruncated() {
        assertTrue(VoiceCommands.example("rue") != VoiceCommands.example("ru"))
        assertTrue(VoiceCommands.example("crh").isNotEmpty())
        assertTrue(VoiceCommands.example("rmy").isNotEmpty())
    }

    @Test fun autoTagWorksBeyondRomanianAndEnglish() {
        assertEquals(Kind.RISK, AutoTagger.suggest("Il y a un risque de retard", "fr").kind)
        assertEquals(Kind.DECISION, AutoTagger.suggest("Wir haben eine Entscheidung getroffen", "de").kind)
        assertEquals(Importance.IMPORTANT, AutoTagger.suggest("Это очень важно", "ru").importance)
        assertEquals(Kind.QUESTION, AutoTagger.suggest("Хто відповідальний?", "uk").kind)
        assertEquals(Importance.NONE, AutoTagger.suggest("hello", "xx").importance)
    }

    @Test fun everyOf27LanguagesHasASpeechRoute() {
        val all = listOf(
            "ro", "en", "fr", "it", "es", "pt", "de", "hu", "bg", "crh", "cs", "el", "eo", "hr", "hy", "la",
            "mk", "pl", "rmy", "ru", "rue", "sk", "sq", "sr", "tr", "uk", "yi",
        )
        assertEquals(27, all.size)
        for (l in all) assertTrue("no speech route for $l", Models.entry(l) != null || Recog.whisperCode(l) != null)
        assertEquals("tr", Recog.approxOf("crh"))
        assertEquals("uk", Recog.approxOf("rue"))
        assertEquals("ro", Recog.approxOf("rmy"))
        assertNull(Recog.approxOf("tr"))
        // modelul Vosk pentru română nu există în lista oficială: nu se promite
        assertNull(Models.entry("ro"))
        assertEquals("ro", Recog.whisperCode("ro"))
    }

    private fun tone(sec: Double, amp: Double = 0.2): ShortArray =
        ShortArray((sec * 16000).toInt()) { (Math.sin(it * 0.3) * amp * 32767).toInt().toShort() }

    private fun silence(sec: Double) = ShortArray((sec * 16000).toInt())

    private fun cuts(vararg parts: ShortArray): List<tf.trom.mindstorm.core.Utterances.Cut> {
        val u = tf.trom.mindstorm.core.Utterances()
        val out = ArrayList<tf.trom.mindstorm.core.Utterances.Cut>()
        for (p in parts) out += u.feed(p, p.size)
        u.flush()?.let { out += it }
        return out
    }

    @Test
    fun utterancesAreCutAtPauses() {
        val c = cuts(silence(1.0), tone(1.5), silence(1.0), tone(2.0), silence(1.0))
        assertEquals(2, c.size)
        assertTrue(c[0].startMs in 800L..1100L)
        assertTrue(c[1].startMs in 3300L..3700L)
        assertTrue(c[0].samples.size in 16000 * 2..16000 * 5 / 2)
    }

    @Test
    fun shortNoiseIsIgnoredAndLongSpeechIsCut() {
        assertEquals(0, cuts(silence(1.0), tone(0.06), silence(1.0)).size)
        val long = cuts(tone(30.0))
        assertTrue(long.size >= 2)
        assertTrue(long.all { it.samples.size <= 16000 * 26 })
    }

    @Test
    fun refineReplacesProvisionalNotesAndKeepsHumanWork() {
        fun n(id: String, at: Long, t: String, imp: Importance = Importance.NONE, src: String = "voice") =
            Note(id = id, atMs = at, text = t, importance = imp, source = src)
        val old = listOf(n("a", 4000, "draft one"), n("b", 9000, "draft two", Importance.IMPORTANT), n("c", 31000, "kept", src = "edited"), n("d", 80000, "far"))
        val fresh = listOf(
            tf.trom.mindstorm.core.Refine.Fresh(0, 10000, "Final A", null, null),
            tf.trom.mindstorm.core.Refine.Fresh(25000, 35000, "Final B", null, null),
            tf.trom.mindstorm.core.Refine.Fresh(50000, 55000, "Final C", Importance.PRINCIPLE, null),
        )
        val r = tf.trom.mindstorm.core.Refine.merge(old, fresh, 1L)
        assertEquals(listOf("Final A", "kept", "Final C", "far"), r.map { it.text })
        assertEquals(Importance.IMPORTANT, r[0].importance)
        assertEquals(Importance.PRINCIPLE, r[2].importance)
    }

    @Test
    fun refineCutsAtTheQuietestMoment() {
        val a = FloatArray(16000 * 60) { 0.2f }
        for (i in 16000 * 50 until 16000 * 50 + 3200) a[i] = 0f
        val cut = tf.trom.mindstorm.core.Refine.cutPoint(a, a.size, 16000 * 15)
        assertTrue(cut in 16000 * 50..16000 * 50 + 3200)
    }
}
