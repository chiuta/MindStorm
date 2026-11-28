package tf.trom.mindstorm.core

/**
 * Sugestie de clasare, fără model de limbaj: reguli proprii pe cuvinte-cheie (ro, en). Este doar o
 * propunere pe care omul o schimbă dintr-o atingere; fără semnal clar întoarce [Importance.NONE]/[Kind.NOTE].
 * Cuvintele-cheie se caută la început de cuvânt, după eliminarea diacriticelor.
 */
object AutoTagger {
    data class Suggestion(val importance: Importance, val kind: Kind)

    private class Rules(
        val important: List<String>,
        val principle: List<String>,
        val trial: List<String>,
        val decision: List<String>,
        val action: List<String>,
        val question: List<String>,
        val risk: List<String>,
        val questionStarters: List<String>,
    )

    private val ro = Rules(
        important = listOf("important", "esential", "critic", "urgent", "prioritar", "obligatoriu", "neaparat", "vital", "major", "cheie"),
        principle = listOf("in principiu", "de principiu", "principiul", "regula", "politica", "valori", "strategi", "intotdeauna", "niciodata", "directia"),
        trial = listOf("idee", "putem incerca", "sa incercam", "ce ar fi daca", "ce-ar fi daca", "experiment", "pilot", "prototip", "ipoteza", "poate ar", "am putea", "test"),
        decision = listOf("am decis", "decidem", "s-a hotarat", "hotarat", "aprobat", "decizie", "suntem de acord", "ramane asa"),
        action = listOf("trebuie sa", "se ocupa", "pana vineri", "pana luni", "pana la", "termen", "sarcina", "actiune", "responsabil", "voi face", "va face", "preia"),
        question = listOf("intrebare", "nu stim", "nu e clar"),
        risk = listOf("risc", "pericol", "blocaj", "intarziere", "problema", "amenintare"),
        questionStarters = listOf("cine", "cand", "cum", "de ce", "unde", "oare", "cat ", "cati", "care"),
    )

    private val en = Rules(
        important = listOf("important", "essential", "critical", "urgent", "priority", "mandatory", "must", "vital", "major", "key "),
        principle = listOf("in principle", "as a principle", "principle", "rule of", "policy", "values", "strategy", "always", "never", "direction"),
        trial = listOf("idea", "we could try", "let's try", "what if", "experiment", "pilot", "prototype", "hypothesis", "maybe we", "test"),
        decision = listOf("we decided", "we decide", "agreed", "approved", "decision", "settled", "let's go with"),
        action = listOf("need to", "needs to", "will take care", "by friday", "by monday", "by the end", "deadline", "task", "action", "responsible", "i will", "will do", "takes over"),
        question = listOf("question", "we don't know", "not clear"),
        risk = listOf("risk", "danger", "blocker", "delay", "problem", "threat"),
        questionStarters = listOf("who", "when", "how", "why", "where", "what", "which", "can we", "should we", "do we"),
    )

    private fun fromLexicon(x: Lexicon.Entry): Rules {
        fun f(l: List<String>) = l.map { Util.fold(it) }
        return Rules(
            important = f(x.important), principle = f(x.principle), trial = f(x.trial), decision = f(x.decision),
            action = f(x.action), question = f(x.question), risk = f(x.risk),
            // cuvinte întregi: „ki" nu trebuie să prindă „kicsi"
            questionStarters = f(x.starters).map { "$it " },
        )
    }

    private val table: Map<String, Rules> = Lexicon.all.mapValues { fromLexicon(it.value) } + mapOf("ro" to ro, "en" to en)

    fun suggest(text: String, lang: String): Suggestion {
        val rules = Lexicon.pick(table, lang) ?: return Suggestion(Importance.NONE, Kind.NOTE)
        val t = " " + Util.fold(text).replace(Regex("[^\\p{L}\\p{N}' -]+"), " ").replace(Regex("\\s+"), " ").trim() + " "
        fun has(list: List<String>) = list.any { t.contains(" $it") }

        val importance = when {
            has(rules.important) -> Importance.IMPORTANT
            has(rules.principle) -> Importance.PRINCIPLE
            has(rules.trial) -> Importance.TRIAL
            else -> Importance.NONE
        }
        val asksQuestion = text.contains('?') || rules.questionStarters.any { t.startsWith(" $it") }
        val kind = when {
            has(rules.decision) -> Kind.DECISION
            has(rules.risk) -> Kind.RISK
            has(rules.action) -> Kind.ACTION
            asksQuestion || has(rules.question) -> Kind.QUESTION
            else -> Kind.NOTE
        }
        return Suggestion(importance, kind)
    }
}
