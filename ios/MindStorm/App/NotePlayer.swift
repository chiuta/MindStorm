import AVFoundation

/// Redă din înregistrare locul unde s-a spus o notă, ca să verifici ce a înțeles Whisper.
final class NotePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = NotePlayer()
    struct Spot { var url: URL; var fromMs: Int64 }
    @Published var playing: String?
    @Published var speed: Float = 1
    var speedLabel: String { speed == 1.5 ? "1.5×" : (speed == 0.75 ? "0.75×" : "1×") }
    func cycleSpeed() { speed = speed == 1 ? 1.5 : (speed == 1.5 ? 0.75 : 1); player?.rate = speed }
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private static let preroll: Int64 = 1500
    private static let span: TimeInterval = 15

    private static func durMs(_ u: URL) -> Int64 {
        let n = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return Int64(max(0, n - WavWriter.header)) / 32
    }

    /// `audio-<ts>-<decalaj>.wav` poartă decalajul; fișierele vechi (fără el) se așază unul după altul.
    static func spot(_ s: Session, _ atMs: Int64) -> Spot? {
        let dir = Repo.shared.dir(s.id)
        var acc: Int64 = 0
        let re = try? NSRegularExpression(pattern: "-(\\d+)\\.wav$")
        for n in s.audioFiles {
            let u = dir.appendingPathComponent(n)
            guard FileManager.default.fileExists(atPath: u.path) else { continue }
            var start = acc
            if let m = re?.firstMatch(in: n, range: NSRange(n.startIndex..., in: n)), let r = Range(m.range(at: 1), in: n), let v = Int64(n[r]) { start = v }
            let len = durMs(u)
            acc = start + len
            if atMs >= start - 500 && atMs <= start + len + 500 {
                return Spot(url: u, fromMs: min(max(0, atMs - start - preroll), max(0, len - 1)))
            }
        }
        return nil
    }

    func stop() {
        timer?.invalidate(); timer = nil
        player?.stop(); player = nil
        playing = nil
    }

    func toggle(_ noteId: String, _ sp: Spot) {
        if playing == noteId { stop(); return }
        stop()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: sp.url)
            p.delegate = self
            p.enableRate = true
            p.rate = speed
            p.currentTime = Double(sp.fromMs) / 1000
            p.play()
            player = p
            playing = noteId
            timer = Timer.scheduledTimer(withTimeInterval: NotePlayer.span + 1.5, repeats: false) { [weak self] _ in self?.stop() }
        } catch { stop() }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { DispatchQueue.main.async { self.stop() } }
}
