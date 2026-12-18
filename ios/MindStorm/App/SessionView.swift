import SwiftUI

struct SessionView: View {
    let id: String
    @EnvironmentObject var t: I18n
    @EnvironmentObject var repo: Repo
    @EnvironmentObject var rec: Recorder
    @State private var typed = ""
    @State private var editing: Note?
    @State private var editText = ""
    @State private var shareItem: ShareFile?
    @State private var sort = ["importance": "imp", "kind": "kind", "starred": "star", "speaker": "speaker"][Demo.shot ?? ""] ?? "time"
    @State private var showExport = Demo.shot == "export"
    @StateObject private var player = NotePlayer.shared

    private var s: Session? { repo.sessions.first { $0.id == id } }
    private var mine: Bool { rec.running && rec.sessionId == id }

    var body: some View {
        if let s = s {
            VStack(spacing: 0) {
                List {
                    if !s.participants.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(s.participants, id: \.id) { p in
                                    Button(p.name) { repo.speaker = repo.speaker == p.id ? nil : p.id }
                                        .buttonStyle(.bordered).tint(repo.speaker == p.id ? .accentColor : .gray)
                                }
                            }
                        }
                    }
                    if mine || rec.transcribing {
                        VStack(alignment: .leading) {
                            if rec.loading { Text(t.t("rec_loading")) }
                            else if rec.transcribing { ProgressView(t.t("transcribing"), value: Double(rec.progress), total: 100) }
                            else { Text(fmtDur(rec.elapsedMs)).monospacedDigit() }
                            if !rec.partial.isEmpty { Text(rec.partial).foregroundStyle(.secondary).italic() }
                        }
                    }
                    if let k = rec.error { Text(t.t(k)).foregroundStyle(.red) }
                    if !s.refineQueue.isEmpty && !rec.transcribing {
                        Button(t.t("transcribe_now")) { DispatchQueue.global().async { Transcriber.refineSession(id) } }
                    }
                    Picker("", selection: $sort) {
                        Text(t.t("view_time")).tag("time"); Text(t.t("view_importance")).tag("imp")
                        Text(t.t("view_kind")).tag("kind"); Text(t.t("view_speaker")).tag("speaker"); Text(t.t("view_starred")).tag("star")
                    }.pickerStyle(.segmented)
                    ForEach(sorted(s)) { n in row(s, n) }
                }
                .listStyle(.plain)
                HStack {
                    TextField(t.t("typed_hint"), text: $typed).textFieldStyle(.roundedBorder).onSubmit(add)
                    Button(action: add) { Image(systemName: "paperplane.fill") }.disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button {
                        if mine { rec.stop() } else { rec.start(id) }
                    } label: {
                        Image(systemName: mine ? "stop.circle.fill" : "mic.circle.fill").font(.system(size: 34)).foregroundStyle(mine ? .red : .accentColor)
                    }.accessibilityLabel(mine ? t.t("rec_stop") : t.t("rec_start")).disabled(rec.running && !mine)
                }.padding()
            }
            .navigationTitle(s.title)
            .onDisappear { player.stop() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showExport = true } label: { Image(systemName: "square.and.arrow.up") }.accessibilityLabel(t.t("export"))
                }
            }
            .confirmationDialog(t.t("export"), isPresented: $showExport, titleVisibility: .visible) {
                Button(t.t("v_from_session")) { VaultRepo.shared.fromSession(s) }
                Button(t.t("exp_md")) { export(s, "md") }
                Button(t.t("exp_txt")) { export(s, "txt") }
                Button(t.t("exp_html")) { export(s, "html") }
                Button(t.t("exp_zip")) { export(s, "zip") }
                Button(t.t("cancel"), role: .cancel) {}
            }
            .sheet(item: $shareItem) { ShareSheet(url: $0.url) }
            .alert(t.t("edit"), isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
                TextField("", text: $editText)
                Button(t.t("save")) {
                    if let n = editing { repo.updateNote(id, n.id) { $0.text = editText; $0.source = "edited" } }
                    editing = nil
                }
                Button(t.t("cancel"), role: .cancel) { editing = nil }
            }
        } else {
            Text("—")
        }
    }

    private func add() { repo.addTyped(id, typed); typed = "" }

    private func sorted(_ s: Session) -> [Note] {
        switch sort {
        case "imp": return s.notes.sorted { ($0.importance.rank, $0.atMs) < ($1.importance.rank, $1.atMs) }
        case "kind": return s.notes.sorted { ($0.kind.ordinal, $0.atMs) < ($1.kind.ordinal, $1.atMs) }
        case "speaker": return s.notes.sorted { (s.speakerName($0.speakerId) ?? "", $0.atMs) < (s.speakerName($1.speakerId) ?? "", $1.atMs) }
        case "star": return s.notes.filter { $0.starred }
        default: return s.notes.sorted { $0.atMs < $1.atMs }
        }
    }

    @ViewBuilder private func row(_ s: Session, _ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Circle().fill(n.importance.color).frame(width: 10, height: 10)
                Text(fmtDur(n.atMs)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                if let sp = s.speakerName(n.speakerId) { Text(sp).font(.caption.bold()) }
                if n.kind != .note { Text(n.kind.label(t)).font(.caption).padding(.horizontal, 6).background(.quaternary, in: Capsule()) }
                Spacer()
                if let sp = NotePlayer.spot(s, n.atMs) {
                    Button { player.toggle(n.id, sp) } label: { Image(systemName: player.playing == n.id ? "stop.circle" : "play.circle") }
                        .buttonStyle(.borderless)
                    Button(player.speedLabel) { player.cycleSpeed() }.font(.caption).buttonStyle(.borderless)
                }
                Image(systemName: n.starred ? "star.fill" : "star").foregroundStyle(.yellow)
                    .onTapGesture { repo.updateNote(id, n.id) { $0.starred.toggle() } }
            }
            Text(n.text)
        }
        .contextMenu {
            Button(t.t("edit")) { editText = n.text; editing = n }
            Menu(t.t("view_importance")) {
                ForEach(Importance.allCases, id: \.self) { i in Button(i.label(t)) { repo.updateNote(id, n.id) { $0.importance = i } } }
            }
            Menu(t.t("view_kind")) {
                ForEach(Kind.allCases, id: \.self) { k in Button(k.label(t)) { repo.updateNote(id, n.id) { $0.kind = k } } }
            }
            Button(t.t("delete"), role: .destructive) { repo.deleteNote(id, n.id) }
        }
    }

    private func export(_ s: Session, _ fmt: String) {
        let l = t.reportLabels()
        let base = Util.slug(s.title)
        let tmp = FileManager.default.temporaryDirectory
        var data = Data()
        var name = base + "." + fmt
        switch fmt {
        case "md": data = Data(Report.markdown(s, l).utf8)
        case "txt": data = Data(Report.text(s, l).utf8)
        case "html": data = Data(Report.html(s, l, rtl: t.rtl).utf8)
        default:
            let b = CartaBundle.build(s, l, libraryPath: Prefs.shared.cartaPath)
            data = CartaBundle.zip(b)
            name = b.folder + ".zip"
        }
        let u = tmp.appendingPathComponent(name)
        try? data.write(to: u, options: .atomic)
        shareItem = ShareFile(url: u)
    }
}

struct ShareFile: Identifiable { let url: URL; var id: String { url.path } }

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
