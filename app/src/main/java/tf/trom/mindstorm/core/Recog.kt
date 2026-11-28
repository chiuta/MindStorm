package tf.trom.mindstorm.core

/**
 * Ce motor de recunoaștere vocală acoperă fiecare dintre cele 27 de limbi (pur, testabil pe JVM):
 *  - Vosk (live, offline) pentru limbile din catalogul [tf.trom.mindstorm.Models];
 *  - Whisper (offline, după înregistrare) pentru limbile de mai jos;
 *  - pentru crh, rmy, rue nu există model: se folosește cea mai apropiată limbă, cu avertisment (aproximativ).
 */
object Recog {
    /** Limbile cunoscute de modelele multilingve Whisper (aceleași coduri). */
    private val whisper = setOf(
        "en", "fr", "it", "es", "pt", "de", "ru", "uk", "tr", "cs", "pl", "el",
        "ro", "hu", "bg", "hr", "mk", "sk", "sr", "sq", "hy", "la", "yi",
    )

    /** Limbi fără model propriu și cea mai apropiată limbă care are. */
    private val approx = mapOf("crh" to "tr", "rmy" to "ro", "rue" to "uk")

    /** Codul de limbă pentru Whisper, sau null dacă nici măcar o limbă apropiată nu există. */
    fun whisperCode(lang: String): String? = if (lang in whisper) lang else approx[lang]

    /** Limba apropiată folosită în loc de [lang], sau null dacă [lang] are model propriu. */
    fun approxOf(lang: String): String? = approx[lang]

    val whisperLanguages: Set<String> get() = whisper
}
