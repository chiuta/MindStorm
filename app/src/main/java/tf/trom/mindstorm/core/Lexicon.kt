package tf.trom.mindstorm.core

/**
 * Cuvinte pentru comenzi vocale și clasare automată în celelalte 25 de limbi (ro și en au tabele proprii,
 * mai bogate, în [VoiceCommands] și [AutoTagger]). Fiecare câmp este o listă separată prin „|".
 * Tabelele sunt scrise de mână și nu au trecut prin vorbitori nativi: pentru o limbă cu probleme,
 * se corectează aici o singură linie. Se compară fără diacritice și fără punctuație.
 */
object Lexicon {
    class Entry(
        val triggers: List<String>,
        val important: List<String>,
        val principle: List<String>,
        val trial: List<String>,
        val decision: List<String>,
        val action: List<String>,
        val question: List<String>,
        val risk: List<String>,
        val starters: List<String>,
    )

    private fun l(s: String) = s.split('|').map { it.trim() }.filter { it.isNotEmpty() }

    private fun e(trig: String, imp: String, pri: String, tri: String, dec: String, act: String, que: String, ris: String, st: String) =
        Entry(l(trig), l(imp), l(pri), l(tri), l(dec), l(act), l(que), l(ris), l(st))

    val all: Map<String, Entry> = mapOf(
        "fr" to e("marque|marquer|note", "important|essentiel|crucial", "par principe|principe", "idée à tester|idée d'essai|essai|test", "décision|décidé", "action|tâche", "question", "risque", "qui|quand|comment|pourquoi|où"),
        "it" to e("segna|segnala|marca", "importante|essenziale", "di principio|principio", "idea di prova|idea da provare|prova|esperimento", "decisione", "azione|compito", "domanda", "rischio", "chi|quando|come|perché|dove|quale"),
        "es" to e("marca|marcar|anota", "importante|esencial", "de principio|principio", "idea de prueba|idea a probar|prueba|experimento", "decisión", "acción|tarea", "pregunta", "riesgo", "quién|cuándo|cómo|por qué|dónde|cuál|qué"),
        "pt" to e("marca|marcar|anota", "importante|essencial", "de princípio|princípio", "ideia de teste|ideia a testar|teste|experiência", "decisão", "ação|tarefa", "pergunta", "risco", "quem|quando|como|porquê|onde|qual"),
        "de" to e("markiere|markieren|markiert|notiere", "wichtig|wesentlich", "grundsätzlich|prinzip", "testidee|probeidee|versuch|experiment", "entscheidung|beschluss", "aufgabe|aktion", "frage", "risiko", "wer|wann|wie|warum|wo|welche|was"),
        "hu" to e("jelöld|jelölés|jegyezd", "fontos|lényeges", "elvi|alapelv|elv", "próbaötlet|ötlet|kísérlet|teszt", "döntés|határozat", "feladat|teendő", "kérdés", "kockázat", "ki|mikor|hogyan|miért|hol|melyik|mi"),
        "bg" to e("маркирай|отбележи|белязвай", "важно|съществено", "принципно|принцип", "идея за опит|пробна идея|опит|експеримент", "решение", "задача|действие", "въпрос", "риск", "кой|кога|как|защо|къде|какво"),
        "crh" to e("işaretle|etiket|not", "mühim|ehemiyetli|esaslı", "prensip|prensipli", "sınav fikiri|fikir|tecribe|deneme", "qarar", "vazife", "sual", "risk|tehlüke", "kim|qaçan|nasıl|neden|nerede|ne"),
        "cs" to e("označ|označit|značka|poznamenej", "důležité|zásadní", "principiálně|zásada|princip", "nápad k vyzkoušení|zkušební nápad|zkouška|experiment", "rozhodnutí", "úkol|akce", "otázka", "riziko", "kdo|kdy|jak|proč|kde|který|co"),
        "el" to e("σημείωσε|σημείωση|επισήμανε|επισήμανση", "σημαντικό|ουσιώδες", "κατ αρχήν|αρχή", "ιδέα προς δοκιμή|δοκιμαστική ιδέα|δοκιμή|πείραμα", "απόφαση", "ενέργεια|εργασία", "ερώτηση|ερώτημα", "κίνδυνος|ρίσκο", "ποιος|πότε|πώς|γιατί|πού|ποιο|τι"),
        "eo" to e("markuru|marku|notu", "grava|esenca", "principa|principo", "ideo por provo|provo|eksperimento", "decido", "ago|tasko", "demando", "risko", "kiu|kiam|kiel|kial|kie|kio"),
        "hr" to e("označi|oznaka|zabilježi", "važno|bitno|ključno", "načelno|načelo|princip", "ideja za probu|probna ideja|proba|eksperiment", "odluka", "zadatak|akcija", "pitanje", "rizik", "tko|kada|kako|zašto|gdje|koji|što"),
        "hy" to e("նշիր|նշել|նշում", "կարևոր|էական", "սկզբունքային|սկզբունք", "փորձի գաղափար|փորձ|գաղափար փորձելու", "որոշում", "առաջադրանք|գործողություն", "հարց", "ռիսկ|վտանգ", "ով|երբ|ինչպես|ինչու|որտեղ|ինչ"),
        "la" to e("nota|signa", "magni momenti|maximi momenti|gravis", "ex principio|principium", "idea experienda|experimentum|temptamentum", "decretum|sententia", "munus|actio", "quaestio", "periculum|discrimen", "quis|quando|quomodo|cur|ubi|quid"),
        "mk" to e("означи|означување|забележи", "важно|битно|суштинско", "принципиелно|принцип", "идеја за обид|пробна идеја|обид|експеримент", "одлука", "задача|акција", "прашање", "ризик", "кој|кога|како|зошто|каде|што"),
        "pl" to e("oznacz|oznaczyć|zaznacz|znacznik", "ważne|istotne|kluczowe", "zasadniczo|zasada|zasadnicze", "pomysł do wypróbowania|pomysł na próbę|próba|eksperyment", "decyzja", "zadanie|akcja", "pytanie", "ryzyko", "kto|kiedy|jak|dlaczego|gdzie|który|co"),
        "rmy" to e("markin|ramon", "zuralo|baro|važno", "po principo|principo", "misao vaš probuipe|probuipe|eksperimento", "odluka", "buti|akcija", "pučipe", "rizik|pharipe", "kon|kana|sar|sostar|kaj|so"),
        "ru" to e("отметь|пометь|маркер|отметить", "важно|существенно", "принципиально|принцип", "идея для пробы|пробная идея|проба|эксперимент", "решение", "задача|действие", "вопрос", "риск", "кто|когда|как|почему|где|какой|что"),
        "rue" to e("означ|познач|означіть", "важне|істотне", "принципово|принціп", "ідея про спробу|спроба|експеримент", "рішіня", "задача|дїя", "питаня", "ризико", "хто|кедь|як|чом|де|яка|што"),
        "sk" to e("označ|označiť|značka|poznač", "dôležité|zásadné", "zásadne|zásada|princíp", "nápad na vyskúšanie|skúšobný nápad|skúška|experiment", "rozhodnutie", "úloha|akcia", "otázka", "riziko", "kto|kedy|ako|prečo|kde|ktorý|čo"),
        "sq" to e("shëno|shënim", "e rëndësishme|rëndësishme|thelbësore", "parimore|në parim|parim", "ide për provë|provë|eksperiment", "vendim", "veprim|detyrë", "pyetje", "rrezik", "kush|kur|si|pse|ku|cili|çfarë"),
        "sr" to e("означи|означити|забележи|ознака", "важно|битно|кључно", "начелно|начело|принцип", "идеја за пробу|пробна идеја|проба|експеримент", "одлука", "задатак|акција", "питање", "ризик", "ко|када|како|зашто|где|који|шта"),
        "tr" to e("işaretle|etiketle|not", "önemli|kritik|esaslı", "ilkesel|prensip|ilke", "deneme fikri|denenecek fikir|deneme|deney", "karar", "görev|eylem", "soru", "risk|tehlike", "kim|ne zaman|nasıl|neden|nerede|hangi|ne"),
        "uk" to e("познач|позначити|відміть|мітка", "важливо|суттєво", "принципово|принцип", "ідея для спроби|спроба|експеримент", "рішення", "завдання|дія", "питання", "ризик", "хто|коли|як|чому|де|який|що"),
        "yi" to e("צייכן|מאַרקיר", "וויכטיק|עיקרדיק", "פּרינציפּיעל|פּרינציפּ", "אידעע צו פּרוּווּן|פּרוּוו|עקספּערימענט", "באַשלוס", "אויפֿגאַבע|אַקציע", "פֿראַגע", "ריזיקע|סכּנה", "ווער|ווען|ווי|פֿאַרוואָס|וווּ|וואָס"),
    )

    /** Caută limba întâi cu codul întreg (rue ≠ ru), apoi cu primele două litere. */
    fun <T> pick(map: Map<String, T>, lang: String): T? {
        val c = lang.lowercase()
        return map[c] ?: map[c.take(2)]
    }
}
