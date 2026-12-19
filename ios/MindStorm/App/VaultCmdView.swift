import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Lipiciul dintre comenzile din nucleu (Commands) și ecran: texte traduse, clipboard, aplicarea rezultatelor.
enum VaultCmds {
    /// Texte care încep cu „@” sunt chei de traducere: `@cheie|arg1|@arg2` (argumentele cu „@” se traduc și ele).
    static func tr(_ t: I18n, _ s: String) -> String {
        guard s.hasPrefix("@") else { return s }
        let parts: [String] = String(s.dropFirst()).components(separatedBy: "|")
        if parts.count == 1 { return t.t(parts[0]) }
        var args: [Any] = []
        for a in parts.dropFirst() { args.append(a.hasPrefix("@") ? t.t(String(a.dropFirst())) : a) }
        return t.t(parts[0], list: args)
    }

    /// Eticheta unei alegeri dintr-o listă: tradusă dacă există cheia `ch_<valoare>`, altfel valoarea însăși.
    static func choice(_ t: I18n, _ ch: String) -> String {
        if ch.isEmpty { return "–" }
        let k = "ch_" + ch
        let v = t.t(k)
        return v == k ? ch : v
    }

    static func clip() -> String { UIPasteboard.general.string ?? "" }

    /// Comenzile care citesc un fișier ales de utilizator (importuri, BibTeX): textul lui ajunge în `Ctx.clip`.
    static func takesFile(_ id: String) -> Bool { id.hasPrefix("import_") || id == "bib_import" }
    static func copy(_ s: String) { UIPasteboard.general.string = s }

    /// Pune octeții într-un fișier temporar pentru foaia de partajare.
    static func shareFile(_ name: String, _ bytes: Data) -> ShareFile {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? bytes.write(to: u, options: .atomic)
        return ShareFile(url: u)
    }
}

/// Un raport așteptând să fie afișat (Identifiable ca să poată fi destinație de navigare).
struct ReportBox: Identifiable, Hashable {
    let id = UUID()
    var report: VReport
    static func == (a: ReportBox, b: ReportBox) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Un mesaj scurt de afișat (rezultat de tip Msg/Fail sau mesaj de la Put).
struct ToastMsg: Identifiable { let id = UUID(); let text: String }

/// Paleta de comenzi: căutare în nume, apoi (dacă e nevoie) parametri; rezultatul ajunge la `onOut`.
struct PaletteView: View {
    @EnvironmentObject var t: I18n
    @ObservedObject private var repo = VaultRepo.shared
    let hasNote: Bool
    let ctx: () -> Ctx
    let close: () -> Void
    let onOut: (Out) -> Void
    @State private var q = ""
    @State private var picked: String? = nil

    private var shown: [Cmd] {
        let all = Commands.available(repo.options, hasNote: hasNote)
        if q.trimmed.isEmpty { return all }
        return all.filter { t.t("c_" + $0.id).localizedCaseInsensitiveContains(q) || $0.id.contains(q.lowercased()) }
    }

    var body: some View {
        NavigationStack {
            List {
                if shown.isEmpty { Text(t.t("v_no_results")).foregroundStyle(.secondary) }
                ForEach(shown, id: \.id) { c in
                    Button(t.t("c_" + c.id)) { choose(c) }
                }
            }
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: t.t("p_find"))
            .navigationTitle(t.t("v_commands")).navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $picked) { id in
                if let c = Commands.find(id) { ParamsForm(cmd: c, ctx: ctx(), takesFile: VaultCmds.takesFile(c.id)) { args, file in run(c, args, file) } }
            }
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(t.t("cancel")) { close() } } }
        }
    }

    private func choose(_ c: Cmd) {
        if c.params(ctx()).isEmpty && !VaultCmds.takesFile(c.id) { run(c, [:], nil) } else { picked = c.id }
    }

    private func run(_ c: Cmd, _ args: [String: String], _ file: String?) {
        var cx = ctx()
        if let f = file { cx.clip = f }
        let out = Commands.run(c.id, cx, args)
        close()
        onOut(out)
    }
}

private struct ParamsForm: View {
    @EnvironmentObject var t: I18n
    let cmd: Cmd
    let ctx: Ctx
    let takesFile: Bool
    let onRun: ([String: String], String?) -> Void
    @State private var vals: [String: String] = [:]
    @State private var fileText: String? = nil
    @State private var fileName = ""
    @State private var picking = false

