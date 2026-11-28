import Foundation

/// Trecerea de calitate maximă: textul decodat din nou înlocuiește notele provizorii din direct, fără să piardă
/// ce a făcut omul (importanță, fel, stea, vorbitor, note tastate sau corectate).
enum Refine {
    struct Fresh { var startMs: Int64; var endMs: Int64; var text: String; var importance: Importance?; var kind: Kind? }

    static let maxGap: Int64 = 3000

    static func merge(_ cands: [Note], _ fresh: [Fresh], now: Int64) -> [Note] {
        if fresh.isEmpty { return cands }
        var groups = [[Note]](repeating: [], count: fresh.count)
        var out: [Note] = []
        for n in cands {
            var best = -1
            var bd = Int64.max
            for (i, f) in fresh.enumerated() {
                let d = max(0, f.startMs - n.atMs, n.atMs - f.endMs)
                if d < bd { bd = d; best = i }
            }
            if best >= 0 && bd <= maxGap { groups[best].append(n) } else { out.append(n) }
        }
        for (i, f) in fresh.enumerated() {
            let g = groups[i].sorted { $0.atMs < $1.atMs }
            if g.contains(where: { $0.source == "edited" }) { out += g; continue }
            if g.isEmpty {
                out.append(Note(id: Util.newId(), atMs: f.startMs, text: f.text, importance: f.importance ?? .none,
                                kind: f.kind ?? .note, createdAt: now))
                continue
            }
            let pool = ([f.importance].compactMap { $0 } + g.map { $0.importance }).filter { $0 != .none }
            let imp = pool.min { $0.rank < $1.rank } ?? .none
            let kind = (f.kind != nil && f.kind != .note) ? f.kind! : (g.map { $0.kind }.first { $0 != .note } ?? .note)
            var base = g[0]
            base.atMs = f.startMs
            base.text = f.text
            base.importance = imp
            base.kind = kind
            var tags: [String] = []
            for t in g.flatMap({ $0.tags }) where !tags.contains(t) { tags.append(t) }
            base.tags = tags
            base.starred = g.contains { $0.starred }
            out.append(base)
        }
        return out.sorted { $0.atMs < $1.atMs }
    }

    /// Unde se taie un bloc lung: începutul celei mai liniștite ferestre de 100 ms din ultimele `tail` eșantioane.
    static func cutPoint(_ a: [Float], _ len: Int, tail: Int, rate: Int = 16000) -> Int {
        let win = rate / 10
        if len <= tail + win { return len }
        var best = len
        var bestE = Double.greatestFiniteMagnitude
        var i = len - tail
        while i + win <= len {
            var e = 0.0
            var k = i
            while k < i + win { e += Double(a[k] * a[k]); k += 8 }
            if e < bestE { bestE = e; best = i + win / 2 }
            i += win / 2
        }
        return min(max(best, 1), len)
    }
}

/// Taie fluxul de la microfon în enunțuri, la pauze (detector de vorbire pe energie).
final class Utterances {
    struct Cut { var samples: [Float]; var startMs: Int64 }

    private let rate: Int
    private let frameLen: Int
    private var frame: [Float]
    private var inFrame = 0
    private var total: Int64 = 0
    private var preroll: [[Float]] = []
    private var buf: [Float] = []
    private var active = false
    private var startSample: Int64 = 0
    private var silence = 0
    private var speech = 0
    private var floor = 0.003

    static let prerollFrames = 10, endSilence = 25, softSilence = 6, minSpeech = 8
    static let softAt = 8.0, hardMax = 25.0

    init(rate: Int = 16000) {
        self.rate = rate
        frameLen = rate / 50
        frame = [Float](repeating: 0, count: rate / 50)
    }

    func feed(_ pcm: [Float]) -> [Cut] {
        var out: [Cut] = []
        for v in pcm {
            frame[inFrame] = v
            inFrame += 1
            if inFrame == frameLen {
                inFrame = 0
                total += Int64(frameLen)
                if let c = onFrame() { out.append(c) }
            }
        }
        return out
    }

    func snapshot() -> [Float]? { active && buf.count >= rate && speech >= Utterances.minSpeech ? buf : nil }

    func flush() -> Cut? { active ? finish() : nil }

    private func onFrame() -> Cut? {
        var sum = 0.0
        for v in frame { sum += Double(v * v) }
        let rms = (sum / Double(frameLen)).squareRoot()
        let loud = rms > max(0.012, floor * 3)
        if !active {
            if !loud {
                floor = min(max(floor * 0.95 + rms * 0.05, 0.001), 0.05)
                preroll.append(frame)
                if preroll.count > Utterances.prerollFrames { preroll.removeFirst() }
                return nil
            }
            active = true
            buf.removeAll(keepingCapacity: true)
            speech = 0
            silence = 0
            startSample = total - Int64(frameLen) - Int64(preroll.count) * Int64(frameLen)
            for f in preroll { buf += f }
            preroll.removeAll()
        }
        buf += frame
        if loud { speech += 1; silence = 0 } else { silence += 1 }
        let sec = Double(buf.count) / Double(rate)
        let cut = silence >= Utterances.endSilence || (sec >= Utterances.softAt && silence >= Utterances.softSilence) || sec >= Utterances.hardMax
        return cut ? finish() : nil
    }

    private func finish() -> Cut? {
        let ok = speech >= Utterances.minSpeech
        let cut = ok ? Cut(samples: buf, startMs: startSample * 1000 / Int64(rate)) : nil
        active = false
        buf.removeAll(keepingCapacity: true)
        speech = 0
        silence = 0
        return cut
    }
}
