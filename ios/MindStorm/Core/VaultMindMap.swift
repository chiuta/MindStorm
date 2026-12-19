import Foundation

// Portul Swift al MindMap/MNode din CmdNav.kt: harta minții dintr-o notă (titlurile și elementele de listă devin ramuri).

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

/// Un nod al hărții minții.
final class MNode {
    let text: String
    var children: [MNode]

    init(_ text: String, _ children: [MNode] = []) {
        self.text = text
        self.children = children
    }
}

/// Harta minții dintr-o notă: titlurile și elementele de listă devin ramuri.
enum MindMap {
    private static let head = jrx(#"^(#{1,6})\s+(.*?)\s*#*\s*$"#)
    private static let item = jrx(#"^(\s*)(?:[-*+]|\d+[.)])\s+(.*)$"#)
    private static let link = jrx(#"\[\[([^\]|]*)(?:\|([^\]]*))?\]\]"#)
    private static let blockId = jrx(#"\s\^[A-Za-z0-9\-]+\s*$"#)

    private static func clean(_ s: String) -> String {
        let a = link.replace(s) { (m: TaskKit.Hit) -> String in
            m.g[2].isEmpty ? m.g[1].afterLast("/") : m.g[2]
        }
        let b = blockId.replace(a, with: "")
        return TaskKit.trim(KU.lit(KU.lit(b, "**", ""), "==", ""))
    }

    static func tree(_ text: String, _ title: String) -> MNode {
        let root = MNode(title)
        var stack: [(Int, MNode)] = [(0, root)]
        var fence = false
        let fm = Md.frontmatter(text).1
        for (n, raw) in TaskKit.nl(text).enumerated() {
            if n < fm { continue }
            let t = TaskKit.trimStart(raw)
            if TaskKit.starts(t, "```") || TaskKit.starts(t, "~~~") {
                fence = !fence
                continue
            }
            if fence { continue }
            var lvl = 0
            var txt = ""
            if let h = head.find(raw) {
                lvl = TaskKit.len(h.g[1])
                txt = clean(h.g[2])
            } else if let li = item.find(raw) {
                lvl = 7 + TaskKit.len(KU.lit(li.g[1], "\t", "    "))
                txt = clean(li.g[2])
            } else {
                continue
            }
            if txt.isEmpty { continue }
            if lvl == 1 && TaskKit.eq(txt, title) && root.children.isEmpty { continue }
            while stack.count > 1 && stack[stack.count - 1].0 >= lvl { stack.removeLast() }
            let node = MNode(txt)
            stack[stack.count - 1].1.children.append(node)
            stack.append((lvl, node))
        }
        return root
    }

    static func render(_ root: MNode) -> String {
        var sb = root.text
        func go(_ n: MNode, _ prefix: String) {
            for (i, c) in n.children.enumerated() {
                let last = i == n.children.count - 1
                sb += "\n" + prefix + (last ? "└─ " : "├─ ") + c.text
                go(c, prefix + (last ? "   " : "│  "))
            }
        }
        go(root, "")
        return sb
    }

    /// Canvas (JSON Canvas): rădăcina în stânga, câte o coloană pe nivel, frunzele pe rânduri.
    static func canvas(_ root: MNode) -> VCanvas {
        var nodes: [CNode] = []
        var edges: [CEdge] = []
        var row = 0
        var id = 0
        func go(_ n: MNode, _ depth: Int) -> (String, Double) {
            let me = "n" + String(id)
            id += 1
            var kids: [(String, Double)] = []
            for ch in n.children { kids.append(go(ch, depth + 1)) }
            var y = 0.0
            if kids.isEmpty {
                y = Double(row)
                row += 1
            } else {
                y = (kids[0].1 + kids[kids.count - 1].1) / 2
            }
            nodes.append(CNode(id: me, type: "text", x: depth * 320, y: Int(y * 90), w: 260, h: 60, text: n.text))
            for k in kids { edges.append(CEdge(id: "e" + k.0, from: me, to: k.0)) }
            return (me, y)
        }
        _ = go(root, 0)
        let sorted: [CNode] = OT.sorted(nodes) { (a: CNode, b: CNode) -> Bool in
            (TaskKit.toIntOrNull(a.id.removingPrefix("n")) ?? 0) < (TaskKit.toIntOrNull(b.id.removingPrefix("n")) ?? 0)
        }
        return VCanvas(nodes: sorted, edges: edges)
    }
}
