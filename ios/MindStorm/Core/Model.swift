import Foundation

/// Cât de sus stă o idee: ordinea de sus în jos în rapoarte este `rank`.
enum Importance: String, CaseIterable {
    case important, principle, trial, none
    var rank: Int {
        switch self {
        case .important: return 0
        case .principle: return 1
        case .trial: return 2
        case .none: return 3
        }
    }
    static func of(_ key: String?) -> Importance { Importance(rawValue: key ?? "") ?? .none }
}

/// Ce fel de intervenție este: o notă simplă, o decizie, o acțiune etc. (ordinea e cea din versiunea Android).
enum Kind: String, CaseIterable {
    case note, decision, action, question, risk
    var ordinal: Int { Kind.allCases.firstIndex(of: self) ?? 0 }
    static func of(_ key: String?) -> Kind { Kind(rawValue: key ?? "") ?? .note }
}

struct Participant: Equatable { var id: String; var name: String }

struct Note: Equatable, Identifiable {
    var id: String
    var atMs: Int64
    var text: String
    var speakerId: String? = nil
    var importance: Importance = .none
    var kind: Kind = .note
    var tags: [String] = []
    var starred = false
    var createdAt: Int64 = 0
    /// "voice", "typed" sau "edited" (text corectat de mână: nu se mai înlocuiește).
    var source = "voice"
}

struct Session: Equatable, Identifiable {
    var id: String
    var title: String
    var place = ""
    var createdAt: Int64
    var lang = "ro"
    var participants: [Participant] = []
    var notes: [Note] = []
    var consent = false
    var recordedMs: Int64 = 0
    var audioFiles: [String] = []
    var pendingAudio: [String] = []
    /// Înregistrări care așteaptă trecerea de calitate maximă, ca „nume|decalaj-în-ms".
    var refineQueue: [String] = []

    func speakerName(_ id: String?) -> String? { participants.first { $0.id == id }?.name }
    var decisions: [Note] { notes.filter { $0.kind == .decision } }
    var actions: [Note] { notes.filter { $0.kind == .action } }
}

/// Același format JSON ca pe Android ("mindstorm-session", v1): o ședință se poate muta între telefoane.
enum SessionJson {
    static func toJson(_ s: Session) -> Data {
        var o: [String: Any] = [
            "format": "mindstorm-session", "version": 1, "id": s.id, "title": s.title, "place": s.place,
            "createdAt": s.createdAt, "lang": s.lang, "consent": s.consent, "recordedMs": s.recordedMs,
            "audioFiles": s.audioFiles, "pendingAudio": s.pendingAudio, "refineQueue": s.refineQueue,
        ]
        o["participants"] = s.participants.map { ["id": $0.id, "name": $0.name] }
        o["notes"] = s.notes.map { n -> [String: Any] in
            var j: [String: Any] = [
                "id": n.id, "atMs": n.atMs, "text": n.text, "importance": n.importance.rawValue, "kind": n.kind.rawValue,
                "tags": n.tags, "starred": n.starred, "createdAt": n.createdAt, "source": n.source,
            ]
            if let sp = n.speakerId { j["speaker"] = sp }
            return j
        }
        return (try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
    }

    static func fromJson(_ data: Data) -> Session? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let id = o["id"] as? String else { return nil }
        func i64(_ v: Any?) -> Int64 { (v as? NSNumber)?.int64Value ?? 0 }
        let parts = (o["participants"] as? [[String: Any]] ?? []).compactMap { p -> Participant? in
            guard let i = p["id"] as? String, let n = p["name"] as? String else { return nil }
            return Participant(id: i, name: n)
        }
        let notes = (o["notes"] as? [[String: Any]] ?? []).compactMap { j -> Note? in
            guard let nid = j["id"] as? String else { return nil }
            let sp = (j["speaker"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return Note(
                id: nid, atMs: i64(j["atMs"]), text: j["text"] as? String ?? "", speakerId: sp,
                importance: Importance.of(j["importance"] as? String), kind: Kind.of(j["kind"] as? String),
                tags: j["tags"] as? [String] ?? [], starred: j["starred"] as? Bool ?? false,
                createdAt: i64(j["createdAt"]), source: j["source"] as? String ?? "voice",
            )
        }
        return Session(
            id: id, title: o["title"] as? String ?? "", place: o["place"] as? String ?? "", createdAt: i64(o["createdAt"]),
            lang: o["lang"] as? String ?? "ro", participants: parts, notes: notes, consent: o["consent"] as? Bool ?? false,
            recordedMs: i64(o["recordedMs"]), audioFiles: o["audioFiles"] as? [String] ?? [],
            pendingAudio: o["pendingAudio"] as? [String] ?? [], refineQueue: o["refineQueue"] as? [String] ?? [],
        )
    }
}
