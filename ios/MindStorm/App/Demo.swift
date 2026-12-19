import Foundation

/// Mod demonstrativ (doar în build-ul Debug, nu în IPA): `-shot <ecran> -lang <cod>` pune o ședință-exemplu și deschide
/// direct ecranul cerut, ca CI-ul să facă capturi reale în toate limbile.
enum Demo {
    #if DEBUG
    static let shot: String? = UserDefaults.standard.string(forKey: "shot")
    #else
    static let shot: String? = nil
    #endif
    static var sessionId: String?

    static var opensSession: Bool { guard let s = shot else { return false }; return !["home", "new", "settings", "settings2", "vault", "vaultnote", "vaultgraph", "vaultopts", "vaultcmd", "vaultview"].contains(s) }
    static var opensVault: Bool { ["vault", "vaultnote", "vaultgraph", "vaultopts", "vaultcmd", "vaultview"].contains(shot ?? "") }
    static var opensSettings: Bool { shot == "settings" || shot == "settings2" }

    static func start() {
        guard let shot = shot else { return }
        let lang = UserDefaults.standard.string(forKey: "lang") ?? "en"
        let p = Prefs.shared
        p.uiLang = lang
        p.recLang = lang
        p.keepAudio = "always"
        I18n.shared.apply(lang)
        let repo = Repo.shared
        repo.sessions.map { $0.id }.forEach(repo.delete)
        let older = repo.create(title: "MINDSTORM · 2026-11-20", place: "", names: ["Ana", "Mihai"], lang: lang, consent: true)
        let s = repo.create(title: "MINDSTORM", place: "Bucharest", names: ["Ana", "Mihai", "Elena"], lang: lang, consent: true)
        let t = I18n.shared
        let ps = s.participants
        let now = Util.nowMs()
        func n(_ i: Int, _ at: Int64, _ key: String, _ sp: Participant, _ imp: Importance, _ k: Kind, _ star: Bool = false) -> Note {
            Note(id: "d\(i)", atMs: at, text: t.t(key), speakerId: sp.id, importance: imp, kind: k, tags: [], starred: star, createdAt: now + Int64(i), source: "voice")
        }
        let notes = [
            n(1, 12_000, "s_d1", ps[0], .important, .decision, true),
            n(2, 31_000, "s_d2", ps[1], .principle, .risk),
            n(3, 52_000, "s_d3", ps[2], .trial, .note),
            n(4, 74_000, "s_d4", ps[0], .none, .action),
        ]
        let wav = "audio-1-0.wav"
        if let w = WavWriter(url: repo.dir(s.id).appendingPathComponent(wav)) {
            for sec in 0..<90 {
                w.write((0..<16000).map { Float(sin(2 * Double.pi * 220 * Double($0 + sec * 16000) / 16000) * 0.09) })
            }
            w.close()
        }
        repo.update(s.id) { $0.notes = notes; $0.recordedMs = 90_000; $0.audioFiles = [wav] }
        repo.update(older.id) { $0.notes = Array(notes.prefix(2)); $0.recordedMs = 40_000 }
        sessionId = s.id
        repo.speaker = ps[0].id
        seedVault(repo.sessions.first { $0.id == s.id } ?? s)
        if shot == "live" {
            let r = Recorder.shared
            r.running = true; r.sessionId = s.id; r.elapsedMs = 90_000; r.partial = String(t.t("s_d4").prefix(28))
        }
    }

    /// Un vault mic, cu legături între note, ca să arate bine lista, previzualizarea și graful.
    private static func seedVault(_ meeting: Session) {
        let v = VaultRepo.shared
        v.clear()
        let day = v.today()
        let pages: [(String, String)] = [
            ("Welcome.md", "# Welcome\nA local notebook next to your meetings. Start with [[Projects]] and [[Ideas]].\n\n#start\n"),
            ("Projects.md", "---\ntags: [project]\nstatus: active\n---\n# Projects\n- [[Launch]]\n- [[Guide]]\n"),
            ("Launch.md", "---\ntags: [project]\nstatus: active\ndue: 2026-12-24\n---\n# Launch\n## Goals\nShip the guide and the video. See [[Guide]] and [[Welcome]].\n\n- [ ] Write the guide 📅 2026-12-24\n- [x] Record the tutorial\n\n![[Guide#Steps]]\n"),
            ("Guide.md", "---\ntags: [project]\nstatus: draft\n---\n# Guide\n## Steps\n1. Record with [[Videos]]\n2. Check the notes\n3. Publish\n"),
            ("Videos.md", "# Videos\nTutorial for [[Guide]]. Screenshots come from the real app.\n"),
            ("Ideas.md", "# Ideas\nBack to [[Welcome]].\nCapital of Romania::Bucharest\nThe {{c1::vault}} is plain Markdown #idea\n"),
            ("Daily/\(day).md", "# \(day)\n\n## Tasks\n\n- [ ] Review [[Launch]]\n\n## Notes\nThought for [[Ideas]].\n"),
            ("Ana.md", "# Ana\nDesign lead. Joins the [[Launch]] meetings.\n"),
            ("Mihai.md", "# Mihai\nEngineering. Owns [[Guide]].\n"),
            ("Elena.md", "# Elena\nProduct.\n"),
        ]
        for (p, t) in pages { v.save(p, t) }
        v.fromSession(meeting)
    }
}
