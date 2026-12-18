import SwiftUI
import UIKit

private enum VTab: String, CaseIterable { case notes, tasks, tags, graph, cards, query }

struct VaultView: View {
    @EnvironmentObject var t: I18n
    @ObservedObject private var repo = VaultRepo.shared
    @State private var tab: VTab = Demo.shot == "vaultgraph" ? .graph : .notes
    @State private var query = ""
    @State private var open: String? = Demo.shot == "vaultnote" ? "Launch.md" : nil
    @State private var creating = false
    @State private var creatingBoard = false
    @State private var pendingTemplate: String? = nil
    @State private var newTitle = ""
    @State private var shareItem: ShareFile? = nil

    private var v: Vault { repo.vault }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text(t.t("v_vault")).tag(VTab.notes)
                Text(t.t("v_tasks")).tag(VTab.tasks)
                Text(t.t("v_tags")).tag(VTab.tags)
                Text(t.t("v_graph")).tag(VTab.graph)
                Text(t.t("v_cards")).tag(VTab.cards)
                Text(t.t("v_query")).tag(VTab.query)
            }
            .pickerStyle(.menu).padding(.horizontal)
            content
        }
        .navigationTitle(t.t("v_vault"))
        .navigationDestination(item: $open) { NoteView(path: $0) }
        .sheet(item: $shareItem) { ShareSheet(url: $0.url) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(t.t("v_daily")) { open = repo.daily() }
                    Button(t.t("v_new")) { pendingTemplate = nil; creating = true }
                    let templates = v.paths.filter { $0.hasPrefix("Templates/") }
                    if !templates.isEmpty {
                        Menu(t.t("v_new") + " ▸") {
                            ForEach(templates, id: \.self) { p in Button(Md.baseName(p)) { pendingTemplate = p; creating = true } }
                        }
                    }
                    Button(t.t("v_board")) { creatingBoard = true }
                    Button(t.t("v_create_missing")) { repo.createMissing() }
                    Button(t.t("v_export")) { shareItem = repo.vaultZip() }
                    Button(t.t("v_publish")) { shareItem = repo.siteZip() }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .alert(t.t("v_new"), isPresented: $creating) {
            TextField(t.t("v_title"), text: $newTitle)
            Button(t.t("cancel"), role: .cancel) { newTitle = "" }
            Button(t.t("start")) { create(board: false) }
        }
        .alert(t.t("v_board"), isPresented: $creatingBoard) {
            TextField(t.t("v_title"), text: $newTitle)
            Button(t.t("cancel"), role: .cancel) { newTitle = "" }
            Button(t.t("start")) { create(board: true) }
        }
    }

    private func create(board: Bool) {
        let clean = RX(#"[\\:*?"<>|#^\[\]]"#).replace(newTitle) { _ in " " }.trimmed
        newTitle = ""
        if clean.isEmpty { return }
        let p = clean.hasSuffix(".md") ? clean : clean + ".md"
        if repo.vault.text(p) == nil {
            var body = "# \(Md.baseName(p))\n\n"
            if board { body = Kanban.template }
            else if let tp = pendingTemplate { body = repo.vault.applyTemplate(repo.vault.text(tp) ?? "", title: Md.baseName(p), date: repo.today()) }
            repo.save(p, body)
        }
        pendingTemplate = nil
        open = p
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .notes:
            let hits = query.trimmed.isEmpty ? v.paths.map { VHit(path: $0, line: 0, snippet: "", score: 0) } : v.search(query)
            List {
                if hits.isEmpty { Text(t.t(v.size == 0 ? "v_empty" : "v_no_results")).foregroundStyle(.secondary) }
                ForEach(hits, id: \.path) { h in
                    Button { open = h.path } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Md.baseName(h.path)).font(.headline)
                            Text(h.snippet.isEmpty ? h.path : h.snippet).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }.buttonStyle(.plain)
                }
            }
            .searchable(text: $query, prompt: t.t("v_search"))
        case .tasks:
            let ts = v.tasks(open: true)
            List {
                if ts.isEmpty { Text(t.t("v_no_results")).foregroundStyle(.secondary) }
                ForEach(Array(ts.enumerated()), id: \.offset) { _, e in
                    Button { open = e.0 } label: {
                        VStack(alignment: .leading) {
                            Text("☐ " + e.1.text)
                            Text(Md.baseName(e.0) + (e.1.due.map { " · " + $0 } ?? "")).font(.caption).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                }
            }
        case .tags:
            let tc = v.tagCounts().sorted { $0.key < $1.key }
            List {
                ForEach(tc, id: \.key) { tag, n in
                    DisclosureGroup("#\(tag) (\(n))") {
                        ForEach(v.withTag(tag), id: \.self) { p in Button(Md.baseName(p)) { open = p } }
                    }
                }
            }
        case .graph:
            GraphCanvas(graph: v.graph(), center: nil) { open = $0 }.padding(8)
        case .cards:
            CardsView()
        case .query:
            QueryView { open = $0 }
        }
    }
}

