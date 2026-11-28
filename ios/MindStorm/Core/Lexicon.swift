import Foundation

/// Tabelele de cuvinte pentru comenzi vocale și auto-etichetare, comune cu Android (`shared/lexicon.json`,
/// generat din `Lexicon.kt` de `tools/build-lexicon.py`). Toate cele 27 de limbi.
struct LexEntry: Decodable {
    var triggers: [String] = []
    var important: [String] = []
    var principle: [String] = []
    var trial: [String] = []
    var decision: [String] = []
    var action: [String] = []
    var question: [String] = []
    var risk: [String] = []
    var starters: [String] = []
    var wholeWord: Bool = true

    enum CodingKeys: String, CodingKey { case triggers, important, principle, trial, decision, action, question, risk, starters, wholeWord }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        triggers = try c.decodeIfPresent([String].self, forKey: .triggers) ?? []
        important = try c.decodeIfPresent([String].self, forKey: .important) ?? []
        principle = try c.decodeIfPresent([String].self, forKey: .principle) ?? []
        trial = try c.decodeIfPresent([String].self, forKey: .trial) ?? []
        decision = try c.decodeIfPresent([String].self, forKey: .decision) ?? []
        action = try c.decodeIfPresent([String].self, forKey: .action) ?? []
        question = try c.decodeIfPresent([String].self, forKey: .question) ?? []
        risk = try c.decodeIfPresent([String].self, forKey: .risk) ?? []
        starters = try c.decodeIfPresent([String].self, forKey: .starters) ?? []
        wholeWord = try c.decodeIfPresent(Bool.self, forKey: .wholeWord) ?? true
    }
}

enum Lexicon {
    struct File: Decodable { var voice: [String: LexEntry]; var auto: [String: LexEntry] }

    static let file: File = {
        let urls = [Bundle.main.url(forResource: "lexicon", withExtension: "json")].compactMap { $0 }
            + Bundle.allBundles.compactMap { $0.url(forResource: "lexicon", withExtension: "json") }
        for u in urls {
            if let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode(File.self, from: d) { return f }
        }
        return File(voice: [:], auto: [:])
    }()

    /// Caută limba întâi cu codul întreg (rue ≠ ru), apoi cu primele două litere.
    static func pick<T>(_ map: [String: T], _ lang: String) -> T? {
        let c = lang.lowercased()
        return map[c] ?? map[String(c.prefix(2))]
    }
}

enum Recog {
    private static let whisper: Set<String> = [
        "en", "fr", "it", "es", "pt", "de", "ru", "uk", "tr", "cs", "pl", "el",
        "ro", "hu", "bg", "hr", "mk", "sk", "sr", "sq", "hy", "la", "yi",
    ]
    private static let approx = ["crh": "tr", "rmy": "ro", "rue": "uk"]
    /// Codul de limbă pentru Whisper, sau nil dacă nici măcar o limbă apropiată nu există.
    static func whisperCode(_ lang: String) -> String? { whisper.contains(lang) ? lang : approx[lang] }
    static func approxOf(_ lang: String) -> String? { approx[lang] }
}

enum VoiceCommands {
    struct Result { var importance: Importance?; var kind: Kind?; var text: String; var forPrevious: Bool
        var isCommand: Bool { importance != nil || kind != nil }
    }

    private enum Label { case imp(Importance), kind(Kind) }
    private struct Phrase { var words: [String]; var label: Label }
    private struct Dict { var triggers: Set<String>; var phrases: [Phrase]; var example: String }

