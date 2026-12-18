import Foundation

// Portul Swift al DateX.kt: calendar fără Calendar/DateFormatter, date „AAAA-LL-ZZ”.
// Formatare cu jetoane YYYY, MM, DD, dddd, HH, mm, ww, [text literal]; limbaj natural în engleză și română.

struct YMD: Equatable { var y: Int; var m: Int; var d: Int }

enum DateX {
    private static let reDate = RX(#"^([0-9]{4})-([0-9]{2})-([0-9]{2})$"#)
    private static let reSpaces = RX(#"[ \t\n\x0B\f\r]+"#)
    private static let reDotted = RX(#"^([0-9]{1,2})[./]([0-9]{1,2})[./]([0-9]{4})$"#)
    private static let reSigned = RX(#"^([+-])[ \t\n\x0B\f\r]?([0-9]+)[ \t\n\x0B\f\r]?([a-zăâîșț]+)$"#)
    private static let reIn = RX(#"^(?:in|peste) ([0-9]+) ([a-zăâîșț]+)$"#)
    private static let reAgo = RX(#"^([0-9]+) ([a-zăâîșț]+) ago$"#)
    private static let reAcum = RX(#"^acum ([0-9]+) ([a-zăâîșț]+)$"#)
    private static let reWeekday = RX(#"^(?:(next|this|last) )?([a-zăâîșț]+)(?: (viitoare|viitor|trecută|trecuta|trecut))?$"#)

    static func epochDay(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let yy: Int = m <= 2 ? y - 1 : y
        let era: Int = (yy >= 0 ? yy : yy - 399) / 400
        let yoe: Int = yy - era * 400
        let mp: Int = (m + 9) % 12
        let doy: Int = (153 * mp + 2) / 5 + d - 1
        let doe: Int = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    static func civil(_ z0: Int) -> YMD {
        let z: Int = z0 + 719468
        let era: Int = (z >= 0 ? z : z - 146096) / 146097
        let doe: Int = z - era * 146097
        let yoe: Int = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy: Int = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp: Int = (5 * doy + 2) / 153
        let d: Int = doy - (153 * mp + 2) / 5 + 1
        let m: Int = mp < 10 ? mp + 3 : mp - 9
        let y: Int = yoe + era * 400 + (m <= 2 ? 1 : 0)
        return YMD(y: y, m: m, d: d)
    }

    static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }

    static func daysIn(_ y: Int, _ m: Int) -> Int {
        switch m {
        case 2: return isLeap(y) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    static func parse(_ s: String) -> YMD? {
        guard let g = reDate.full(s.trimmed), let y = Int(g[1]), let mo = Int(g[2]), let d = Int(g[3]) else { return nil }
        if mo < 1 || mo > 12 || d < 1 || d > daysIn(y, mo) { return nil }
        return YMD(y: y, m: mo, d: d)
    }

    static func str(_ ed: Int) -> String {
        let c = civil(ed)
        return pad(c.y, 4) + "-" + pad(c.m, 2) + "-" + pad(c.d, 2)
    }

    static func pad(_ n: Int, _ w: Int) -> String {
        let s = String(n)
        return s.count >= w ? s : String(repeating: "0", count: w - s.count) + s
    }

    static func ed(_ date: String) -> Int? {
        guard let c = parse(date) else { return nil }
        return epochDay(c.y, c.m, c.d)
    }

    static func addDays(_ date: String, _ n: Int) -> String {
        guard let e = ed(date) else { return date }
        return str(e + n)
    }

    static func addMonths(_ date: String, _ n: Int) -> String {
        guard let c = parse(date) else { return date }
        let total: Int = c.y * 12 + (c.m - 1) + n
        let y: Int = total >= 0 ? total / 12 : (total - 11) / 12
        let m: Int = total - y * 12 + 1
        return pad(y, 4) + "-" + pad(m, 2) + "-" + pad(min(c.d, daysIn(y, m)), 2)
    }

    static func addYears(_ date: String, _ n: Int) -> String { addMonths(date, n * 12) }

    /// 1 = luni … 7 = duminică.
    static func weekday(_ date: String) -> Int {
        guard let e = ed(date) else { return 1 }
        return ((e + 3) % 7 + 7) % 7 + 1
    }

    static func dayOfYear(_ date: String) -> Int {
        guard let c = parse(date) else { return 1 }
        return epochDay(c.y, c.m, c.d) - epochDay(c.y, 1, 1) + 1
    }

    /// (an ISO, săptămâna ISO).
    static func isoWeek(_ date: String) -> (Int, Int) {
        guard let c = parse(date) else { return (0, 0) }
        let w: Int = (dayOfYear(date) - weekday(date) + 10) / 7
        if w < 1 { return (c.y - 1, weeksIn(c.y - 1)) }
        if w > weeksIn(c.y) { return (c.y + 1, 1) }
        return (c.y, w)
    }

    private static func weeksIn(_ y: Int) -> Int {
        let d = pad(y, 4) + "-12-28"
        return (dayOfYear(d) - weekday(d) + 10) / 7
    }

    static func quarter(_ date: String) -> Int {
        guard let c = parse(date) else { return 1 }
        return (c.m - 1) / 3 + 1
    }

    static func startOfWeek(_ date: String) -> String { addDays(date, 1 - weekday(date)) }
    static func endOfWeek(_ date: String) -> String { addDays(date, 7 - weekday(date)) }

    static func startOfMonth(_ date: String) -> String {
        guard let c = parse(date) else { return date }
        return pad(c.y, 4) + "-" + pad(c.m, 2) + "-01"
    }

    static func endOfMonth(_ date: String) -> String {
        guard let c = parse(date) else { return date }
        return pad(c.y, 4) + "-" + pad(c.m, 2) + "-" + pad(daysIn(c.y, c.m), 2)
    }

    static func startOfYear(_ date: String) -> String {
        guard let c = parse(date) else { return date }
        return pad(c.y, 4) + "-01-01"
    }

    static func endOfYear(_ date: String) -> String {
        guard let c = parse(date) else { return date }
        return pad(c.y, 4) + "-12-31"
    }

    private static let months: [String: String] = [
        "en": "January,February,March,April,May,June,July,August,September,October,November,December",
        "ro": "ianuarie,februarie,martie,aprilie,mai,iunie,iulie,august,septembrie,octombrie,noiembrie,decembrie",
        "fr": "janvier,février,mars,avril,mai,juin,juillet,août,septembre,octobre,novembre,décembre",
        "de": "Januar,Februar,März,April,Mai,Juni,Juli,August,September,Oktober,November,Dezember",
        "es": "enero,febrero,marzo,abril,mayo,junio,julio,agosto,septiembre,octubre,noviembre,diciembre",
        "it": "gennaio,febbraio,marzo,aprile,maggio,giugno,luglio,agosto,settembre,ottobre,novembre,dicembre",
        "pt": "janeiro,fevereiro,março,abril,maio,junho,julho,agosto,setembro,outubro,novembro,dezembro",
    ]
    private static let weekdays: [String: String] = [
        "en": "Monday,Tuesday,Wednesday,Thursday,Friday,Saturday,Sunday",
        "ro": "luni,marți,miercuri,joi,vineri,sâmbătă,duminică",
        "fr": "lundi,mardi,mercredi,jeudi,vendredi,samedi,dimanche",
        "de": "Montag,Dienstag,Mittwoch,Donnerstag,Freitag,Samstag,Sonntag",
        "es": "lunes,martes,miércoles,jueves,viernes,sábado,domingo",
        "it": "lunedì,martedì,mercoledì,giovedì,venerdì,sabato,domenica",
        "pt": "segunda-feira,terça-feira,quarta-feira,quinta-feira,sexta-feira,sábado,domingo",
    ]

    static func monthName(_ m: Int, _ lang: String = "en") -> String {
        let l: [String] = (months[lang] ?? months["en"] ?? "").components(separatedBy: ",")
        return m >= 1 && m <= l.count ? l[m - 1] : ""
    }

    static func weekdayName(_ wd: Int, _ lang: String = "en") -> String {
        let l: [String] = (weekdays[lang] ?? weekdays["en"] ?? "").components(separatedBy: ",")
        return wd >= 1 && wd <= l.count ? l[wd - 1] : ""
    }

    private static let tokens: [[Character]] = ["YYYY", "GGGG", "MMMM", "dddd", "MMM", "ddd", "YY", "MM", "DD", "Do", "dd", "HH", "hh", "mm", "ss", "WW", "ww", "M", "D", "d", "H", "h", "m", "s", "A", "a", "Q", "W", "w"].map { Array($0) }

    private static func tokenAt(_ p: [Character], _ i: Int) -> [Character]? {
        for t in tokens {
            if i + t.count <= p.count && Array(p[i..<(i + t.count)]) == t { return t }
        }
        return nil
    }

    /// Formatează o dată (și ora „HH:MM”) după un tipar cu jetoane; textul dintre [ ] rămâne neschimbat.
    static func format(_ date: String, _ pattern: String, _ time: String = "00:00", _ lang: String = "en") -> String {
        guard let c = parse(date) else { return date }
        let hm: [String] = time.components(separatedBy: ":")
        let hh: Int = (hm.count > 0 ? Int(hm[0]) : nil) ?? 0
        let mi: Int = (hm.count > 1 ? Int(hm[1]) : nil) ?? 0
        let wd = weekday(date)
        let iso = isoWeek(date)
        let iy = iso.0, iw = iso.1
        let h12: Int = hh % 12 == 0 ? 12 : hh % 12
        let p = Array(pattern)
        var sb = ""
        var i = 0
        while i < p.count {
            if p[i] == "[" {
                var j = -1
                var k = i + 1
                while k < p.count { if p[k] == "]" { j = k; break }; k += 1 }
                if j > 0 { sb += String(p[(i + 1)..<j]); i = j + 1; continue }
            }
            guard let hit = tokenAt(p, i) else { sb.append(p[i]); i += 1; continue }
            i += hit.count
            switch String(hit) {
            case "YYYY": sb += pad(c.y, 4)
            case "GGGG": sb += pad(iy, 4)
            case "YY": sb += pad(c.y % 100, 2)
            case "MMMM": sb += monthName(c.m, lang)
            case "MMM": sb += String(monthName(c.m, lang).prefix(3))
            case "MM": sb += pad(c.m, 2)
            case "M": sb += String(c.m)
            case "DD": sb += pad(c.d, 2)
            case "Do": sb += String(c.d) + ordinal(c.d)
            case "D": sb += String(c.d)
            case "dddd": sb += weekdayName(wd, lang)
            case "ddd": sb += String(weekdayName(wd, lang).prefix(3))
            case "dd": sb += String(weekdayName(wd, lang).prefix(2))
            case "d": sb += String(wd % 7)
            case "HH": sb += pad(hh, 2)
            case "H": sb += String(hh)
            case "hh": sb += pad(h12, 2)
            case "h": sb += String(h12)
            case "mm": sb += pad(mi, 2)
            case "m": sb += String(mi)
            case "ss": sb += "00"
            case "s": sb += "0"
            case "A": sb += hh < 12 ? "AM" : "PM"
            case "a": sb += hh < 12 ? "am" : "pm"
            case "Q": sb += String(quarter(date))
            case "WW", "ww": sb += pad(iw, 2)
            default: sb += String(iw)   // "W", "w"
            }
        }
        return sb
    }

    private static func ordinal(_ d: Int) -> String {
        let h = d % 100
        if h >= 11 && h <= 13 { return "th" }
        switch d % 10 {
        case 1: return "st"
        case 2: return "nd"
        case 3: return "rd"
        default: return "th"
        }
    }

    private static let wdWords: [String: Int] = [
        "monday": 1, "tuesday": 2, "wednesday": 3, "thursday": 4, "friday": 5, "saturday": 6, "sunday": 7,
        "mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6, "sun": 7,
        "luni": 1, "marți": 2, "marti": 2, "miercuri": 3, "joi": 4, "vineri": 5, "sâmbătă": 6, "sambata": 6, "sâmbata": 6, "duminică": 7, "duminica": 7,
    ]

    private static func unit(_ u: String) -> Character? {
        switch u {
        case "d", "day", "days", "zi", "zile", "ziua": return "d"
        case "w", "week", "weeks", "săptămână", "săptămâni", "saptamana", "saptamani": return "w"
        case "m", "month", "months", "lună", "luni", "luna": return "m"
        case "y", "year", "years", "an", "ani": return "y"
        default: return nil
        }
    }

    private static func shift(_ date: String, _ n: Int, _ u: Character) -> String {
        switch u {
        case "d": return addDays(date, n)
        case "w": return addDays(date, 7 * n)
        case "m": return addMonths(date, n)
        default: return addYears(date, n)
        }
    }

    private static func nextWd(_ today: String, _ wd: Int) -> String {
        let cur = weekday(today)
        var d = wd - cur
        if d <= 0 { d += 7 }
        return addDays(today, d)
    }

    private static func prevWd(_ today: String, _ wd: Int) -> String {
        let cur = weekday(today)
        var d = cur - wd
        if d <= 0 { d += 7 }
        return addDays(today, -d)
    }

    /// Ca `toInt()` din Kotlin: număr în intervalul Int32, altfel null (Kotlin ar arunca excepție).
    private static func num(_ s: String) -> Int? {
        guard let v = Int32(s) else { return nil }
        return Int(v)
    }

    /// „mâine”, „next friday”, „+2w”, „peste 3 zile”, „end of month”, „25.12.2026” → AAAA-LL-ZZ, sau nil.
    static func natural(_ phrase: String, _ today: String) -> String? {
        let p: String = reSpaces.replace(phrase.trimmed.lowercased()) { _ in " " }
        if p.isEmpty || parse(today) == nil { return nil }
        if parse(p) != nil { return p }
        if let m = reDotted.full(p) {
            guard let dd = num(m[1]), let mm = num(m[2]), let yy = num(m[3]) else { return nil }
            let s = pad(yy, 4) + "-" + pad(mm, 2) + "-" + pad(dd, 2)
            return parse(s) != nil ? s : nil
        }
        switch p {
        case "today", "now", "azi", "astăzi", "astazi": return today
        case "tomorrow", "mâine", "maine": return addDays(today, 1)
        case "yesterday", "ieri": return addDays(today, -1)
        case "day after tomorrow", "poimâine", "poimaine": return addDays(today, 2)
        case "day before yesterday", "alaltăieri", "alaltaieri": return addDays(today, -2)
        case "next week", "săptămâna viitoare", "saptamana viitoare": return addDays(today, 7)
        case "last week", "săptămâna trecută", "saptamana trecuta": return addDays(today, -7)
        case "next month", "luna viitoare": return addMonths(today, 1)
        case "last month", "luna trecută", "luna trecuta": return addMonths(today, -1)
        case "next year", "anul viitor": return addYears(today, 1)
        case "last year", "anul trecut": return addYears(today, -1)
        case "end of week", "sfârșitul săptămânii", "sfarsitul saptamanii": return endOfWeek(today)
        case "start of week", "începutul săptămânii", "inceputul saptamanii": return startOfWeek(today)
        case "end of month", "sfârșitul lunii", "sfarsitul lunii": return endOfMonth(today)
        case "start of month", "începutul lunii", "inceputul lunii": return startOfMonth(today)
        case "end of year", "sfârșitul anului", "sfarsitul anului": return endOfYear(today)
        case "start of year", "începutul anului", "inceputul anului": return startOfYear(today)
        default: break
        }
        if let m = reSigned.full(p) {
            guard let u = unit(m[3]), let n = num(m[2]) else { return nil }
            return shift(today, m[1] == "-" ? -n : n, u)
        }
        if let m = reIn.full(p) {
            guard let u = unit(m[2]), let n = num(m[1]) else { return nil }
            return shift(today, n, u)
        }
        if let m = reAgo.full(p) {
            guard let u = unit(m[2]), let n = num(m[1]) else { return nil }
            return shift(today, -n, u)
        }
        if let m = reAcum.full(p) {
            guard let u = unit(m[2]), let n = num(m[1]) else { return nil }
            return shift(today, -n, u)
        }
        if let m = reWeekday.full(p) {
            guard let wd = wdWords[m[2]] else { return nil }
            let dir = m[1]
            let ro = m[3]
            return (dir == "last" || ro.hasPrefix("trecut")) ? prevWd(today, wd) : nextWd(today, wd)
        }
        return nil
    }
}
