import AVFoundation
import Speech

/// Recunoașterea vocală a telefonului (Apple), în direct; pe dispozitiv când limba o permite.
final class SystemStt {
    private let recognizer: SFSpeechRecognizer
    private let onPartial: (String) -> Void
    private let onFinal: (String) -> Void
    private let onFatal: (String) -> Void
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var running = false
    private var restartTimer: Timer?

    /// Limba aplicației -> o limbă pe care o știe recunoscătorul Apple (sau nil).
    static func locale(for lang: String) -> Locale? {
        let proxy = ["crh": "tr", "rmy": "ro", "rue": "uk"]
        let code = proxy[lang] ?? lang
        let supported = SFSpeechRecognizer.supportedLocales()
        let tags = ["en": "en-US", "pt": "pt-PT", "de": "de-DE", "fr": "fr-FR", "it": "it-IT", "es": "es-ES"]
        if let t = tags[code], let l = supported.first(where: { $0.identifier.replacingOccurrences(of: "_", with: "-") == t }) { return l }
        return supported.first { ($0.language.languageCode?.identifier ?? "") == code }
    }

    init?(lang: String, onPartial: @escaping (String) -> Void, onFinal: @escaping (String) -> Void, onFatal: @escaping (String) -> Void) {
        guard let loc = SystemStt.locale(for: lang), let r = SFSpeechRecognizer(locale: loc) else { return nil }
        recognizer = r
        self.onPartial = onPartial
        self.onFinal = onFinal
        self.onFatal = onFatal
    }

    func start() {
        running = true
        begin()
        DispatchQueue.main.async {
            self.restartTimer = Timer.scheduledTimer(withTimeInterval: 50, repeats: true) { [weak self] _ in self?.request?.endAudio() }
        }
    }

    private func begin() {
        guard running else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        lock.lock(); request = req; lock.unlock()
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            guard let self = self else { return }
            if let r = result {
                let text = r.bestTranscription.formattedString
                if r.isFinal {
                    if !text.isEmpty { self.onFinal(text) }
                    self.onPartial("")
                    self.begin()
                } else {
                    self.onPartial(text)
                }
            } else if error != nil && self.running {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { self.begin() }
            }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); let r = request; lock.unlock()
        r?.append(buffer)
    }

    func stop() {
        running = false
        DispatchQueue.main.async { self.restartTimer?.invalidate() }
        lock.lock(); let r = request; request = nil; lock.unlock()
        r?.endAudio()
        task?.finish()
    }
}
