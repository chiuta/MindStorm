import Foundation
import whisper

/// Punte către whisper.cpp (MIT) prin pachetul Swift oficial. Modul 0 = normal (greedy), 1 = enunț scurt în direct
/// (un segment, context audio redus), 2 = calitate maximă (beam search cu 5 căi).
final class WhisperContext {
    struct Segment { var t0: Int64; var t1: Int64; var text: String }
    private let ctx: OpaquePointer

    init?(path: String) {
        var cp = whisper_context_default_params()
        cp.flash_attn = true
        cp.use_gpu = true
        if let c = whisper_init_from_file_with_params(path, cp) {
            ctx = c
        } else {
            // fără GPU (de ex. în simulator): procesorul
            cp.use_gpu = false
            guard let c2 = whisper_init_from_file_with_params(path, cp) else { return nil }
            ctx = c2
        }
    }

    deinit { whisper_free(ctx) }

    static var threads: Int { max(2, min(6, ProcessInfo.processInfo.activeProcessorCount - 2)) }

    /// Segmentele; t0/t1 în sutimi de secundă.
    func transcribe(_ samples: [Float], lang: String, mode: Int) -> [Segment] {
        var p = whisper_full_default_params(mode == 2 ? WHISPER_SAMPLING_BEAM_SEARCH : WHISPER_SAMPLING_GREEDY)
        p.print_realtime = false
        p.print_progress = false
        p.print_timestamps = false
        p.print_special = false
        p.translate = false
        p.detect_language = false
        p.n_threads = Int32(WhisperContext.threads)
        p.no_context = true
        p.single_segment = false
        p.temperature_inc = 0
        if mode == 2 {
            p.beam_search.beam_size = 5
            p.temperature_inc = 0.2
            p.no_context = false
        }
        if mode == 1 {
            p.single_segment = true
            p.no_timestamps = true
            let frames = samples.count / 320
            var c = (Int(Double(frames) * 1.25) + 128 + 63) / 64 * 64
            c = min(max(c, 512), 1500)
            p.audio_ctx = Int32(c)
        }
        var segs: [Segment] = []
        lang.withCString { cl in
            p.language = cl
            let rc = samples.withUnsafeBufferPointer { whisper_full(ctx, p, $0.baseAddress, Int32($0.count)) }
            if rc != 0 { return }
            let n = whisper_full_n_segments(ctx)
            for i in 0..<n {
                let text = whisper_full_get_segment_text(ctx, i).map { String(cString: $0) } ?? ""
                segs.append(Segment(t0: whisper_full_get_segment_t0(ctx, i), t1: whisper_full_get_segment_t1(ctx, i), text: text))
            }
        }
        return segs
    }

    static let noise = try! NSRegularExpression(pattern: "^[\\[(*♪].*[\\])*♪]$")
    static func isNoise(_ t: String) -> Bool { noise.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil }
}

/// Whisper „în direct": enunțurile (tăiate la pauze) se transcriu pe un fir separat, imediat ce sunt gata.
final class WhisperLive {
    private let ctx: WhisperContext
    private let code: String
    private let onFinal: (String, Int64) -> Void
    private let onPartial: (String) -> Void
    private let queue = DispatchQueue(label: "mindstorm.whisper")
    private let lock = NSLock()
    private var busy = 0
    private var epoch = 0
    private var submitted = 0
    private var done = 0

    init?(model: URL, code: String, onFinal: @escaping (String, Int64) -> Void, onPartial: @escaping (String) -> Void) {
        guard let c = WhisperContext(path: model.path) else { return nil }
        ctx = c
        self.code = code
        self.onFinal = onFinal
        self.onPartial = onPartial
    }

    func idle() -> Bool { lock.lock(); defer { lock.unlock() }; return busy == 0 }

    func submitFinal(_ audio: [Float], startMs: Int64) {
        lock.lock(); epoch += 1; submitted += 1; busy += 1; let e = epoch; lock.unlock()
        queue.async { self.run(audio, startMs: startMs, partial: false, epoch: e) }
    }

    func submitPartial(_ audio: [Float]) {
        lock.lock()
        if busy > 0 { lock.unlock(); return }
        busy += 1
        let e = epoch
        lock.unlock()
        queue.async { self.run(audio, startMs: 0, partial: true, epoch: e) }
    }

    private func run(_ audio: [Float], startMs: Int64, partial: Bool, epoch e: Int) {
        var a = audio
        if a.count < 16000 { a += [Float](repeating: 0, count: 16000 - a.count) }
        let segs = ctx.transcribe(a, lang: code, mode: 1)
        let text = segs.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !WhisperContext.isNoise($0) }.joined(separator: " ")
        lock.lock()
        let current = e == epoch
        lock.unlock()
        if partial {
            if current { onPartial(text) }
        } else if !text.isEmpty {
            onFinal(text, startMs)
        }
        lock.lock()
        busy -= 1
        if !partial { done += 1 }
        let empty = busy <= 0
        lock.unlock()
        if !partial && empty { onPartial("") }
    }

    /// Așteaptă golirea cozii, raportând progresul (0..100). De apelat de pe un fir de lucru, nu de pe cel principal.
    func finish(progress: (Int) -> Void) {
        while true {
            lock.lock(); let b = busy, s = submitted, d = done; lock.unlock()
            progress(s == 0 ? 100 : min(99, d * 100 / s))
            if b == 0 { break }
            Thread.sleep(forTimeInterval: 0.3)
        }
    }
}
