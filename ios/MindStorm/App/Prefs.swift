import Foundation
import SwiftUI

/// Setările aplicației (UserDefaults). Aceleași nume ca pe Android, unde se potrivesc.
final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    @Published var uiLang: String { didSet { d.set(uiLang, forKey: "ui_lang"); I18n.shared.apply(uiLang) } }
    @Published var recLang: String { didSet { d.set(recLang, forKey: "rec_lang") } }
    /// "auto" (Whisper dacă e instalat, altfel telefonul), "whisper", "system", "record" (înregistrează, transcrie apoi).
    @Published var engine: String { didSet { d.set(engine, forKey: "engine") } }
    /// "never" (implicit: textul rămâne, audio se șterge), "week", "always".
    @Published var keepAudio: String { didSet { d.set(keepAudio, forKey: "keep_audio") } }
    @Published var voiceCommands: Bool { didSet { d.set(voiceCommands, forKey: "voice_cmds") } }
    @Published var autoTag: Bool { didSet { d.set(autoTag, forKey: "auto_tag") } }
    @Published var refine: Bool { didSet { d.set(refine, forKey: "refine") } }
    @Published var cartaPath: String { didSet { d.set(cartaPath.trimmingCharacters(in: .whitespaces), forKey: "carta_path") } }

    private init() {
        uiLang = d.string(forKey: "ui_lang") ?? "auto"
        recLang = d.string(forKey: "rec_lang") ?? I18n.resolve(Locale.preferredLanguages.first ?? "en")
        engine = d.string(forKey: "engine") ?? "auto"
        keepAudio = d.string(forKey: "keep_audio") ?? "always"
        voiceCommands = d.object(forKey: "voice_cmds") as? Bool ?? true
        autoTag = d.object(forKey: "auto_tag") as? Bool ?? false
        refine = d.object(forKey: "refine") as? Bool ?? false
        cartaPath = d.string(forKey: "carta_path") ?? ""
    }
}

/// Traducerile aplicației: aceleași 27 de fișiere JSON ca pe Android (`assets/i18n/<cod>.json`).
final class I18n: ObservableObject {
    static let shared = I18n()
    static let langs: [(String, String)] = [
        ("en", "English"), ("ro", "Română"), ("fr", "Français"), ("it", "Italiano"), ("es", "Español"),
        ("pt", "Português"), ("de", "Deutsch"), ("hu", "Magyar"), ("bg", "Български"), ("cs", "Čeština"),
        ("el", "Ελληνικά"), ("hr", "Hrvatski"), ("mk", "Македонски"), ("pl", "Polski"), ("ru", "Русский"),
        ("sk", "Slovenčina"), ("sr", "Српски"), ("uk", "Українська"), ("tr", "Türkçe"), ("sq", "Shqip"),
        ("hy", "Հայերեն"), ("eo", "Esperanto"), ("la", "Latina"), ("crh", "Qırımtatarca"),
        ("rmy", "Romani"), ("rue", "Русиньскый"), ("yi", "ייִדיש"),
    ]

    @Published private(set) var code = "en"
    private var en: [String: String] = [:]
    private var cur: [String: String] = [:]

    private init() {
        en = I18n.load("en")
        apply(UserDefaults.standard.string(forKey: "ui_lang") ?? "auto")
    }

    static func load(_ code: String) -> [String: String] {
        guard let u = Bundle.main.url(forResource: code, withExtension: "json", subdirectory: "i18n"),
              let d = try? Data(contentsOf: u),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: String] else { return [:] }
        return o
    }

    static func resolve(_ tag: String) -> String {
        var c = tag.lowercased().replacingOccurrences(of: "_", with: "-")
        if c.hasPrefix("ji") { c = "yi" + c.dropFirst(2) }
        let known = Set(langs.map { $0.0 })
        if known.contains(c) { return c }
        let head = String(c.split(separator: "-").first ?? "en")
        return known.contains(head) ? head : "en"
    }

    func apply(_ pref: String) {
        let c = pref == "auto" ? I18n.resolve(Locale.preferredLanguages.first ?? "en") : pref
        let m = c == "en" ? en : I18n.load(c)
        DispatchQueue.main.async {
            self.cur = m
            self.code = c
        }
        if Thread.isMainThread { cur = m; code = c }
    }

    var rtl: Bool { code == "yi" }

    func name(of c: String) -> String { I18n.langs.first { $0.0 == c }?.1 ?? c }

    func t(_ key: String, _ args: Any...) -> String { t(key, list: args) }

    /// Ca `t(_:_:)`, cu argumentele deja într-o listă (pentru texte de forma `@cheie|arg1|arg2`).
    func t(_ key: String, list args: [Any]) -> String {
        var s = cur[key] ?? en[key] ?? key
        for (i, a) in args.enumerated() {
            s = s.replacingOccurrences(of: "%\(i + 1)$d", with: "\(a)").replacingOccurrences(of: "%\(i + 1)$s", with: "\(a)")
        }
        return s.replacingOccurrences(of: "%%", with: "%")
    }

    func reportLabels() -> ReportLabels {
        ReportLabels(
            date: t("rep_date"), place: t("rep_place"), participants: t("rep_participants"), duration: t("rep_duration"),
            decisions: t("kind_decision_pl"), actions: t("kind_action_pl"), questions: t("kind_question_pl"), risks: t("kind_risk_pl"),
            byImportance: t("rep_by_importance"), important: t("imp_important"), principle: t("imp_principle"), trial: t("imp_trial"),
            unsorted: t("imp_none"), transcript: t("rep_transcript"), noSpeaker: t("no_speaker"), generated: t("rep_generated"),
            summary: cur["rep_summary"] ?? en["rep_summary"] ?? ReportLabels().summary,
        )
    }
}
