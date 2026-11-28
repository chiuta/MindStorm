import Foundation

/// Ședințele pe disc (un JSON pe ședință, scriere atomică) și logica notelor: comenzi vocale, auto-etichetă, fuziune.
final class Repo: ObservableObject {
    static let shared = Repo()
    @Published private(set) var sessions: [Session] = []
    @Published var speaker: String?
    private let root: URL
    private let lock = NSRecursiveLock()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("MindStorm/sessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var list: [Session] = []
        for u in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            if let d = try? Data(contentsOf: u.appendingPathComponent("session.json")), let s = SessionJson.fromJson(d) { list.append(s) }
        }
        store = list.sorted { $0.createdAt > $1.createdAt }
        sessions = store
        purgeOrphanAudio()
        purgeOldAudio()
    }

    func dir(_ id: String) -> URL {
        let u = root.appendingPathComponent(id, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    private var store: [Session] = []

    private func publish(_ snap: [Session]) {
        if Thread.isMainThread { sessions = snap } else { DispatchQueue.main.async { self.sessions = snap } }
    }

    func load(_ id: String) -> Session? { lock.lock(); defer { lock.unlock() }; return store.first { $0.id == id } }

    /// Modifică o ședință (în memorie și pe disc). Sigur de apelat de pe orice fir.
    func update(_ id: String, _ f: (inout Session) -> Void) {
        lock.lock()
        guard let i = store.firstIndex(where: { $0.id == id }) else { lock.unlock(); return }
        var s = store[i]
        f(&s)
        store[i] = s
        try? SessionJson.toJson(s).write(to: dir(id).appendingPathComponent("session.json"), options: .atomic)
        let snap = store
        lock.unlock()
        publish(snap)
    }

    @discardableResult
    func create(title: String, place: String, names: [String], lang: String, consent: Bool) -> Session {
        let t = title.trimmingCharacters(in: .whitespaces)
        let s = Session(
            id: Util.newId(), title: t.isEmpty ? "—" : t, place: place.trimmingCharacters(in: .whitespaces),
            createdAt: Util.nowMs(), lang: lang, participants: names.map { Participant(id: Util.newId(), name: $0) }, consent: consent,
        )
        try? SessionJson.toJson(s).write(to: dir(s.id).appendingPathComponent("session.json"), options: .atomic)
        lock.lock(); store.insert(s, at: 0); let snap = store; lock.unlock()
        publish(snap)
        return s
    }

    func delete(_ id: String) {
        try? FileManager.default.removeItem(at: root.appendingPathComponent(id))
        lock.lock(); store.removeAll { $0.id == id }; let snap = store; lock.unlock()
        publish(snap)
    }

    func updateNote(_ sessionId: String, _ noteId: String, _ f: @escaping (inout Note) -> Void) {
        update(sessionId) { s in
            if let i = s.notes.firstIndex(where: { $0.id == noteId }) { f(&s.notes[i]) }
        }
    }

    func deleteNote(_ sessionId: String, _ noteId: String) { update(sessionId) { $0.notes.removeAll { $0.id == noteId } } }

    func addTyped(_ sessionId: String, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return }
        let sp = speaker
        update(sessionId) { s in
            let who = sp.flatMap { id in s.participants.contains { $0.id == id } ? id : nil }
            s.notes.append(Note(id: Util.newId(), atMs: s.recordedMs, text: t, speakerId: who, createdAt: Util.nowMs(), source: "typed"))
        }
    }

    // ---- notele vorbite

    private struct Mark { var session: String; var noteId: String; var oldImp: Importance; var oldKind: Kind; var imp: Importance?; var kind: Kind?; var at: Int64 }
    private var mark: Mark?

    func onUtterance(_ sessionId: String, _ raw: String, atMs: Int64, useSpeaker: Bool = true) {
        guard let s = load(sessionId) else { return }
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return }
        var imp: Importance = .none
        var kind: Kind = .note
        var explicit = false
        let prefs = Prefs.shared
        if prefs.voiceCommands {
            let r = VoiceCommands.parse(text, s.lang)
            if r.isCommand {
                if r.forPrevious {
                    // „important" singur: se aplică notei dinainte, dar dacă urmează o frază în 4 s, se mută pe ea.
                    if let last = s.notes.max(by: { $0.createdAt < $1.createdAt }) {
                        mark = Mark(session: sessionId, noteId: last.id, oldImp: last.importance, oldKind: last.kind,
                                    imp: r.importance, kind: r.kind, at: Util.nowMs())
                        update(sessionId) { ses in
                            if let i = ses.notes.firstIndex(where: { $0.id == last.id }) {
                                ses.notes[i].importance = r.importance ?? ses.notes[i].importance
                                ses.notes[i].kind = r.kind ?? ses.notes[i].kind
                            }
                        }
                    }
                    return
                }
                imp = r.importance ?? .none
                kind = r.kind ?? .note
                text = r.text
                explicit = true
            }
        }
        let pm = mark
        mark = nil
        if let pm = pm, pm.session == sessionId, !explicit, Util.nowMs() - pm.at <= 4000 {
            update(sessionId) { ses in
                if let i = ses.notes.firstIndex(where: { $0.id == pm.noteId }) { ses.notes[i].importance = pm.oldImp; ses.notes[i].kind = pm.oldKind }
            }
            imp = pm.imp ?? imp
            kind = pm.kind ?? kind
            explicit = true
        }
        if !explicit && prefs.autoTag {
            let g = AutoTagger.suggest(text, s.lang)
            imp = g.importance
            kind = g.kind
        }
        let sp: String? = useSpeaker ? speaker.flatMap { id in s.participants.contains { $0.id == id } ? id : nil } : nil
        let note = Note(id: Util.newId(), atMs: atMs, text: text, speakerId: sp, importance: imp, kind: kind, createdAt: Util.nowMs())
        update(sessionId) { $0.notes.append(note) }
    }

    /// Trecerea de calitate maximă: înlocuiește notele provizorii din interval, păstrând munca omului.
    func applyRefine(_ sessionId: String, rangeStart: Int64, rangeEnd: Int64, raws: [(Int64, Int64, String)]) {
        guard let lang = load(sessionId)?.lang else { return }
        let prefs = Prefs.shared
        var fresh: [Refine.Fresh] = []
        for (a, b, raw) in raws {
            var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            var imp: Importance?
            var kind: Kind?
            if prefs.voiceCommands {
                let r = VoiceCommands.parse(text, lang)
                if r.isCommand {
                    if r.forPrevious { continue }
                    imp = r.importance
                    kind = r.kind
                    text = r.text
                }
            }
            if imp == nil && kind == nil && prefs.autoTag {
                let g = AutoTagger.suggest(text, lang)
                imp = g.importance
                kind = g.kind
            }
            fresh.append(Refine.Fresh(startMs: a, endMs: b, text: text, importance: imp, kind: kind))
        }
        update(sessionId) { ses in
            let cand = ses.notes.filter { $0.source != "typed" && $0.atMs >= rangeStart - 2000 && $0.atMs <= rangeEnd + 3000 }
            let rest = ses.notes.filter { n in !cand.contains { $0.id == n.id } }
            ses.notes = (rest + Refine.merge(cand, fresh, now: Util.nowMs())).sorted { $0.atMs < $1.atMs }
        }
    }

    // ---- audio

    /// WAV-uri neînregistrate în nicio ședință (rămase după o cădere): se șterg.
    private func purgeOrphanAudio() {
        for s in store {
            let known = Set(s.audioFiles + s.pendingAudio + s.refineQueue.map { String($0.split(separator: "|").first ?? "") })
            for u in (try? FileManager.default.contentsOfDirectory(at: dir(s.id), includingPropertiesForKeys: nil)) ?? []
            where u.pathExtension == "wav" && !known.contains(u.lastPathComponent) { try? FileManager.default.removeItem(at: u) }
        }
    }

    private func purgeOldAudio() {
        if Prefs.shared.keepAudio != "week" { return }
        let limit = Date().addingTimeInterval(-7 * 24 * 3600)
        for s in store {
            var gone: [String] = []
            for n in s.audioFiles {
                let u = dir(s.id).appendingPathComponent(n)
                if let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, m < limit {
                    try? FileManager.default.removeItem(at: u)
                    gone.append(n)
                }
            }
            if !gone.isEmpty { update(s.id) { $0.audioFiles.removeAll { gone.contains($0) } } }
        }
    }
}