    private static let dicts: [String: Dict] = {
        var out: [String: Dict] = [:]
        for (lang, x) in Lexicon.file.voice {
            var raw: [(String, Label)] = []
            raw += x.important.map { ($0, .imp(.important)) }
            raw += x.principle.map { ($0, .imp(.principle)) }
            raw += x.trial.map { ($0, .imp(.trial)) }
            raw += x.decision.map { ($0, .kind(.decision)) }
            raw += x.action.map { ($0, .kind(.action)) }
            raw += x.question.map { ($0, .kind(.question)) }
            raw += x.risk.map { ($0, .kind(.risk)) }
            let phrases = raw.enumerated().map { (i, p) in
                (i, Phrase(words: p.0.split(separator: " ").map { Util.foldWord(String($0)) }.filter { !$0.isEmpty }, label: p.1))
            }
            // frazele lungi primele: „idee de proba" înaintea lui „proba"; la egalitate, ordinea din tabel
            let sorted = phrases.sorted { $0.1.words.count != $1.1.words.count ? $0.1.words.count > $1.1.words.count : $0.0 < $1.0 }.map { $0.1 }
            out[lang] = Dict(
                triggers: Set(x.triggers.map { Util.foldWord($0) }), phrases: sorted,
                example: (x.triggers.first ?? "") + " " + (x.important.first ?? ""),
            )
        }
        return out
    }()

    static var languages: Set<String> { Set(dicts.keys) }

    static func example(_ lang: String) -> String { Lexicon.pick(dicts, lang)?.example ?? "" }

    static func parse(_ raw: String, _ lang: String) -> Result {
        let plain = Result(importance: nil, kind: nil, text: raw.trimmingCharacters(in: .whitespacesAndNewlines), forPrevious: false)
        guard let dict = Lexicon.pick(dicts, lang) else { return plain }
        let words = raw.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if words.isEmpty { return plain }
        let norm = words.map { Util.foldWord($0) }
        if !dict.triggers.contains(norm[0]) { return plain }
        var i = 1
        var imp: Importance?
        var kind: Kind?
        while i < norm.count {
            guard let m = dict.phrases.first(where: { p in
                !p.words.isEmpty && i + p.words.count <= norm.count && Array(norm[i..<(i + p.words.count)]) == p.words
            }) else { break }
            switch m.label {
            case .imp(let v): if imp == nil { imp = v }
            case .kind(let v): if kind == nil { kind = v }
            }
            i += m.words.count
        }
        if imp == nil && kind == nil { return plain }
        let rest = words.dropFirst(i).joined(separator: " ")
        return Result(importance: imp, kind: kind, text: rest, forPrevious: rest.trimmingCharacters(in: .whitespaces).isEmpty)
    }
}

enum AutoTagger {
    struct Suggestion { var importance: Importance; var kind: Kind }
    private struct Rules {
        var important: [String], principle: [String], trial: [String], decision: [String]
        var action: [String], question: [String], risk: [String], starters: [String]
    }

    private static let table: [String: Rules] = {
        var out: [String: Rules] = [:]
        for (lang, x) in Lexicon.file.auto {
            func f(_ l: [String]) -> [String] { l.map { Util.fold($0) } }
            out[lang] = Rules(
                important: f(x.important), principle: f(x.principle), trial: f(x.trial), decision: f(x.decision),
                action: f(x.action), question: f(x.question), risk: f(x.risk),
                // cuvinte întregi pentru limbile noi: „ki" nu trebuie să prindă „kicsi"
                starters: f(x.starters).map { x.wholeWord ? $0 + " " : $0 },
            )
        }
        return out
    }()

    private static let cleaner = try! NSRegularExpression(pattern: "[^\\p{L}\\p{N}' -]+")
    private static let spaces = try! NSRegularExpression(pattern: "\\s+")

    static func suggest(_ text: String, _ lang: String) -> Suggestion {
        guard let rules = Lexicon.pick(table, lang) else { return Suggestion(importance: .none, kind: .note) }
        var s = Util.fold(text)
        s = cleaner.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        s = spaces.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        let t = " " + s.trimmingCharacters(in: .whitespaces) + " "
        func has(_ l: [String]) -> Bool { l.contains { t.contains(" " + $0) } }

        let importance: Importance = has(rules.important) ? .important : has(rules.principle) ? .principle : has(rules.trial) ? .trial : .none
        let asks = text.contains("?") || rules.starters.contains { t.hasPrefix(" " + $0) }
        let kind: Kind = has(rules.decision) ? .decision : has(rules.risk) ? .risk : has(rules.action) ? .action
            : (asks || has(rules.question)) ? .question : .note
        return Suggestion(importance: importance, kind: kind)
    }
}
