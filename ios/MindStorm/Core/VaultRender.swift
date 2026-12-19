import Foundation

// Portul Swift al Render.kt (partea 1): HtmlOut — nota ca HTML/XHTML, cu legăturile către note rezolvate în vault.

private let rImgExt: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "avif"]
private func rIsImage(_ t: String) -> Bool { rImgExt.contains(KU.lower(MDK.afterLast(t, 46))) }

private let rSlugDrop = RX("[^\\p{L}\\p{N}" + KU.WSC + "\\-]")
private let rSlugWs = RX(KU.WS + "+")

private func rSlug(_ s: String) -> String {
    let a = rSlugDrop.replace(KU.lower(s)) { _ in "" }
    let b = rSlugWs.replace(MDK.trim(a)) { _ in "-" }
    return b.isEmpty ? "x" : b
}

private func rUp16(_ u: UInt16) -> UInt16 {
    guard let s = Unicode.Scalar(u) else { return u }
    let m = s.properties.uppercaseMapping.utf16
    return m.count == 1 ? m.first! : u
}

private func rLo16(_ u: UInt16) -> UInt16 {
    guard let s = Unicode.Scalar(u) else { return u }
    let m = s.properties.lowercaseMapping.utf16
    return m.count == 1 ? m.first! : u
}

/// `String.equals(other, ignoreCase = true)` din Kotlin (comparație pe unități UTF-16).
private func rSameIC(_ a: String, _ b: String) -> Bool {
    let x = Array(a.utf16), y = Array(b.utf16)
    if x.count != y.count { return false }
    for k in 0..<x.count where x[k] != y[k] {
        let ux = rUp16(x[k]), uy = rUp16(y[k])
        if !(ux == uy || rLo16(ux) == rLo16(uy)) { return false }
    }
    return true
}

/// Notă → HTML/XHTML. `href` spune cum arată adresa unei note (altă pagină, capitol EPUB).
final class HtmlOut {
    private let v: Vault?
    private let from: String?
    private let href: (String) -> String?
    private let depth: Int
    private var fns: [(id: String, inl: [MI])] = []
    private var used: [String] = []

    static func defaultHref(_ p: String) -> String? { KU.lit(Md.baseName(p), " ", "-") + ".html" }

    init(_ v: Vault? = nil, _ from: String? = nil, _ href: @escaping (String) -> String? = HtmlOut.defaultHref, _ depth: Int = 0) {
        self.v = v
        self.from = from
        self.href = href
        self.depth = depth
    }

    private func esc(_ s: String) -> String { Markup.escape(s) }

    func inl(_ k: [MI]) -> String {
        var b = ""
        for x in k {
            switch x {
            case .t(let s): b += esc(s)
            case .strong(let k): b += "<strong>" + inl(k) + "</strong>"
            case .em(let k): b += "<em>" + inl(k) + "</em>"
            case .del(let k): b += "<del>" + inl(k) + "</del>"
            case .mark(let k): b += "<mark>" + inl(k) + "</mark>"
            case .code(let s): b += "<code>" + esc(s) + "</code>"
            case .link(let k, let url): b += "<a href=\"" + esc(url) + "\">" + inl(k) + "</a>"
            case .img(let alt, let url): b += "<img src=\"" + esc(url) + "\" alt=\"" + esc(alt) + "\"/>"
            case .tag(let s): b += "<span class=\"tag\">#" + esc(s) + "</span>"
            case .math(let tex): b += "<span class=\"math\">" + esc(tex) + "</span>"
            case .fnRef(let id):
                if !used.contains(id) { used.append(id) }
                let n = used.firstIndex(of: id)! + 1
                b += "<sup><a id=\"fnref-" + esc(id) + "\" href=\"#fn-" + esc(id) + "\">" + String(n) + "</a></sup>"
            case .br: b += "<br/>"
            case .wiki(let target, let label, let embed, let anchor): b += wiki(target, label, embed, anchor)
            }
        }
        return b
    }

