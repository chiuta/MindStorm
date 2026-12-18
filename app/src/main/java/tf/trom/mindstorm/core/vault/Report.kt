package tf.trom.mindstorm.core.vault

/** Acțiune declanșată prin atingerea unui element dintr-un raport: rulează comanda `cmd` cu argumentele date. */
data class Act(val cmd: String, val args: Map<String, String> = emptyMap())

/**
 * Un rând de raport; `path` deschide nota, `act` rulează o comandă (dacă există ambele, textul rulează `act`, iar „↗" deschide nota).
 * Textele care încep cu „@” sunt chei de traducere: `@cheie|arg1|arg2` (argumentele care încep cu „@” se traduc și ele).
 */
data class RItem(val text: String, val path: String? = null, val sub: String = "", val act: Act? = null)

/** O celulă de calendar: `path` deschide nota zilei, `act` rulează o comandă (de ex. creează nota). */
data class RCell(val label: String, val count: Int = 0, val path: String? = null, val act: Act? = null)

sealed class RB {
    data class H(val text: String) : RB()
    data class L(val items: List<RItem>) : RB()
    data class T(val cols: List<String>, val rows: List<List<String>>, val paths: List<String?> = emptyList()) : RB()
    data class Board(val cols: List<Pair<String, List<RItem>>>) : RB()
    data class Grid(val head: List<String>, val cells: List<RCell>) : RB()
    data class Mono(val text: String) : RB()
    data class Diff(val lines: List<Pair<Char, String>>) : RB()
}

/** Un raport generic, desenat la fel pe Android și iOS: titluri, liste, tabele, table de carduri, calendar, text, diferențe. */
data class Report(val title: String, val blocks: List<RB>)
