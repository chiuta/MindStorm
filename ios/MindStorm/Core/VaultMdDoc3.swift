import Foundation

// Portul Swift al MdDoc.kt (partea 3): conținutul în linie și textul simplu. Indicii sunt unități UTF-16, ca în Kotlin.

extension MdDoc {
    private static func rxi(_ parts: String...) -> RX { RX(parts.joined()) }

    private static let reWiki = rxi(#"^(!?)\[\[([^\[\]\n]+)\]\]"#)
    private static let reImg = rxi(#"^!\[([^\]\n]*)\]\(([^)"#, KU.WSC, #"]+)(?:"#, KU.WS, #"+"[^"]*")?\)"#)
    private static let reLink = rxi(#"^\[([^\]\n]*)\]\(([^)"#, KU.WSC, #"]+)(?:"#, KU.WS, #"+"[^"]*")?\)"#)
    private static let reFnRef = rxi(#"^\[\^([^\]"#, KU.WSC, #"]+)\]"#)
    private static let reTagAt = rxi(#"^#([\p{L}\p{N}_\-/]*\p{L}[\p{L}\p{N}_\-/]*)"#)
    private static let reAuto = rxi(#"^<((?:https?|mailto):[^>"#, KU.WSC, #"]+)>"#)
    private static let reUrl = rxi("^https?://[^", KU.WSC, #"<>)\]]+"#)
    private static let reMath = rxi(#"^\$([^"#, KU.WSC, #"$](?:[^$\n]*[^"#, KU.WSC, #"$])?)\$(?![0-9])"#)
    private static let reBr = RX("^<br" + KU.WS + "*/?>", [.caseInsensitive])

    /// Prima potrivire, ancorată la începutul șirului (grupurile lipsă = "").
    private static func find(_ r: RX, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = r.re.firstMatch(in: s, options: [.anchored], range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { k in
            let g = m.range(at: k)
            return g.location == NSNotFound ? "" : ns.substring(with: g)
        }
    }

    static func inline(_ src: String) -> [MI] { inlineU(MDK.u(src)) }

    private static func inlineU(_ src: [UInt16]) -> [MI] {
        var out: [MI] = []
        var buf: [UInt16] = []
        var i = 0
        let n = src.count
        func flush() { if !buf.isEmpty { out.append(.t(s: MDK.str(buf))); buf.removeAll() } }
        func rest() -> String { MDK.str(src[i...]) }
        func close(_ mark: [UInt16], _ from: Int) -> Int {
            var j = from
            while j < n {
                let k = MDK.indexOf(src, mark, j)
                if k < 0 { return -1 }
                if k > from && !MDK.isWs(src[k - 1]) { return k }
                j = k + 1
            }
            return -1
        }
        while i < n {
            let c = src[i]
            if c == 92 && i + 1 < n {
                if src[i + 1] == 10 { flush(); out.append(.br); i += 2; continue }
                if !MDK.isLetterOrDigit(src[i + 1]) && !MDK.isWs(src[i + 1]) { buf.append(src[i + 1]); i += 2; continue }
            }
            if c == 10 {
                flush()
                if case .br? = out.last {} else { out.append(.br) }
                i += 1
                continue
            }
            if c == 32 && MDK.starts(src, [32, 32, 10], i) { flush(); out.append(.br); i += 3; continue }
            if c == 96 {
                var ticks = 0
                while i + ticks < n && src[i + ticks] == 96 { ticks += 1 }
                let e = MDK.indexOf(src, [UInt16](repeating: 96, count: ticks), i + ticks)
                if e > 0 { flush(); out.append(.code(s: MDK.trim(MDK.sub(src, i + ticks, e)))); i = e + ticks; continue }
            }
            if c == 36 {
                if let m = find(reMath, rest()) { flush(); out.append(.math(tex: m[1])); i += m[0].utf16.count; continue }
            }
            if c == 33 || c == 91 {
                let rs = rest()
                if let w = find(reWiki, rs) {
                    flush()
                    let ia = MDK.u(w[2])
                    let bar = ia.firstIndex(of: 124)
                    let label: String = bar == nil ? "" : MDK.trim(MDK.str(ia[(bar! + 1)...]))
                    let tgt: [UInt16] = bar == nil ? ia : Array(ia[0..<bar!])
                    let hp = tgt.firstIndex(where: { $0 == 35 || $0 == 94 })
                    let anchor: String = hp == nil ? "" : MDK.str(tgt[hp!...])
                    let name = MDK.trim(MDK.str(tgt.prefix(while: { $0 != 35 && $0 != 94 })))
                    out.append(.wiki(target: name, label: label, embed: w[1] == "!", anchor: anchor))
                    i += w[0].utf16.count
                    continue
                }
                if let im = find(reImg, rs) { flush(); out.append(.img(alt: im[1], url: im[2])); i += im[0].utf16.count; continue }
                if c == 91 {
                    if let fr = find(reFnRef, rs) { flush(); out.append(.fnRef(id: fr[1])); i += fr[0].utf16.count; continue }
                    if let lk = find(reLink, rs) { flush(); out.append(.link(k: inlineU(MDK.u(lk[1])), url: lk[2])); i += lk[0].utf16.count; continue }
                }
            }
            if c == 60 {
                let rs = rest()
                if let a = find(reAuto, rs) {
                    flush()
                    let shown = MDK.sw(a[1], "mailto:") ? MDK.str(MDK.u(a[1]).dropFirst(7)) : a[1]
                    out.append(.link(k: [.t(s: shown)], url: a[1]))
                    i += a[0].utf16.count
                    continue
                }
                if let br = find(reBr, rs) { flush(); out.append(.br); i += br[0].utf16.count; continue }
            }
            if c == 104 && (i == 0 || !MDK.isWord(src[i - 1])) {
                if let u = find(reUrl, rest()) {
                    flush()
                    let t = MDK.trimSet(u[0], ".,;:!?", start: false)
                    out.append(.link(k: [.t(s: t)], url: t))
                    i += t.utf16.count
                    continue
                }
            }
            if c == 42 || c == 95 {
                let dbl = i + 1 < n && src[i + 1] == c
                let mark: [UInt16] = dbl ? [c, c] : [c]
                let intra = c == 95 && i > 0 && MDK.isWord(src[i - 1])
                if !intra && i + mark.count < n && !MDK.isWs(src[i + mark.count]) {
                    let e = close(mark, i + mark.count)
                    let okClose = e > 0 && !(c == 95 && e + mark.count < n && MDK.isWord(src[e + mark.count]))
                    if okClose {
                        flush()
                        let k = inlineU(Array(src[(i + mark.count)..<e]))
                        out.append(dbl ? .strong(k: k) : .em(k: k))
                        i = e + mark.count
                        continue
                    }
                }
            }
            if (c == 126 || c == 61) && i + 1 < n && src[i + 1] == c {
                if i + 2 < n && !MDK.isWs(src[i + 2]) {
                    let e = close([c, c], i + 2)
                    if e > 0 {
                        flush()
                        let k = inlineU(Array(src[(i + 2)..<e]))
                        out.append(c == 126 ? .del(k: k) : .mark(k: k))
                        i = e + 2
                        continue
                    }
                }
            }
            if c == 35 && (i == 0 || !(MDK.isWord(src[i - 1]) || src[i - 1] == 47 || src[i - 1] == 38 || src[i - 1] == 35 || src[i - 1] == 92)) {
                if let t = find(reTagAt, rest()) {
                    flush()
                    out.append(.tag(s: MDK.trimSet(t[1], "/", start: false)))
                    i += t[0].utf16.count
                    continue
                }
            }
            buf.append(c)
            i += 1
        }
        flush()
        return out
    }

    /// Textul simplu al unui conținut în linie (fără marcaje).
    static func plain(_ k: [MI]) -> String {
        var b = ""
        for x in k {
            switch x {
            case .t(let s): b += s
            case .strong(let k), .em(let k), .del(let k), .mark(let k): b += plain(k)
            case .code(let s): b += s
            case .link(let k, _): b += plain(k)
            case .wiki(let target, let label, _, _): b += label.isEmpty ? target : label
            case .img(let alt, _): b += alt
            case .tag(let s): b += "#" + s
            case .math(let tex): b += tex
            case .fnRef: break
            case .br: b += " "
            }
        }
        return b
    }
}
