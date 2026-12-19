import Foundation

// Portul Swift al Analysis.kt, partea 2: asemănarea dintre note (TF-IDF și cosinus). Cuvintele au identificatori întregi (în ordinea apariției),
// iar vectorii rari sunt tablouri sortate după identificator: sumele se fac mereu în aceeași ordine, deci rezultatul e determinist.

/// Asemănarea dintre note după cuvintele lor (TF-IDF și cosinus), fără rețea și fără model: totul rămâne pe telefon.
final class Similar {
    typealias Vec = [(id: Int, w: Double)]

    let v: Vault
    let paths: [String]
    private let idx: [String: Int]
    private let terms: [String]
    private let vecs: [Vec]
    private let norm: [Double]

    private static let tok = RX(#"[\p{L}\p{N}]{3,}"#)

    /// Cuvintele unui text: cel puțin 3 litere sau cifre, cu cel puțin o literă (`Char.isLetter` din Kotlin, pe unități UTF-16).
    static func tokens(_ s: String) -> [String] {
        tok.all(KU.lower(s)).map { $0[0] }.filter { w in w.utf16.contains { KA.isLetterUnit($0) } }
    }

    init(_ v: Vault) {
        let paths = v.paths
        var ids: [[UInt16]: Int] = [:]
        var names: [String] = []
        var tfs: [[Int: Int]] = []
        for p in paths {
            var m: [Int: Int] = [:]
            for w in Similar.tokens(Md.baseName(p) + " " + Md.mask(Md.body(v.text(p) ?? ""))) {
                let key = Array(w.utf16)
                let id: Int
                if let k = ids[key] { id = k } else { id = names.count; ids[key] = id; names.append(w) }
                m[id, default: 0] += 1
            }
            tfs.append(m)
        }
        var df = [Int](repeating: 0, count: names.count)
        for m in tfs { for t in m.keys { df[t] += 1 } }
        let nDocs = paths.count
        let cut = nDocs >= 8 ? 0.6 * Double(nDocs) : Double.greatestFiniteMagnitude
        var vs: [Vec] = []
        for m in tfs {
            var r: Vec = []
            for (t, c) in m {
                let d = df[t]
                if Double(d) > cut { continue }
                r.append((id: t, w: (1 + log(Double(c))) * (log((Double(nDocs) + 1.0) / (Double(d) + 1.0)) + 1.0)))
            }
            r.sort { $0.id < $1.id }
            vs.append(r)
        }
        var idx: [String: Int] = [:]
        for (i, p) in paths.enumerated() { idx[p] = i }
        self.v = v
        self.paths = paths
        self.idx = idx
        self.terms = names
        self.vecs = vs
        self.norm = vs.map { vec in vec.reduce(0.0) { $0 + $1.w * $1.w }.squareRoot() }
    }

    private func dot(_ a: Vec, _ b: Vec) -> Double {
        var x = 0, y = 0
        var d = 0.0
        while x < a.count && y < b.count {
            if a[x].id == b[y].id { d += a[x].w * b[y].w; x += 1; y += 1 }
            else if a[x].id < b[y].id { x += 1 }
            else { y += 1 }
        }
        return d
    }

    func cosine(_ i: Int, _ j: Int) -> Double {
        norm[i] == 0.0 || norm[j] == 0.0 ? 0.0 : dot(vecs[i], vecs[j]) / (norm[i] * norm[j])
    }

    func similar(_ path: String, _ limit: Int = 15, _ minScore: Double = 0.05) throws -> [(String, Double)] {
        guard let i = idx[path] else { return [] }
        var c: [(Int, Double)] = []
        for j in 0..<paths.count where j != i {
            let s = cosine(i, j)
            if s >= minScore { c.append((j, s)) }
        }
        let sorted = KA.sorted(c) { a, b in
            let r = KU.cmpDouble(-a.1, -b.1)
            return r != 0 ? r : KA.cmp(paths[a.0], paths[b.0])
        }
        return try KA.take(sorted, limit).map { (paths[$0.0], $0.1) }
    }

    func keywords(_ path: String, _ limit: Int = 10) throws -> [(String, Double)] {
        guard let i = idx[path] else { return [] }
        let sorted = KA.sorted(vecs[i]) { a, b in
            let r = KU.cmpDouble(-a.w, -b.w)
            return r != 0 ? r : KA.cmp(terms[a.id], terms[b.id])
        }
        return try KA.take(sorted, limit).map { (terms[$0.id], $0.w) }
    }

    /// Perechi de note cu asemănare cel puțin `threshold`.
    func pairs(_ threshold: Double) -> [(String, String, Double)] {
        var post = [[Int]](repeating: [], count: terms.count)
        for i in 0..<paths.count { for e in vecs[i] { post[e.id].append(i) } }
        var out: [(Int, Int, Double)] = []
        for i in 0..<paths.count {
            var seen = Set<Int>()
            for e in vecs[i] { for j in post[e.id] where j > i { seen.insert(j) } }
            for j in seen.sorted() {
                let c = cosine(i, j)
                if c >= threshold { out.append((i, j, c)) }
            }
        }
        let sorted = KA.sorted(out) { a, b in
            var r = KU.cmpDouble(-a.2, -b.2)
            if r == 0 { r = KA.cmp(paths[a.0], paths[b.0]) }
            return r != 0 ? r : KA.cmp(paths[a.1], paths[b.1])
        }
        return sorted.map { (paths[$0.0], paths[$0.1], $0.2) }
    }
}
