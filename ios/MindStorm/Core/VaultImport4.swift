import Foundation

// Portul Swift al Import.kt (4/4): IcsItem, Ics, VCard, Bookmarks. Liniile se desfac cu „\r\n” → „\n” literal, nu cu `components(separatedBy:)`.

/// Un eveniment sau o sarcină dintr-un fișier iCalendar.
struct IcsItem {
    let kind: String
    let summary: String
    let date: String
    let time: String
    let endDate: String
    let endTime: String
    let place: String
    let desc: String
    let rrule: String
    let status: String
}

enum Ics {
    static func unfold(_ text: String) -> [String] {
        var out: [String] = []
        for l in IX.splitLF(KU.lit(KU.lit(text, "\r\n", "\n"), "\r", "\n")) {
            if (IX.starts(l, " ") || IX.starts(l, "\t")) && !out.isEmpty { out[out.count - 1] += IX.sub16(l, 1) } else { out.append(l) }
        }
        return out
    }

    static func unesc(_ s: String) -> String {
        KU.lit(KU.lit(KU.lit(KU.lit(KU.lit(s, "\\n", "\n"), "\\N", "\n"), "\\,", ","), "\\;", ";"), "\\\\", "\\")
    }

    /// Împarte „CHEIE;parametri:valoare” la primul „:” (indici UTF-16); nil fără „:”.
    static func keyValue(_ u: String) -> (String, String)? {
        let a = Array(u.utf16)
        guard let c = a.firstIndex(of: 58) else { return nil }
        return (String(decoding: a[..<c], as: UTF16.self), String(decoding: a[(c + 1)...], as: UTF16.self))
    }

    static func parse(_ text: String) -> [IcsItem] {
        var out: [IcsItem] = []
        var kind = ""
        var m: [String: String] = [:]
        for l in unfold(text) {
            let u = KA.trim(l)
            if IX.starts(u, "BEGIN:VEVENT") || IX.starts(u, "BEGIN:VTODO") {
                kind = IX.ends(u, "VEVENT") ? "event" : "todo"
                m = [:]
                continue
            }
            if IX.starts(u, "END:VEVENT") || IX.starts(u, "END:VTODO") {
                let s = Iso.compact(m["DTSTART"] ?? m["DUE"] ?? "")
                let e = Iso.compact(m["DTEND"] ?? m["DUE"] ?? "")
                out.append(IcsItem(kind: kind, summary: unesc(m["SUMMARY"] ?? ""), date: s.0, time: s.1, endDate: e.0, endTime: e.1,
                                   place: unesc(m["LOCATION"] ?? ""), desc: unesc(m["DESCRIPTION"] ?? ""), rrule: m["RRULE"] ?? "", status: m["STATUS"] ?? ""))
                kind = ""
                continue
            }
            if kind.isEmpty { continue }
            guard let (head, value) = keyValue(u) else { continue }
            let key = IX.before(head, ";").uppercased()
            if m[key] == nil { m[key] = value }
        }
        return out
    }

    private static func d(_ x: String) -> String { KU.lit(x, "-", "") }

    private static func fold(_ l: String) -> String {
        var b = ""
        var n = 0
        for sc in l.unicodeScalars {
            let w = String(sc).utf8.count
            if n + w > 74 { b += "\r\n "; n = 1 }
            b.unicodeScalars.append(sc)
            n += w
        }
        return b
    }

    private static func esc(_ s: String) -> String { KU.lit(KU.lit(KU.lit(KU.lit(s, "\\", "\\\\"), ";", "\\;"), ",", "\\,"), "\n", "\\n") }

    private static func hex(_ s: String) -> String { String(Zip.crc32(Data(s.utf8)), radix: 16) }

    /// Evenimente (dată/dată sfârșit/oră/loc) și sarcini cu scadență → iCalendar.
    static func build(_ events: [(String, String, String)], _ todos: [(String, String, Bool)], _ today: String, _ name: String) -> String {
        var l: [String] = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//MINDSTORM//Vault//EN", "CALSCALE:GREGORIAN", "X-WR-CALNAME:" + esc(name)]
        for (i, ev) in events.enumerated() {
            let (summary, start, endIn) = ev
            let (sd, st) = Iso.parse(start)
            let (ed, et) = Iso.parse(endIn)
            l.append("BEGIN:VEVENT"); l.append("UID:ev" + String(i) + "-" + hex(summary) + "@mindstorm"); l.append("DTSTAMP:" + d(today) + "T000000Z")
            if st.isEmpty {
                l.append("DTSTART;VALUE=DATE:" + d(sd))
                l.append("DTEND;VALUE=DATE:" + d(DateX.addDays(ed.isEmpty ? sd : ed, 1)))
            } else {
                l.append("DTSTART:" + d(sd) + "T" + KU.lit(st, ":", "") + "00")
                l.append("DTEND:" + d(ed.isEmpty ? sd : ed) + "T" + KU.lit(et.isEmpty ? st : et, ":", "") + "00")
            }
            l.append("SUMMARY:" + esc(summary)); l.append("END:VEVENT")
        }
        for (i, td) in todos.enumerated() {
            let (summary, due, done) = td
            l.append("BEGIN:VTODO"); l.append("UID:td" + String(i) + "-" + hex(summary) + "@mindstorm"); l.append("DTSTAMP:" + d(today) + "T000000Z")
            l.append("DUE;VALUE=DATE:" + d(due)); l.append("SUMMARY:" + esc(summary)); l.append("STATUS:" + (done ? "COMPLETED" : "NEEDS-ACTION")); l.append("END:VTODO")
        }
        l.append("END:VCALENDAR")
        return l.map { fold($0) + "\r\n" }.joined()
    }
}