    var body: some View {
        let ps = cmd.params(ctx)
        Form {
            ForEach(ps, id: \.key) { p in
                if p.choices.isEmpty {
                    if p.key == "password" {
                        SecureField(t.t("p_" + p.key), text: bind(p.key, p.def))
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    } else {
                        TextField(t.t("p_" + p.key), text: bind(p.key, p.def))
                    }
                } else {
                    Picker(t.t("p_" + p.key), selection: bind(p.key, p.def)) {
                        ForEach(p.choices, id: \.self) { ch in Text(VaultCmds.choice(t, ch)).tag(ch) }
                    }
                }
            }
            if takesFile {
                Button(t.t("v_choose_file")) { picking = true }
                if !fileName.isEmpty { Text(t.t("v_file_chosen", fileName)).foregroundStyle(.secondary) }
            }
            Button(t.t("v_run")) {
                var a: [String: String] = [:]
                for p in ps { a[p.key] = vals[p.key] ?? p.def }
                onRun(a, fileText)
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item]) { res in
            guard case .success(let url) = res else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: url) {
                fileText = String(data: d, encoding: .utf8) ?? String(decoding: d, as: UTF8.self)
                fileName = url.lastPathComponent
            }
        }
        .navigationTitle(t.t("c_" + cmd.id)).navigationBarTitleDisplayMode(.inline)
    }

    private func bind(_ k: String, _ def: String) -> Binding<String> {
        Binding(get: { vals[k] ?? def }, set: { vals[k] = $0 })
    }
}

/// Ecranul de opțiuni: fiecare funcție a modului Vault are un comutator.
struct OptionsView: View {
    @EnvironmentObject var t: I18n
    @ObservedObject private var repo = VaultRepo.shared

    var body: some View {
        List {
            ForEach(Opts.groups, id: \.self) { g in
                let os = Opts.all.filter { $0.group == g }
                if !os.isEmpty {
                    Section(t.t("og_" + g)) {
                        ForEach(os, id: \.id) { o in
                            Toggle(t.t("o_" + o.id), isOn: Binding(get: { repo.options.on(o.id) }, set: { repo.setOption(o.id, $0) }))
                        }
                    }
                }
            }
        }
        .navigationTitle(t.t("v_options")).navigationBarTitleDisplayMode(.inline)
    }
}

/// Raportul generic: titluri, liste, tabele, table de carduri, calendar lunar, text fix, diferențe.
struct ReportView: View {
    @EnvironmentObject var t: I18n
    @ObservedObject var pres: OutPresenter
    let onOpen: (String) -> Void
    let onAct: (Act) -> Void

    var body: some View {
        let report: VReport = pres.report?.report ?? VReport(title: "", blocks: [])
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(report.blocks.enumerated()), id: \.offset) { _, b in
                    block(b)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle(VaultCmds.tr(t, report.title)).navigationBarTitleDisplayMode(.inline)
    }

    /// Tabelele, tablele, diferențele și blocurile monospațiate sunt date: aceeași așezare (stânga→dreapta) și în limbile scrise de la dreapta la stânga.
    private func hscroll<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ScrollView(.horizontal) { content() }.environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private func block(_ b: RB) -> some View {
        switch b {
        case .h(let s):
            Text(VaultCmds.tr(t, s)).font(.headline).padding(.top, 6)
        case .l(let items):
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in itemRow(it) }
        case .t(let cols, let rows, let paths):
            tableView(cols, rows, paths)
        case .board(let cols):
            boardView(cols)
        case .grid(let head, let cells):
            gridView(head, cells)
        case .mono(let s):
            hscroll { Text(s).font(.system(.footnote, design: .monospaced)) }
        case .diff(let lines):
            diffView(lines)
        }
    }

    private func itemRow(_ it: RItem) -> some View {
        let tappable = it.act != nil || it.path != nil
        return HStack(alignment: .top) {
            Button {
                if let a = it.act { onAct(a) } else if let p = it.path { onOpen(p) }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(VaultCmds.tr(t, it.text)).foregroundStyle(tappable ? Color.accentColor : Color.primary)
                    if !it.sub.trimmed.isEmpty { Text(VaultCmds.tr(t, it.sub)).font(.caption).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain).disabled(!tappable)
            if it.act != nil, let p = it.path {
                Button("↗") { onOpen(p) }.buttonStyle(.borderless)
            }
        }
    }

    private func tableView(_ cols: [String], _ rows: [[String]], _ paths: [String?]) -> some View {
        hscroll {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    ForEach(Array(cols.enumerated()), id: \.offset) { _, c in
                        Text(VaultCmds.tr(t, c)).font(.caption.bold()).frame(width: 130, alignment: .leading)
                    }
                }
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    let path: String? = i < paths.count ? paths[i] : nil
                    Button { if let p = path { onOpen(p) } } label: {
                        HStack(spacing: 8) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, c in
                                Text(c).lineLimit(2).frame(width: 130, alignment: .leading)
                            }
                        }
                    }
                    .buttonStyle(.plain).disabled(path == nil)
                }
            }
        }
    }

    private func boardView(_ cols: [(String, [RItem])]) -> some View {
        hscroll {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(cols.enumerated()), id: \.offset) { _, col in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(VaultCmds.tr(t, col.0) + " (\(col.1.count))").font(.subheadline.bold())
                        ForEach(Array(col.1.enumerated()), id: \.offset) { _, it in itemRow(it) }
                    }
                    .padding(10).frame(width: 210, alignment: .topLeading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private func gridView(_ head: [String], _ cells: [RCell]) -> some View {
        let weeks: [[RCell]] = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        return VStack(spacing: 2) {
            HStack(spacing: 2) {
                ForEach(Array(head.enumerated()), id: \.offset) { _, h in
                    Text(VaultCmds.tr(t, h)).font(.caption2).frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, w in
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { i in
                        if i < w.count { cell(w[i]) } else { Color.clear.frame(maxWidth: .infinity, minHeight: 36) }
                    }
                }
            }
        }
    }

    private func cell(_ c: RCell) -> some View {
        Button { if let p = c.path { onOpen(p) } else if let a = c.act { onAct(a) } } label: {
            VStack(spacing: 1) {
                Text(c.label).foregroundStyle(c.path != nil ? Color.accentColor : Color.primary)
                if c.count > 0 { Text(String(repeating: "•", count: min(c.count, 3))).font(.caption2).foregroundStyle(.orange) }
            }
            .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.plain).disabled(c.path == nil && c.act == nil)
    }

    private func diffView(_ lines: [(Character, String)]) -> some View {
        hscroll {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text(String(l.0) + " " + l.1)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(l.0 == "+" ? Color.green : (l.0 == "-" ? Color.red : Color.primary))
                }
            }
        }
    }
}

