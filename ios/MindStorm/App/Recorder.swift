import AVFoundation
import Speech
import UIKit

/// Înregistrare (continuă cu ecranul stins, prin modul de fundal „audio"). Trei motoare:
///  - Whisper în direct: enunț după enunț, la fiecare pauză (offline, cele 27 de limbi);
///  - recunoașterea Apple (în direct, pe dispozitiv când limba o permite);
///  - „record": doar înregistrează; textul se face mai târziu, offline, cu Whisper.
final class Recorder: ObservableObject {
    static let shared = Recorder()

    @Published var running = false
    @Published var loading = false
    @Published var partial = ""
    @Published var elapsedMs: Int64 = 0
    @Published var transcribing = false
    @Published var progress = 0
    @Published var error: String?
    @Published var sessionId = ""

    private enum Mode { case whisper(URL, String), system, record }

    private let engine = AVAudioEngine()
    private let work = DispatchQueue(label: "mindstorm.audio")
    private var converter: AVAudioConverter?
    private var target: AVAudioFormat?
    private var wav: WavWriter?
    private var wavName: String?
    private var seg: Utterances?
    private var wl: WhisperLive?
    private var system: SystemStt?
    private var total: Int64 = 0
    private var baseMs: Int64 = 0
    private var lastPartialAt: Int64 = 0
    private var lastPub: Int64 = 0
    private var id = ""
    private var mode: Mode = .record
    private var refineWanted = false
    private var active = false

