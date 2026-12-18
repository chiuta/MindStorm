package tf.trom.mindstorm.core.vault

data class YMD(val y: Int, val m: Int, val d: Int)

/**
 * Calendar fără java.time (oglindit 1:1 în Swift). Datele sunt „AAAA-LL-ZZ”.
 * Formatarea folosește jetoane de tip YYYY, MM, DD, dddd, HH, mm, ww, [text literal];
 * limbajul natural înțelege engleza și româna.
 */
object DateX {
    fun epochDay(y: Int, m: Int, d: Int): Int {
        val yy = if (m <= 2) y - 1 else y
        val era = (if (yy >= 0) yy else yy - 399) / 400
        val yoe = yy - era * 400
        val mp = (m + 9) % 12
        val doy = (153 * mp + 2) / 5 + d - 1
        val doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    fun civil(z0: Int): YMD {
        val z = z0 + 719468
        val era = (if (z >= 0) z else z - 146096) / 146097
        val doe = z - era * 146097
        val yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        val doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        val mp = (5 * doy + 2) / 153
        val d = doy - (153 * mp + 2) / 5 + 1
        val m = if (mp < 10) mp + 3 else mp - 9
        val y = yoe + era * 400 + (if (m <= 2) 1 else 0)
        return YMD(y, m, d)
    }

    fun isLeap(y: Int): Boolean = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
    fun daysIn(y: Int, m: Int): Int = when (m) { 2 -> if (isLeap(y)) 29 else 28; 4, 6, 9, 11 -> 30; else -> 31 }

    fun parse(s: String): YMD? {
        val m = Regex("""^(\d{4})-(\d{2})-(\d{2})$""").matchEntire(s.trim()) ?: return null
        val y = m.groupValues[1].toInt(); val mo = m.groupValues[2].toInt(); val d = m.groupValues[3].toInt()
        if (mo < 1 || mo > 12 || d < 1 || d > daysIn(y, mo)) return null
        return YMD(y, mo, d)
    }

    fun str(ed: Int): String { val c = civil(ed); return pad(c.y, 4) + "-" + pad(c.m, 2) + "-" + pad(c.d, 2) }
    fun pad(n: Int, w: Int): String { val s = n.toString(); return if (s.length >= w) s else "0".repeat(w - s.length) + s }
    fun ed(date: String): Int? = parse(date)?.let { epochDay(it.y, it.m, it.d) }

    fun addDays(date: String, n: Int): String = ed(date)?.let { str(it + n) } ?: date

    fun addMonths(date: String, n: Int): String {
        val c = parse(date) ?: return date
        val total = c.y * 12 + (c.m - 1) + n
        val y = if (total >= 0) total / 12 else (total - 11) / 12
        val m = total - y * 12 + 1
        return pad(y, 4) + "-" + pad(m, 2) + "-" + pad(minOf(c.d, daysIn(y, m)), 2)
    }

    fun addYears(date: String, n: Int): String = addMonths(date, n * 12)

    /** 1 = luni … 7 = duminică. */
    fun weekday(date: String): Int { val e = ed(date) ?: return 1; return ((e + 3) % 7 + 7) % 7 + 1 }

    fun dayOfYear(date: String): Int { val c = parse(date) ?: return 1; return epochDay(c.y, c.m, c.d) - epochDay(c.y, 1, 1) + 1 }

    /** (an ISO, săptămâna ISO). */
    fun isoWeek(date: String): Pair<Int, Int> {
        val c = parse(date) ?: return 0 to 0
        val w = (dayOfYear(date) - weekday(date) + 10) / 7
        if (w < 1) return (c.y - 1) to weeksIn(c.y - 1)
        if (w > weeksIn(c.y)) return (c.y + 1) to 1
        return c.y to w
    }

    private fun weeksIn(y: Int): Int {
        val d = pad(y, 4) + "-12-28"
        return (dayOfYear(d) - weekday(d) + 10) / 7
    }

    fun quarter(date: String): Int { val c = parse(date) ?: return 1; return (c.m - 1) / 3 + 1 }

    fun startOfWeek(date: String): String = addDays(date, 1 - weekday(date))
    fun endOfWeek(date: String): String = addDays(date, 7 - weekday(date))
    fun startOfMonth(date: String): String { val c = parse(date) ?: return date; return pad(c.y, 4) + "-" + pad(c.m, 2) + "-01" }
    fun endOfMonth(date: String): String { val c = parse(date) ?: return date; return pad(c.y, 4) + "-" + pad(c.m, 2) + "-" + pad(daysIn(c.y, c.m), 2) }
    fun startOfYear(date: String): String { val c = parse(date) ?: return date; return pad(c.y, 4) + "-01-01" }
    fun endOfYear(date: String): String { val c = parse(date) ?: return date; return pad(c.y, 4) + "-12-31" }

    private val months = mapOf(
        "en" to "January,February,March,April,May,June,July,August,September,October,November,December",
        "ro" to "ianuarie,februarie,martie,aprilie,mai,iunie,iulie,august,septembrie,octombrie,noiembrie,decembrie",
        "fr" to "janvier,février,mars,avril,mai,juin,juillet,août,septembre,octobre,novembre,décembre",
        "de" to "Januar,Februar,März,April,Mai,Juni,Juli,August,September,Oktober,November,Dezember",
        "es" to "enero,febrero,marzo,abril,mayo,junio,julio,agosto,septiembre,octubre,noviembre,diciembre",
        "it" to "gennaio,febbraio,marzo,aprile,maggio,giugno,luglio,agosto,settembre,ottobre,novembre,dicembre",
        "pt" to "janeiro,fevereiro,março,abril,maio,junho,julho,agosto,setembro,outubro,novembro,dezembro",
    )
    private val weekdays = mapOf(
        "en" to "Monday,Tuesday,Wednesday,Thursday,Friday,Saturday,Sunday",
        "ro" to "luni,marți,miercuri,joi,vineri,sâmbătă,duminică",
        "fr" to "lundi,mardi,mercredi,jeudi,vendredi,samedi,dimanche",
        "de" to "Montag,Dienstag,Mittwoch,Donnerstag,Freitag,Samstag,Sonntag",
        "es" to "lunes,martes,miércoles,jueves,viernes,sábado,domingo",
        "it" to "lunedì,martedì,mercoledì,giovedì,venerdì,sabato,domenica",
        "pt" to "segunda-feira,terça-feira,quarta-feira,quinta-feira,sexta-feira,sábado,domingo",
    )

    fun monthName(m: Int, lang: String = "en"): String = (months[lang] ?: months["en"]!!).split(",")[m - 1]
    fun weekdayName(wd: Int, lang: String = "en"): String = (weekdays[lang] ?: weekdays["en"]!!).split(",")[wd - 1]

    private val tokens = listOf("YYYY", "GGGG", "MMMM", "dddd", "MMM", "ddd", "YY", "MM", "DD", "Do", "dd", "HH", "hh", "mm", "ss", "WW", "ww", "M", "D", "d", "H", "h", "m", "s", "A", "a", "Q", "W", "w")

    /** Formatează o dată (și ora „HH:MM”) după un tipar cu jetoane; textul dintre [ ] rămâne neschimbat. */
    fun format(date: String, pattern: String, time: String = "00:00", lang: String = "en"): String {
        val c = parse(date) ?: return date
        val hm = time.split(":")
        val hh = hm.getOrNull(0)?.toIntOrNull() ?: 0
        val mi = hm.getOrNull(1)?.toIntOrNull() ?: 0
        val wd = weekday(date)
        val (iy, iw) = isoWeek(date)
        val sb = StringBuilder()
        var i = 0
        while (i < pattern.length) {
            if (pattern[i] == '[') {
                val j = pattern.indexOf(']', i + 1)
                if (j > 0) { sb.append(pattern, i + 1, j); i = j + 1; continue }
            }
            var hit: String? = null
            for (t in tokens) if (pattern.startsWith(t, i)) { hit = t; break }
            if (hit == null) { sb.append(pattern[i]); i++; continue }
            i += hit.length
            when (hit) {
                "YYYY" -> sb.append(pad(c.y, 4))
                "GGGG" -> sb.append(pad(iy, 4))
                "YY" -> sb.append(pad(c.y % 100, 2))
                "MMMM" -> sb.append(monthName(c.m, lang))
                "MMM" -> sb.append(monthName(c.m, lang).take(3))
                "MM" -> sb.append(pad(c.m, 2))
                "M" -> sb.append(c.m)
                "DD" -> sb.append(pad(c.d, 2))
                "Do" -> sb.append(c.d).append(ordinal(c.d))
                "D" -> sb.append(c.d)
                "dddd" -> sb.append(weekdayName(wd, lang))
                "ddd" -> sb.append(weekdayName(wd, lang).take(3))
                "dd" -> sb.append(weekdayName(wd, lang).take(2))
                "d" -> sb.append(wd % 7)
                "HH" -> sb.append(pad(hh, 2))
                "H" -> sb.append(hh)
                "hh" -> sb.append(pad(if (hh % 12 == 0) 12 else hh % 12, 2))
                "h" -> sb.append(if (hh % 12 == 0) 12 else hh % 12)
                "mm" -> sb.append(pad(mi, 2))
                "m" -> sb.append(mi)
                "ss" -> sb.append("00")
                "s" -> sb.append("0")
                "A" -> sb.append(if (hh < 12) "AM" else "PM")
                "a" -> sb.append(if (hh < 12) "am" else "pm")
                "Q" -> sb.append(quarter(date))
                "WW", "ww" -> sb.append(pad(iw, 2))
                "W", "w" -> sb.append(iw)
            }
        }
        return sb.toString()
    }

    private fun ordinal(d: Int): String = when {
        d % 100 in 11..13 -> "th"
        d % 10 == 1 -> "st"
        d % 10 == 2 -> "nd"
        d % 10 == 3 -> "rd"
        else -> "th"
    }

    private val wdWords = mapOf(
        "monday" to 1, "tuesday" to 2, "wednesday" to 3, "thursday" to 4, "friday" to 5, "saturday" to 6, "sunday" to 7,
        "mon" to 1, "tue" to 2, "wed" to 3, "thu" to 4, "fri" to 5, "sat" to 6, "sun" to 7,
        "luni" to 1, "marți" to 2, "marti" to 2, "miercuri" to 3, "joi" to 4, "vineri" to 5, "sâmbătă" to 6, "sambata" to 6, "sâmbata" to 6, "duminică" to 7, "duminica" to 7,
    )

    private fun unit(u: String): Char? = when (u) {
        "d", "day", "days", "zi", "zile", "ziua" -> 'd'
        "w", "week", "weeks", "săptămână", "săptămâni", "saptamana", "saptamani" -> 'w'
        "m", "month", "months", "lună", "luni", "luna" -> 'm'
        "y", "year", "years", "an", "ani" -> 'y'
        else -> null
    }

    private fun shift(date: String, n: Int, u: Char): String = when (u) {
        'd' -> addDays(date, n)
        'w' -> addDays(date, 7 * n)
        'm' -> addMonths(date, n)
        else -> addYears(date, n)
    }

    private fun nextWd(today: String, wd: Int): String { val cur = weekday(today); var d = wd - cur; if (d <= 0) d += 7; return addDays(today, d) }
    private fun prevWd(today: String, wd: Int): String { val cur = weekday(today); var d = cur - wd; if (d <= 0) d += 7; return addDays(today, -d) }

    /** „mâine”, „next friday”, „+2w”, „peste 3 zile”, „end of month”, „25.12.2026” → AAAA-LL-ZZ, sau null. */
    fun natural(phrase: String, today: String): String? {
        val p = phrase.trim().lowercase().replace(Regex("""\s+"""), " ")
        if (p.isEmpty() || parse(today) == null) return null
        parse(p)?.let { return p }
        Regex("""^(\d{1,2})[./](\d{1,2})[./](\d{4})$""").matchEntire(p)?.let { m ->
            val s = pad(m.groupValues[3].toInt(), 4) + "-" + pad(m.groupValues[2].toInt(), 2) + "-" + pad(m.groupValues[1].toInt(), 2)
            return if (parse(s) != null) s else null
        }
        when (p) {
            "today", "now", "azi", "astăzi", "astazi" -> return today
            "tomorrow", "mâine", "maine" -> return addDays(today, 1)
            "yesterday", "ieri" -> return addDays(today, -1)
            "day after tomorrow", "poimâine", "poimaine" -> return addDays(today, 2)
            "day before yesterday", "alaltăieri", "alaltaieri" -> return addDays(today, -2)
            "next week", "săptămâna viitoare", "saptamana viitoare" -> return addDays(today, 7)
            "last week", "săptămâna trecută", "saptamana trecuta" -> return addDays(today, -7)
            "next month", "luna viitoare" -> return addMonths(today, 1)
            "last month", "luna trecută", "luna trecuta" -> return addMonths(today, -1)
            "next year", "anul viitor" -> return addYears(today, 1)
            "last year", "anul trecut" -> return addYears(today, -1)
            "end of week", "sfârșitul săptămânii", "sfarsitul saptamanii" -> return endOfWeek(today)
            "start of week", "începutul săptămânii", "inceputul saptamanii" -> return startOfWeek(today)
            "end of month", "sfârșitul lunii", "sfarsitul lunii" -> return endOfMonth(today)
            "start of month", "începutul lunii", "inceputul lunii" -> return startOfMonth(today)
            "end of year", "sfârșitul anului", "sfarsitul anului" -> return endOfYear(today)
            "start of year", "începutul anului", "inceputul anului" -> return startOfYear(today)
        }
        Regex("""^([+-])\s?(\d+)\s?([a-zăâîșț]+)$""").matchEntire(p)?.let { m ->
            val u = unit(m.groupValues[3]) ?: return null
            val n = m.groupValues[2].toInt()
            return shift(today, if (m.groupValues[1] == "-") -n else n, u)
        }
        Regex("""^(?:in|peste) (\d+) ([a-zăâîșț]+)$""").matchEntire(p)?.let { m ->
            val u = unit(m.groupValues[2]) ?: return null
            return shift(today, m.groupValues[1].toInt(), u)
        }
        Regex("""^(\d+) ([a-zăâîșț]+) ago$""").matchEntire(p)?.let { m ->
            val u = unit(m.groupValues[2]) ?: return null
            return shift(today, -m.groupValues[1].toInt(), u)
        }
        Regex("""^acum (\d+) ([a-zăâîșț]+)$""").matchEntire(p)?.let { m ->
            val u = unit(m.groupValues[2]) ?: return null
            return shift(today, -m.groupValues[1].toInt(), u)
        }
        Regex("""^(?:(next|this|last) )?([a-zăâîșț]+)(?: (viitoare|viitor|trecută|trecuta|trecut))?$""").matchEntire(p)?.let { m ->
            val wd = wdWords[m.groupValues[2]] ?: return null
            val dir = m.groupValues[1]
            val ro = m.groupValues[3]
            return if (dir == "last" || ro.startsWith("trecut")) prevWd(today, wd) else nextWd(today, wd)
        }
        return null
    }
}
