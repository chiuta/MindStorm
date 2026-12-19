import Foundation

// Portul Swift al Analysis.kt, partea 1: graful de legături. Aceleași reguli ca în Kotlin; mulțimile sortate (`sortedSetOf`) sunt aici
// tablouri sortate, iar toate sortările sunt stabile și compară numele pe unități UTF-16 (KA.cmp).

/// Analiza grafului de legături: grade, componente, PageRank, centralitate, comunități, drumuri și sugestii de legături.
final class GraphX {
    let v: Vault
    let nodes: [String]
    let n: Int
    private let idx: [String: Int]
    /// Legăturile care pleacă din fiecare notă și cele care sosesc în ea (sortate).
    let out: [[Int]]
    let inn: [[Int]]
    /// Vecinii fără sens, sortați.
    let adj: [[Int]]
    let edges: Int

    init(_ v: Vault) {
        let nodes = v.paths
        let n = nodes.count
        var idx: [String: Int] = [:]
        for (i, p) in nodes.enumerated() { idx[p] = i }
        var o = [Set<Int>](repeating: [], count: n)
        var ii = [Set<Int>](repeating: [], count: n)
        var m = 0
        for e in v.graph().edges {
            guard let a = idx[e.from], let b = idx[e.to], a != b else { continue }
            if o[a].insert(b).inserted { m += 1 }
            ii[b].insert(a)
        }
        self.v = v
        self.nodes = nodes
        self.n = n
        self.idx = idx
        self.edges = m
        self.out = o.map { $0.sorted() }
        self.inn = ii.map { $0.sorted() }
        self.adj = (0..<n).map { Array(o[$0].union(ii[$0])).sorted() }
    }

    func index(_ path: String) -> Int? { idx[path] }

    /// Distanța (în legături, fără sens) de la `src` la fiecare notă; -1 = de neatins; oprit la `maxDepth`.
    func bfs(_ src: Int, _ maxDepth: Int = 2147483647) -> [Int] {
        var d = [Int](repeating: -1, count: n)
        d[src] = 0
        var q = [src]
        var h = 0
        while h < q.count {
            let x = q[h]; h += 1
            if d[x] >= maxDepth { continue }
            for y in adj[x] where d[y] < 0 { d[y] = d[x] + 1; q.append(y) }
        }
        return d
    }

    /// Cel mai scurt drum între două note, sau nil.
    func path(_ a: Int, _ b: Int) -> [Int]? {
        if a == b { return [a] }
        var prev = [Int](repeating: -1, count: n)
        var seen = [Bool](repeating: false, count: n)
        seen[a] = true
        var q = [a]
        var h = 0
        while h < q.count {
            let x = q[h]; h += 1
            for y in adj[x] where !seen[y] {
                seen[y] = true
                prev[y] = x
                if y == b {
                    var r: [Int] = []
                    var k = b
                    while k >= 0 { r.append(k); k = prev[k] }
                    return Array(r.reversed())
                }
                q.append(y)
            }
        }
        return nil
    }

    /// Componentele conexe, cele mai mari întâi.
    func components() -> [[Int]] {
        var comp = [Int](repeating: -1, count: n)
        var res: [[Int]] = []
        for s in 0..<n where comp[s] < 0 {
            var members: [Int] = []
            var q = [s]
            var h = 0
            comp[s] = res.count
            while h < q.count {
                let x = q[h]; h += 1
                members.append(x)
                for y in adj[x] where comp[y] < 0 { comp[y] = res.count; q.append(y) }
            }
            res.append(members.sorted())
        }
        return KA.sorted(res) { x, y in x.count != y.count ? KA.ci(y.count, x.count) : KA.ci(x[0], y[0]) }
    }