/// `VCard` din Kotlin (importul de contacte). În Swift `VCard` e deja cartonașul de învățat (VaultExtras.swift), de aceea aici se numește `VCardIn`.
enum VCardIn {
    static func parse(_ text: String) -> [INote] {
        var out: [INote] = []
        var cur: [String: [String]]? = nil
        for l in Ics.unfold(text) {
            let u = KA.trim(l)
            let up = u.uppercased()
            if up == "BEGIN:VCARD" { cur = [:]; continue }
            if up == "END:VCARD" {
                guard let m = cur else { continue }
                cur = nil
                let n: [String] = m["N"]?.first.map { IX.split($0, ";").map { KA.trim(Ics.unesc($0)) } } ?? []
                var name = KA.trim(Ics.unesc(m["FN"]?.first ?? ""))
                if name.isEmpty {
                    var parts: [String] = []
                    if n.count > 1 { parts.append(n[1]) }
                    if n.count > 0 { parts.append(n[0]) }
                    name = parts.filter { !$0.isEmpty }.joined(separator: " ")
                }
                if name.isEmpty { name = m["ORG"]?.first.map { KA.trim(KU.lit(Ics.unesc($0), ";", " ")) } ?? "Contact" }
                var props: [(String, String)] = []
                func add(_ k: String, _ vs: [String]?, _ f: ((String) -> String)? = nil) {
                    let g: (String) -> String = f ?? { KA.trim(Ics.unesc($0)) }
                    guard let vs = vs else { return }
                    let x = vs.map(g).filter { !$0.isEmpty }
                    if !x.isEmpty { props.append((k, x.count == 1 ? Props.scalar(x[0]) : Props.list(x))) }
                }
                add("phone", m["TEL"]); add("email", m["EMAIL"]); add("org", m["ORG"]) { KA.trim(KU.lit(Ics.unesc($0), ";", " ")) }; add("title", m["TITLE"])
                if let b = m["BDAY"]?.first { let x = Iso.compact(KU.lit(b, "-", "")); if !x.0.isEmpty { props.append(("birthday", x.0)) } }
                add("address", m["ADR"]) { IX.split(Ics.unesc($0), ";").map { KA.trim($0) }.filter { !$0.isEmpty }.joined(separator: ", ") }; add("url", m["URL"])
                if let cats = m["CATEGORIES"]?.flatMap({ IX.split($0, ",") }).map({ KU.lit(KA.trim(Ics.unesc($0)), " ", "-") }).filter({ !$0.isEmpty }), !cats.isEmpty {
                    props.append(("tags", Props.list(cats)))
                }
                let note = KA.trim(Ics.unesc(m["NOTE"]?.first ?? ""))
                out.append(INote(name, "# " + name + "\n" + (note.isEmpty ? "" : "\n" + note + "\n"), props))
                continue
            }
            guard cur != nil, let (head, value) = Ics.keyValue(u) else { continue }
            let key = IX.afterLast(IX.before(head, ";").uppercased(), ".")
            cur![key, default: []].append(value)
        }
        return out
    }
}

/// Favoritele exportate de browsere (format Netscape) → dosare și legături.
enum Bookmarks {
    struct Mark {
        let folder: [String]
        let title: String
        let url: String
        let added: String
    }

    private static let reWs = RX(KU.WS + "+")

    static func parse(_ html: String) -> [Mark] {
        var out: [Mark] = []
        func walk(_ n: XNode, _ stack: [String]) {
            var pending: String? = nil
            for k in n.kids {
                switch k.name {
                case "h3", "h1": pending = KA.trim(k.content())
                case "a":
                    let href = k.attr("href")
                    if !href.isEmpty && !IX.starts(href, "place:") {
                        let ts = Int64(k.attr("add_date"))
                        var title = KA.trim(reWs.replace(k.content()) { _ in " " })
                        if title.isEmpty { title = href }
                        out.append(Mark(folder: stack, title: title, url: href, added: (ts != nil && ts! > 0) ? Iso.fromEpoch(ts!).0 : ""))
                    }
                case "dl":
                    walk(k, pending != nil ? stack + [pending!] : stack)
                    pending = nil
                default:
                    if !k.isText {
                        walk(k, stack)
                        if k.name == "dt" && pending != nil && k.first("h3") != nil { pending = nil }
                    }
                }
            }
        }
        walk(Markup.parse(html, true), [])
        return out
    }
}