/// Aplică rezultatele comenzilor și ține ce trebuie arătat (mesaj scurt, raport, foaie de partajare).
final class OutPresenter: ObservableObject {
    @Published var toast: ToastMsg? = nil
    @Published var report: ReportBox? = nil
    @Published var shareItem: ShareFile? = nil

    /// Amână puțin o acțiune, ca să nu se suprapună cu închiderea unei foi.
    func later(_ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: f) }

    /// Arată un raport: dacă unul e deja afișat, doar îi schimbă conținutul (refacere după o bifare).
    func show(_ r: VReport) {
        if report != nil { report?.report = r } else { later { self.report = ReportBox(report: r) } }
    }

    func apply(_ out: Out, depth: Int = 0, onEdit: (String, Int, Int) -> Void, onOpen: @escaping (String) -> Void, onPut: (([(String, String)]) -> Void)? = nil) {
        switch out {
        case .edit(let text, let s, let e):
            onEdit(text, s, e)
        case .put(let write, let delete, let rename, let open, let msg, let then):
            VaultRepo.shared.applyPut(renames: rename, writes: write, deletes: delete)
            onPut?(write)
            if let m = msg { toast = ToastMsg(text: m) }
            if let o = open { onOpen(o) }
            if let th = then, depth < 3 {
                let next = Commands.run(th.cmd, VaultRepo.shared.ctx(path: nil, text: "", s: 0, e: 0), th.args)
                apply(next, depth: depth + 1, onEdit: onEdit, onOpen: onOpen, onPut: onPut)
            }
        case .show(let r):
            show(r)
        case .msg(let m):
            toast = ToastMsg(text: m)
        case .share(let name, let bytes, _):
            later { self.shareItem = VaultCmds.shareFile(name, bytes) }
        case .clip(let text, let m):
            VaultCmds.copy(text)
            toast = ToastMsg(text: m ?? "@m_copied")
        case .fail(let m):
            toast = ToastMsg(text: m)
        }
    }
}

/// Mesaj scurt în josul ecranului, care dispare singur.
struct ToastModifier: ViewModifier {
    @EnvironmentObject var t: I18n
    @Binding var msg: ToastMsg?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let m = msg {
                    Text(VaultCmds.tr(t, m.text))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(.thinMaterial, in: Capsule())
                        .padding(.bottom, 24)
                        .transition(.opacity)
                        .task(id: m.id) {
                            try? await Task.sleep(nanoseconds: 2_200_000_000)
                            if msg?.id == m.id { msg = nil }
                        }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: msg?.id)
    }
}

extension View {
    func toast(_ m: Binding<ToastMsg?>) -> some View { modifier(ToastModifier(msg: m)) }
}