struct GraphCanvas: View {
    let graph: VGraph
    let center: String?
    let onOpen: (String) -> Void

    private func pos(_ p: String, _ size: CGSize) -> CGPoint {
        if p == center { return CGPoint(x: size.width / 2, y: size.height / 2) }
        let others = graph.nodes.filter { $0 != center }
        let k = others.firstIndex(of: p) ?? 0
        let a = 2 * Double.pi * Double(k) / Double(max(others.count, 1))
        let r = min(size.width, size.height) * 0.38
        return CGPoint(x: size.width / 2 + CGFloat(cos(a) * r), y: size.height / 2 + CGFloat(sin(a) * r))
    }

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                for e in graph.edges {
                    var path = Path(); path.move(to: pos(e.from, size)); path.addLine(to: pos(e.to, size))
                    ctx.stroke(path, with: .color(.gray), lineWidth: 1)
                }
                for p in graph.nodes {
                    let c = pos(p, size), r: CGFloat = p == center ? 9 : 6
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(p == center ? .orange : .purple))
                    ctx.draw(Text(String(Md.baseName(p).prefix(18))).font(.caption2), at: CGPoint(x: c.x, y: c.y - 14))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { loc in
                let best = graph.nodes.min(by: { hypot(pos($0, geo.size).x - loc.x, pos($0, geo.size).y - loc.y) < hypot(pos($1, geo.size).x - loc.x, pos($1, geo.size).y - loc.y) })
                if let b = best, hypot(pos(b, geo.size).x - loc.x, pos(b, geo.size).y - loc.y) < 40 { onOpen(b) }
            }
        }
    }
}

struct CardsView: View {
    @EnvironmentObject var t: I18n
    @ObservedObject private var repo = VaultRepo.shared
    @State private var i = 0
    @State private var shown = false
    @State private var sched: [String: Sched] = [:]

    var body: some View {
        let v = repo.vault
        let cards = v.paths.flatMap { Cards.extract($0, v.text($0) ?? "") }
        if cards.isEmpty || i >= cards.count {
            Text(t.t(cards.isEmpty ? "v_no_cards" : "v_no_results")).foregroundStyle(.secondary).padding().frame(maxHeight: .infinity)
        } else {
            let c = cards[i]
            VStack(alignment: .leading, spacing: 12) {
                Text("\(i + 1)/\(cards.count) · \(Md.baseName(c.path))").font(.caption).foregroundStyle(.secondary)
                Text(c.front).font(.title3).padding().frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                if !shown { Button(t.t("v_show")) { shown = true }.buttonStyle(.borderedProminent) }
                else {
                    Text(c.back).padding().frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    HStack {
                        Button(t.t("v_again")) { grade(c, 1) }
                        Button(t.t("v_good")) { grade(c, 4) }
                        Button(t.t("v_easy")) { grade(c, 5) }
                    }.buttonStyle(.bordered)
                }
                Spacer()
            }.padding()
        }
    }

    private func grade(_ c: VCard, _ q: Int) {
        let key = c.path + "|" + c.front
        sched[key] = Cards.review(sched[key] ?? Sched(interval: 0, ease: 2.5, reps: 0), q)
        shown = false; i += 1
    }
}

struct QueryView: View {
    @EnvironmentObject var t: I18n
    @ObservedObject private var repo = VaultRepo.shared
    let onOpen: (String) -> Void
    @State private var q = "table file.name, status from #project sort file.name"
    @State private var result: QueryResult? = nil
    @State private var err: String? = nil