    private func wiki(_ target: String, _ lab: String, _ embed: Bool, _ anchor: String) -> String {
        let label = lab.isEmpty ? (target.isEmpty ? MDK.trimSet(anchor, "#^", end: false) : target) : lab
        if target.isEmpty { return "<span class=\"wl\">" + esc(label) + "</span>" }
        if embed && rIsImage(target) { return "<img src=\"" + esc(target) + "\" alt=\"" + esc(lab.isEmpty ? target : lab) + "\"/>" }
        let p = v?.resolve(target, from: from)
        if embed {
            guard let p = p, let v = v, depth < 2 else { return "<span class=\"wl missing\">" + esc(label) + "</span>" }
            var txt = v.text(p) ?? ""
            if MDK.sw(anchor, "#") {
                let want = MDK.trim(MDK.str(MDK.u(anchor).dropFirst()))
                let hs = Md.parse(txt).headings
                if let i = hs.firstIndex(where: { rSameIC(MDK.trim($0.text), want) }), let r = Sections.range(txt, i) {
                    let ls = MDK.split(txt)
                    let lo = min(max(r.0, 0), ls.count)
                    let hi = min(max(r.1, lo), ls.count)
                    txt = ls[lo..<hi].joined(separator: "\n")
                }
            }
            let inner = HtmlOut(v, p, href, depth + 1).blocks(MdDoc.parse(txt))
            return "<div class=\"embed\">" + inner + "</div>"
        }
        if p == nil && v != nil { return "<span class=\"wl missing\">" + esc(label) + "</span>" }
        guard let pp = p, let h = href(pp) else { return "<span class=\"wl\">" + esc(label) + "</span>" }
        let frag = MDK.sw(anchor, "#") ? "#" + rSlug(MDK.str(MDK.u(anchor).dropFirst())) : ""
        return "<a class=\"wl\" href=\"" + esc(h + frag) + "\">" + esc(label) + "</a>"
    }

    func blocks(_ bs: [MB]) -> String {
        var b = ""
        for x in bs { b += block(x) }
        return b
    }

    /// Notele de subsol folosite, la sfârșit.
    func footnotes() -> String {
        if used.isEmpty { return "" }
        var b = "<hr/><ol class=\"footnotes\">"
        var k = 0
        while k < used.count {   // în Kotlin, o notă care citează altă notă aici dădea ConcurrentModificationException; aici notele noi se adaugă la coadă
            let id = used[k]
            k += 1
            guard let d = fns.first(where: { $0.id == id }) else { continue }
            let body = inl(d.inl)
            b += "<li id=\"fn-" + esc(id) + "\">" + body + " <a href=\"#fnref-" + esc(id) + "\">↩</a></li>"
        }
        return b + "</ol>"
    }

    func block(_ x: MB) -> String {
        switch x {
        case .h(let level, let ks):
            let body = inl(ks)
            return "<h\(level) id=\"" + esc(rSlug(MdDoc.plain(ks))) + "\">" + body + "</h\(level)>\n"
        case .p(let ks): return "<p>" + inl(ks) + "</p>\n"
        case .code(let lang, let text):
            return "<pre><code" + (lang.isEmpty ? "" : " class=\"language-" + esc(lang) + "\"") + ">" + esc(text) + "</code></pre>\n"
        case .hr: return "<hr/>\n"
        case .math(let tex): return "<div class=\"math\">" + esc(tex) + "</div>\n"
        case .fn(let id, let ks): fns.append((id: id, inl: ks)); return ""
        case .q(let bs, let callout, let title, _):
            guard let co = callout else { return "<blockquote>\n" + blocks(bs) + "</blockquote>\n" }
            let head = title.isEmpty ? esc(MDK.capitalized(co)) : inl(title)
            let body = blocks(bs)
            return "<div class=\"callout " + esc(co) + "\"><div class=\"callout-title\">" + head + "</div>\n" + body + "</div>\n"
        case .li(let items, let ordered, let start):
            let tag = ordered ? "ol" : "ul"
            var b = "<" + tag + (ordered && start != 1 ? " start=\"\(start)\"" : "") + ">\n"
            for it in items {
                var inner = ""
                for (i, k) in it.blocks.enumerated() {
                    if i == 0, case .p(let ks) = k { inner += inl(ks) } else { inner += "\n" + block(k) }
                }
                if let t = it.task {
                    b += "<li class=\"task\"><input type=\"checkbox\" disabled=\"disabled\"" + (t != " " ? " checked=\"checked\"" : "") + "/> " + inner + "</li>\n"
                } else { b += "<li>" + inner + "</li>\n" }
            }
            return b + "</" + tag + ">\n"
        case .tbl(let head, let rows, let align):
            func st(_ i: Int) -> String {
                switch i < align.count ? align[i] : "n" {
                case "c": return " style=\"text-align:center\""
                case "r": return " style=\"text-align:right\""
                case "l": return " style=\"text-align:left\""
                default: return ""
                }
            }
            var b = "<table>\n<thead><tr>"
            for (i, c) in head.enumerated() { b += "<th" + st(i) + ">" + inl(c) + "</th>" }
            b += "</tr></thead>\n<tbody>\n"
            for r in rows {
                b += "<tr>"
                for (i, c) in r.enumerated() { b += "<td" + st(i) + ">" + inl(c) + "</td>" }
                b += "</tr>\n"
            }
            return b + "</tbody></table>\n"
        }
    }
}
