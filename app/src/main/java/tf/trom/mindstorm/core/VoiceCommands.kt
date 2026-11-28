package tf.trom.mindstorm.core

/**
 * Comenzi vocale: o intervenție care începe cu un cuvânt-declanșator („marcaj", „mark") urmat de
 * etichete („important", „de principiu", „idee de probă", „decizie"...) primește aceste etichete.
 *
 *  - „marcaj important am văzut cifrele" -> nota „am văzut cifrele", importantă;
 *  - „marcaj decizie" (nimic după) -> se aplică notei de dinainte ([Result.forPrevious]).
 *
 * Dicționarele sunt tabele: pentru o limbă nouă se adaugă o intrare în [dicts]. Comparația se face
 * fără diacritice și fără punctuație, deci „probă"/„proba", „acțiune"/„actiune" sunt la fel.
 */
object VoiceCommands {
    data class Result(
        val importance: Importance?,
        val kind: Kind?,
        val text: String,
        /** Comanda nu are text: se aplică ultimei note. */
        val forPrevious: Boolean,
    ) {
        val isCommand: Boolean get() = importance != null || kind != null
    }

    private sealed interface Label
    private data class Imp(val v: Importance) : Label
    private data class K(val v: Kind) : Label

    private class Phrase(val words: List<String>, val label: Label)

    private class Dict(triggersRaw: Collection<String>, phrases: List<Pair<String, Label>>) {
        val triggers: Set<String> = triggersRaw.map { Util.foldWord(it) }.toSet()
        // frazele lungi primele: „idee de proba" înainte de „proba"
        val phrases: List<Phrase> = phrases
            .map { p -> Phrase(p.first.split(' ').map { Util.foldWord(it) }.filter { it.isNotEmpty() }, p.second) }
            .sortedByDescending { it.words.size }
        /** Exemplu de comandă pentru afișare: cuvântul-declanșator și prima etichetă de importanță. */
        val example: String = triggersRaw.first() + " " + phrases.first { it.second is Imp }.first
    }

    private fun fromLexicon(x: Lexicon.Entry) = Dict(
        x.triggers,
        x.important.map { it to Imp(Importance.IMPORTANT) } + x.principle.map { it to Imp(Importance.PRINCIPLE) } +
            x.trial.map { it to Imp(Importance.TRIAL) } + x.decision.map { it to K(Kind.DECISION) } +
            x.action.map { it to K(Kind.ACTION) } + x.question.map { it to K(Kind.QUESTION) } + x.risk.map { it to K(Kind.RISK) },
    )

    private val dicts: Map<String, Dict> = Lexicon.all.mapValues { fromLexicon(it.value) } + mapOf(
        "ro" to Dict(
            setOf("marcaj", "marcheaza", "noteaza", "eticheta"),
            listOf(
                "foarte important" to Imp(Importance.IMPORTANT),
                "important" to Imp(Importance.IMPORTANT),
                "esential" to Imp(Importance.IMPORTANT),
                "de principiu" to Imp(Importance.PRINCIPLE),
                "principiu" to Imp(Importance.PRINCIPLE),
                "idee de proba" to Imp(Importance.TRIAL),
                "de proba" to Imp(Importance.TRIAL),
                "proba" to Imp(Importance.TRIAL),
                "experiment" to Imp(Importance.TRIAL),
                "decizie" to K(Kind.DECISION),
                "actiune" to K(Kind.ACTION),
                "sarcina" to K(Kind.ACTION),
                "intrebare" to K(Kind.QUESTION),
                "risc" to K(Kind.RISK),
            ),
        ),
        "en" to Dict(
            setOf("mark", "tag", "flag"),
            listOf(
                "very important" to Imp(Importance.IMPORTANT),
                "important" to Imp(Importance.IMPORTANT),
                "essential" to Imp(Importance.IMPORTANT),
                "in principle" to Imp(Importance.PRINCIPLE),
                "principle" to Imp(Importance.PRINCIPLE),
                "trial idea" to Imp(Importance.TRIAL),
                "test idea" to Imp(Importance.TRIAL),
                "trial" to Imp(Importance.TRIAL),
                "experiment" to Imp(Importance.TRIAL),
                "decision" to K(Kind.DECISION),
                "action" to K(Kind.ACTION),
                "task" to K(Kind.ACTION),
                "question" to K(Kind.QUESTION),
                "risk" to K(Kind.RISK),
            ),
        ),
    )

    /** Limbile pentru care există comenzi vocale (toate cele 27). */
    val languages: Set<String> get() = dicts.keys

    /** Un exemplu de comandă în limba [lang], pentru setări (de ex. „marque important"). */
    fun example(lang: String): String = Lexicon.pick(dicts, lang)?.example ?: ""

    fun parse(raw: String, lang: String): Result {
        val plain = Result(null, null, raw.trim(), false)
        val dict = Lexicon.pick(dicts, lang) ?: return plain
        val words = raw.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return plain
        val norm = words.map { Util.foldWord(it) }
        if (norm[0] !in dict.triggers) return plain

        var i = 1
        var imp: Importance? = null
        var kind: Kind? = null
        while (i < norm.size) {
            val m = dict.phrases.firstOrNull { p ->
                i + p.words.size <= norm.size && norm.subList(i, i + p.words.size) == p.words
            } ?: break
            when (val l = m.label) {
                is Imp -> if (imp == null) imp = l.v
                is K -> if (kind == null) kind = l.v
            }
            i += m.words.size
        }
        if (imp == null && kind == null) return plain
        val rest = words.drop(i).joinToString(" ")
        return Result(imp, kind, rest, rest.isBlank())
    }
}