    private init() {
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            if let v = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, v == AVAudioSession.InterruptionType.began.rawValue { self?.stop() }
        }
    }

    private func pub(_ f: @escaping () -> Void) { if Thread.isMainThread { f() } else { DispatchQueue.main.async(execute: f) } }

    private func choose(_ s: Session) -> Mode? {
        let pref = Prefs.shared.engine
        let code = Recog.whisperCode(s.lang)
        let model = ModelStore.live()
        let canSystem = SystemStt.locale(for: s.lang) != nil
        switch pref {
        case "record": return .record
        case "system": return canSystem ? .system : nil
        case "whisper": if let m = model, let c = code { return .whisper(m, c) } else { return nil }
        default:
            if let m = model, let c = code { return .whisper(m, c) }
            return canSystem ? .system : nil
        }
    }

    func start(_ sessionId: String) {
        guard !active, let session = Repo.shared.load(sessionId) else { return }
        guard let m = choose(session) else {
            error = Prefs.shared.engine == "system" ? "err_system_lang" : (SystemStt.locale(for: session.lang) == nil ? "err_no_model" : "err_system_lang")
            return
        }
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                guard granted else { self.error = "err_no_perm"; return }
                if case .system = m {
                    SFSpeechRecognizer.requestAuthorization { st in
                        DispatchQueue.main.async {
                            if st == .authorized { self.begin(session, m) } else { self.error = "err_no_perm" }
                        }
                    }
                } else {
                    self.begin(session, m)
                }
            }
        }
    }

    private func begin(_ session: Session, _ m: Mode) {
        id = session.id
        mode = m
        baseMs = session.recordedMs
        total = 0
        lastPartialAt = 0
        lastPub = 0
        error = nil
        partial = ""
        elapsedMs = 0
        loading = true
        running = true
        active = true
        sessionId = session.id
        refineWanted = false
        UIApplication.shared.isIdleTimerDisabled = true
        let sid = session.id
        work.async {
            do {
                try self.setup(session, m)
                self.pub { self.loading = false }
            } catch {
                self.pub { self.fail("err_mic") }
                _ = sid
            }
        }
    }

    private func setup(_ session: Session, _ m: Mode) throws {
        // modelul Whisper se încarcă înainte de microfon, ca prima frază să nu se piardă
        switch m {
        case .whisper(let url, let code):
            let sid = session.id
            let base = baseMs
            guard let w = WhisperLive(
                model: url, code: code,
                onFinal: { t, ms in Repo.shared.onUtterance(sid, t, atMs: base + ms) },
                onPartial: { [weak self] p in self?.pub { self?.partial = p } },
            ) else { throw NSError(domain: "mindstorm", code: 1) }
            wl = w
            seg = Utterances()
        case .system:
            let sid = session.id
            let base = baseMs
            system = SystemStt(
                lang: session.lang,
                onPartial: { [weak self] p in self?.pub { self?.partial = p } },
                onFinal: { [weak self] t in
                    let el = self?.total ?? 0
                    Repo.shared.onUtterance(sid, t, atMs: base + el * 1000 / 16000)
                },
                onFatal: { [weak self] k in self?.pub { self?.fail(k) } },
            )
            if system == nil { throw NSError(domain: "mindstorm", code: 2) }
            system?.start()
        case .record:
            break
        }

        // fișierul WAV: în ședință de la început, ca după o cădere să nu rămână orfan
        var needWav = true
        if case .system = m { needWav = false }
        if needWav {
            let name = "audio-\(Util.nowMs())-\(baseMs).wav"
            let url = Repo.shared.dir(session.id).appendingPathComponent(name)
            wav = WavWriter(url: url)
            wavName = name
            let keep = Prefs.shared.keepAudio
            var isRecord = false
            if case .record = m { isRecord = true }
            let base = baseMs
            Repo.shared.update(session.id) { s in
                if isRecord { s.refineQueue.append("\(name)|\(base)") } else if keep != "never" { s.audioFiles.append(name) }
            }
        }

        let a = AVAudioSession.sharedInstance()
        try a.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth, .defaultToSpeaker])
        try a.setActive(true)
        let input = engine.inputNode
        let hw = input.outputFormat(forBus: 0)
        guard let tf = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false),
              let conv = AVAudioConverter(from: hw, to: tf) else { throw NSError(domain: "mindstorm", code: 3) }
        target = tf
        converter = conv
        input.installTap(onBus: 0, bufferSize: 4096, format: hw) { [weak self] buf, _ in self?.onBuffer(buf, hw) }
        engine.prepare()
        try engine.start()
    }

    private func onBuffer(_ buf: AVAudioPCMBuffer, _ hw: AVAudioFormat) {
        guard active, let conv = converter, let tf = target else { return }
        system?.append(buf)
        let cap = AVAudioFrameCount(Double(buf.frameLength) * 16000 / hw.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: tf, frameCapacity: cap) else { return }
        var given = false
        var err: NSError?
        conv.convert(to: out, error: &err) { _, status in
            if given { status.pointee = .noDataNow; return nil }
            given = true
            status.pointee = .haveData
            return buf
        }
        guard err == nil, out.frameLength > 0, let ch = out.floatChannelData?[0] else { return }
        let samples = Array(UnsafeBufferPointer(start: ch, count: Int(out.frameLength)))
        work.async { self.handle(samples) }
    }

    private func handle(_ samples: [Float]) {
        wav?.write(samples)
        total += Int64(samples.count)
        let el = total * 1000 / 16000
        if let seg = seg, let wl = wl {
            for c in seg.feed(samples) { wl.submitFinal(c.samples, startMs: c.startMs) }
            if el - lastPartialAt > 1500 && wl.idle() {
                if let snap = seg.snapshot() { wl.submitPartial(snap) }
                lastPartialAt = el
            }
        }
        if el - lastPub >= 400 {
            lastPub = el
            pub { self.elapsedMs = el }
        }
    }

    func stop() {
        guard active else { return }
        active = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        system?.stop()
        work.async { self.finalize() }
    }

    private func fail(_ key: String) {
        active = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        system?.stop()
        system = nil
        wl = nil
        running = false
        loading = false
        error = key
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// Pe firul de lucru: restul enunțurilor, apoi păstrarea/ștergerea audio-ului, apoi (opțional) trecerea de calitate maximă.
    private func finalize() {
        if let seg = seg, let wl = wl, let c = seg.flush() { wl.submitFinal(c.samples, startMs: c.startMs) }
        if let w = wl {
            pub { self.transcribing = true; self.progress = 0; self.partial = "" }
            w.finish { p in self.pub { self.progress = p } }
        }
        wl = nil
        seg = nil
        system = nil
        wav?.close()
        wav = nil
        let totalMs = total * 1000 / 16000
        let keep = Prefs.shared.keepAudio
        let name = wavName
        wavName = nil
        let sid = id
        var isWhisper = false
        var isSystem = false
        switch mode { case .whisper: isWhisper = true; case .system: isSystem = true; case .record: break }
        let refine = Prefs.shared.refine && isWhisper && ModelStore.best() != nil
        let base = baseMs
        var file: URL?
        if let n = name { file = Repo.shared.dir(sid).appendingPathComponent(n) }
        let exists = file.map { FileManager.default.fileExists(atPath: $0.path) && ((try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) > WavWriter.header } ?? false
        Repo.shared.update(sid) { s in
            s.recordedMs += totalMs
            guard let n = name, !isSystem else { return }
            if !exists {
                s.audioFiles.removeAll { $0 == n }
                s.refineQueue.removeAll { $0.hasPrefix(n + "|") }
            } else if isWhisper {
                if refine { s.refineQueue.append("\(n)|\(base)"); if !s.audioFiles.contains(n) && keep != "never" { s.audioFiles.append(n) } }
                else if keep == "never" { s.audioFiles.removeAll { $0 == n } }
            }
        }
        if let f = file, (!exists || (isWhisper && keep == "never" && !refine)) { try? FileManager.default.removeItem(at: f) }
        if refine { Transcriber.refineSession(sid) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        pub {
            self.running = false
            self.transcribing = false
            self.progress = 100
            self.partial = ""
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

/// Trecerea de calitate maximă (și transcrierea înregistrărilor „record"): Whisper, beam search, cel mai bun model instalat.
enum Transcriber {
    private static let block = 16000 * 300

    static func refineSession(_ sessionId: String) {
        guard let s = Repo.shared.load(sessionId), !s.refineQueue.isEmpty else { return }
        let rec = Recorder.shared
        DispatchQueue.main.async { rec.transcribing = true; rec.progress = 0; rec.partial = "" }
        defer { DispatchQueue.main.async { rec.transcribing = false; rec.progress = 100 } }
        guard let model = ModelStore.best(), let code = Recog.whisperCode(s.lang), let ctx = WhisperContext(path: model.path) else {
            // fără model: înregistrările „record" rămân în coadă, cele de calitate maximă se renunță
            return
        }
        for entry in s.refineQueue {
            let parts = entry.split(separator: "|", maxSplits: 1).map(String.init)
            let name = parts[0]
            let offset = parts.count > 1 ? Int64(parts[1]) ?? 0 : 0
            let f = Repo.shared.dir(sessionId).appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: f.path) { refineFile(ctx, f, sessionId, offset, code) }
            let keep = Prefs.shared.keepAudio
            if keep == "never" { try? FileManager.default.removeItem(at: f) }
            Repo.shared.update(sessionId) {
                $0.refineQueue.removeAll { $0 == entry }
                if keep == "never" { $0.audioFiles.removeAll { $0 == name } }
            }
        }
    }

    private static func refineFile(_ ctx: WhisperContext, _ f: URL, _ sessionId: String, _ offsetMs: Int64, _ code: String) {
        guard let r = WavReader(url: f) else { return }
        defer { r.close() }
        let total = max(r.totalSamples, 1)
        let durMs = total * 1000 / 16000
        var raws: [(Int64, Int64, String)] = []
        var acc: [Float] = []
        var eof = false
        var pos: Int64 = 0
        var last = ""
        while true {
            while !eof && acc.count < block {
                let chunk = r.read(min(16000 * 10, block - acc.count))
                if chunk.isEmpty { eof = true } else { acc += chunk }
            }
            if acc.isEmpty { break }
            let cut = eof ? acc.count : Refine.cutPoint(acc, acc.count, tail: 16000 * 15)
            var sum = 0.0
            for i in 0..<cut { sum += Double(acc[i] * acc[i]) }
            if (sum / Double(cut)).squareRoot() >= 0.004 {
                var audio = Array(acc[0..<cut])
                if audio.count < 16000 { audio += [Float](repeating: 0, count: 16000 - audio.count) }
                let base = offsetMs + pos * 1000 / 16000
                for sg in ctx.transcribe(audio, lang: code, mode: 2) {
                    let t = sg.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if t.isEmpty || WhisperContext.isNoise(t) || t == last { continue }
                    last = t
                    raws.append((base + sg.t0 * 10, base + sg.t1 * 10, t))
                }
            }
            acc.removeFirst(cut)
            pos += Int64(cut)
            let pct = Int(min(99, max(0, pos * 100 / total)))
            DispatchQueue.main.async { Recorder.shared.progress = pct }
            if eof && acc.isEmpty { break }
        }
        if !raws.isEmpty { Repo.shared.applyRefine(sessionId, rangeStart: offsetMs, rangeEnd: offsetMs + durMs, raws: raws) }
    }
}