    var body: some View {
        List {
            TextField("", text: $q, axis: .vertical)
            Button(t.t("v_run")) {
                do { result = try VQuery.run(repo.vault, q); err = nil } catch let e as QueryError { result = nil; err = e.message } catch { result = nil; err = "\(error)" }
            }
            if let e = err { Text(e).foregroundStyle(.red) }
            if let r = result {
                if r.rows.isEmpty { Text(t.t("v_no_results")).foregroundStyle(.secondary) }
                Text(r.columns.joined(separator: "  |  ")).font(.caption.bold())
                ForEach(Array(r.rows.enumerated()), id: \.offset) { i, row in
                    Button(row.joined(separator: "  |  ")) { onOpen(r.paths[i]) }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct NoteView: View {
    let path: String
    @EnvironmentObject var t: I18n
    @ObservedObject private var repo = VaultRepo.shared
    @State private var text = ""
    @State private var cursor = 0
    @State private var mode = Demo.shot == "vaultnote" ? 1 : 0
    @State private var open: String? = nil
    @State private var renaming = false
    @State private var newName = ""
    @State private var deleting = false
    @Environment(\.dismiss) private var dismiss

    private var v: Vault { repo.vault }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $mode) {
                Text(t.t("v_edit")).tag(0); Text(t.t("v_preview")).tag(1)
                if Kanban.isBoard(text) { Text(t.t("v_board")).tag(4) }
                Text(t.t("v_links")).tag(2); Text(t.t("v_graph")).tag(3)
            }.pickerStyle(.segmented).padding(8)
            switch mode {
            case 0:
                VStack(spacing: 0) {
                    HStack {
                        Button("⇥") { edit { LineOps.indent($0, $1) } }
                        Button("⇤") { edit { LineOps.outdent($0, $1) } }
                        Button("↑") { edit { LineOps.move($0, $1, -1) } }
                        Button("↓") { edit { LineOps.move($0, $1, 1) } }
                        Button("☑") { edit { LineOps.cycleTodo($0, $1) } }
                        Spacer()
                    }.buttonStyle(.bordered).padding(.horizontal, 8)
                    CodeEditor(text: $text, cursor: $cursor).padding(.horizontal, 6)
                }
            case 4: BoardView(text: text) { nt in text = nt; repo.save(path, nt) }
            case 1: preview
            case 2: links
            default: GraphCanvas(graph: v.localGraph(path, depth: 2), center: path) { open = $0 }.padding(8)
            }
        }
        .navigationTitle(Md.baseName(path)).navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $open) { NoteView(path: $0) }
        .onAppear { text = v.text(path) ?? "" }
        .onChange(of: mode) { _ in repo.save(path, text) }
        .onDisappear { if repo.vault.text(path) != nil { repo.save(path, text) } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(t.t("v_rename")) { newName = path.removingSuffix(".md"); renaming = true }
                    Button(t.t("delete"), role: .destructive) { deleting = true }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .alert(t.t("v_rename"), isPresented: $renaming) {
            TextField("", text: $newName)
            Button(t.t("cancel"), role: .cancel) {}
            Button(t.t("ok")) {
                repo.save(path, text)
                let np = newName.trimmed.hasSuffix(".md") ? newName.trimmed : newName.trimmed + ".md"
                if np != path && repo.vault.text(np) == nil && !np.components(separatedBy: "/").contains("..") && !np.hasPrefix("/") {
                    repo.rename(path, np); open = nil; dismiss()
                }
            }
        }
        .alert(t.t("confirm_delete") + "\n" + Md.baseName(path), isPresented: $deleting) {
            Button(t.t("cancel"), role: .cancel) {}
            Button(t.t("delete"), role: .destructive) { repo.delete(path); dismiss() }
        }
    }

    private func edit(_ op: (String, Int) -> (String, Int)) {
        let (nt, nl) = op(text, LineOps.lineAt(text, cursor))
        text = nt
        let ls = nt.lines
        cursor = LineOps.offsetOf(nt, nl) + (nl < ls.count ? ls[nl].count : 0)
    }

    private var preview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(Md.body(text).lines.enumerated()), id: \.offset) { _, l in
                    if let h = RX(#"^(#{1,6})\s+(.*)$"#).full(l) { Text(h[2]).font(h[1].count == 1 ? .title2.bold() : .headline) }
                    else if let tk = RX(#"^\s*[-*+]\s+\[(.)\]\s+(.*)$"#).full(l) { Text((tk[1] == " " ? "☐ " : "☑ ") + tk[2]) }
                    else if !l.trimmed.isEmpty { Text(l.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "==", with: "")) }
                    ForEach(Array(Md.parse(l).links.enumerated()), id: \.offset) { _, lk in
                        if let tgt = v.resolve(lk.target, from: path) {
                            if lk.embed {
                                let b = v.embed(lk, from: path)
                                if !b.isEmpty { Text(b).font(.caption).padding(8).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8)) }
                            } else { Button("→ " + (lk.alias ?? Md.baseName(tgt))) { open = tgt } }
                        } else { Text("? " + lk.target).font(.caption).foregroundStyle(.red) }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }
    }