    func pageRank(_ iter: Int = 40, _ d: Double = 0.85) -> [Double] {
        if n == 0 { return [] }
        var r = [Double](repeating: 1.0 / Double(n), count: n)
        for _ in 0..<max(iter, 0) {
            var nx = [Double](repeating: (1 - d) / Double(n), count: n)
            var dangling = 0.0
            for i in 0..<n {
                if out[i].isEmpty { dangling += r[i] }
                else {
                    let share = d * r[i] / Double(out[i].count)
                    for j in out[i] { nx[j] += share }
                }
            }
            let add = d * dangling / Double(n)
            for i in 0..<n { nx[i] += add }
            r = nx
        }
        return r
    }

    /// Centralitatea de intermediere (Brandes, fără sens); peste `maxSources` note pornește doar din unele, uniform.
    func betweenness(_ maxSources: Int = 300) -> [Double] {
        var bc = [Double](repeating: 0, count: n)
        if n < 3 { return bc }
        let step = max(1, (n + maxSources - 1) / maxSources)
        var used = 0
        var s = 0
        while s < n {
            used += 1
            var stack: [Int] = []
            var pred = [[Int]](repeating: [], count: n)
            var sigma = [Double](repeating: 0, count: n)
            sigma[s] = 1.0
            var dist = [Int](repeating: -1, count: n)
            dist[s] = 0
            var q = [s]
            var h = 0
            while h < q.count {
                let x = q[h]; h += 1
                stack.append(x)
                for y in adj[x] {
                    if dist[y] < 0 { dist[y] = dist[x] + 1; q.append(y) }
                    if dist[y] == dist[x] + 1 { sigma[y] += sigma[x]; pred[y].append(x) }
                }
            }
            var delta = [Double](repeating: 0, count: n)
            for i in stride(from: stack.count - 1, through: 0, by: -1) {
                let w = stack[i]
                for p in pred[w] { delta[p] += sigma[p] / sigma[w] * (1 + delta[w]) }
                if w != s { bc[w] += delta[w] }
            }
            s += step
        }
        let scale = Double(n) / Double(used) / 2.0
        for i in 0..<n { bc[i] *= scale }
        return bc
    }

    /// Comunități prin propagarea etichetelor (determinist: noduri în ordine, la egalitate câștigă eticheta mai mică).
    func communities() -> [Int] {
        var label = Array(0..<n)
        for _ in 0..<20 {
            var changed = false
            for i in 0..<n {
                if adj[i].isEmpty { continue }
                var cnt: [Int: Int] = [:]
                for j in adj[i] { cnt[label[j], default: 0] += 1 }
                var best = label[i]
                var bestCount = -1
                for k in cnt.keys.sorted() {
                    let c = cnt[k] ?? 0
                    if c > bestCount { best = k; bestCount = c }
                }
                if best != label[i] { label[i] = best; changed = true }
            }
            if !changed { break }
        }
        return label
    }

    struct Sug { let to: Int; let jaccard: Double; let aa: Double; let common: Int }

    /// Note de legat cu `i`: au vecini comuni, dar nu sunt încă legate (Adamic–Adar, apoi Jaccard). Limită negativă: ca `take` din Kotlin.
    func suggest(_ i: Int, _ limit: Int) throws -> [Sug] {
        let ni = Set(adj[i])
        var cand = Set<Int>()
        for z in adj[i] { for y in adj[z] where y != i && !ni.contains(y) { cand.insert(y) } }
        var res: [Sug] = []
        for y in cand.sorted() {
            let ny = Set(adj[y])
            let common = adj[i].filter { ny.contains($0) }
            let union = ni.count + ny.count - common.count
            var aa = 0.0
            for z in common {
                let d = adj[z].count
                if d > 1 { aa += 1.0 / log(Double(d)) }
            }
            res.append(Sug(to: y, jaccard: union == 0 ? 0.0 : Double(common.count) / Double(union), aa: aa, common: common.count))
        }
        let sorted = KA.sorted(res) { a, b in
            var c = KU.cmpDouble(-a.aa, -b.aa)
            if c == 0 { c = KU.cmpDouble(-a.jaccard, -b.jaccard) }
            return c != 0 ? c : KA.cmp(nodes[a.to], nodes[b.to])
        }
        return try KA.take(sorted, limit)
    }
}