    private var links: some View {
        let back = Array(Set(v.backlinks(path).map { $0.from })).sorted()
        let out = Array(Set(v.outgoing(path).compactMap { v.resolve($0.target, from: path) })).sorted()
        let missing = Array(Set(v.outgoing(path).filter { v.resolve($0.target, from: path) == nil }.map { $0.target })).sorted()
        return List {
            Text(t.t("v_words", v.words(path))).font(.caption).foregroundStyle(.secondary)
            Button(t.t("v_canvas")) { repo.saveRaw(Md.baseName(path) + ".canvas", CanvasIo.write(CanvasIo.fromGraph(v.localGraph(path, depth: 2), center: path))) }
            section(t.t("v_backlinks"), back)
            section(t.t("v_outgoing"), out)
            section(t.t("v_unlinked"), v.unlinkedMentions(path))
            if !missing.isEmpty { Section(t.t("v_unresolved")) { Text(missing.joined(separator: ", ")) } }
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [String]) -> some View {
        if !items.isEmpty { Section(title) { ForEach(items, id: \.self) { p in Button(Md.baseName(p)) { open = p } } } }
    }
}

/// Editor de text cu acces la poziția cursorului (TextEditor din iOS 17 nu o expune).
struct CodeEditor: UIViewRepresentable {
    @Binding var text: String
    /// Poziția cursorului în caractere (nu în unități UTF-16).
    @Binding var cursor: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.delegate = context.coordinator
        v.font = UIFont.monospacedSystemFont(ofSize: 15, weight: .regular)
        v.backgroundColor = .clear
        v.text = text
        return v
    }

    func updateUIView(_ v: UITextView, context: Context) {
        context.coordinator.parent = self
        if v.text != text { v.text = text }
        let want = CodeEditor.utf16(text, cursor)
        if v.selectedRange.location != want || v.selectedRange.length != 0 { v.selectedRange = NSRange(location: want, length: 0) }
    }

    /// Poziție UTF-16 (UITextView) -> număr de caractere (Swift).
    static func chars(_ s: String, _ utf16: Int) -> Int {
        let ns = s as NSString
        return ns.substring(to: min(max(utf16, 0), ns.length)).count
    }

    /// Număr de caractere (Swift) -> poziție UTF-16 (UITextView).
    static func utf16(_ s: String, _ chars: Int) -> Int {
        String(s.prefix(max(chars, 0))).utf16.count
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: CodeEditor
        init(_ p: CodeEditor) { parent = p }
        func textViewDidChange(_ tv: UITextView) { parent.text = tv.text }
        func textViewDidChangeSelection(_ tv: UITextView) {
            let n = CodeEditor.chars(tv.text, tv.selectedRange.location)
            if parent.cursor != n { DispatchQueue.main.async { self.parent.cursor = n } }
        }
    }
}

/// Tablă Kanban: coloane `## Nume` cu carduri `- [ ] text`; mutarea unui card rescrie nota.
struct BoardView: View {
    @EnvironmentObject var t: I18n
    let text: String
    let onChange: (String) -> Void
    @State private var adding: [Int: String] = [:]

    var body: some View {
        let cols = Kanban.parse(text)
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(cols.enumerated()), id: \.offset) { ci, c in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(c.name) (\(c.cards.count))").font(.subheadline.bold())
                        ForEach(Array(c.cards.enumerated()), id: \.offset) { i, card in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card)
                                HStack {
                                    if ci > 0 { Button("←") { onChange(Kanban.rewrite(text, Kanban.move(cols, from: ci, card: i, to: ci - 1))) } }
                                    if ci < cols.count - 1 { Button("→") { onChange(Kanban.rewrite(text, Kanban.move(cols, from: ci, card: i, to: ci + 1))) } }
                                    Button("✕") { onChange(Kanban.rewrite(text, remove(cols, ci, i))) }
                                }.buttonStyle(.borderless)
                            }
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                        }
                        HStack {
                            TextField("+", text: Binding(get: { adding[ci] ?? "" }, set: { adding[ci] = $0 })).textFieldStyle(.roundedBorder)
                            Button(t.t("add")) {
                                let a = (adding[ci] ?? "").trimmed
                                if a.isEmpty { return }
                                adding[ci] = nil
                                onChange(Kanban.rewrite(text, cols.enumerated().map { (k, x) in k == ci ? Column(name: x.name, cards: x.cards + [a]) : x }))
                            }
                        }
                    }
                    .frame(width: 230).padding(10)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }.padding()
        }
    }

    private func remove(_ cols: [Column], _ ci: Int, _ i: Int) -> [Column] {
        cols.enumerated().map { (k, x) in
            var c = x
            if k == ci { c.cards.remove(at: i) }
            return c
        }
    }
}
