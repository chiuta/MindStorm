import Foundation

/// Modelele Whisper (ggml, cuantizate q5_1), descărcate o singură dată din huggingface.co.
enum ModelStore {
    struct Entry { var file: String; var mb: Int
        var url: URL { URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(file)")! }
    }
    static let catalog = [Entry(file: "ggml-tiny-q5_1.bin", mb: 31), Entry(file: "ggml-base-q5_1.bin", mb: 57), Entry(file: "ggml-small-q5_1.bin", mb: 181)]

    static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let u = base.appendingPathComponent("MindStorm/models/whisper", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func file(_ e: Entry) -> URL { dir.appendingPathComponent(e.file) }

    static func installed(_ e: Entry) -> Bool {
        let n = (try? file(e).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return n > 10 * 1024 * 1024
    }

    /// Cel mai bun model instalat (pentru trecerea de calitate maximă).
    static func best() -> URL? { catalog.last(where: installed).map(file) }

    /// Modelul pentru transcrierea în direct: „base", apoi „tiny", apoi „small".
    static func live() -> URL? { [1, 0, 2].map { catalog[$0] }.first(where: installed).map(file) }

    static func download(_ e: Entry, progress: @escaping (Int) -> Void, done: @escaping (Bool) -> Void) {
        let d = Downloader(entry: e, progress: progress, done: done)
        d.start()
    }

    private final class Downloader: NSObject, URLSessionDownloadDelegate {
        let entry: Entry, progress: (Int) -> Void, done: (Bool) -> Void
        var selfRef: Downloader?
        init(entry: Entry, progress: @escaping (Int) -> Void, done: @escaping (Bool) -> Void) {
            self.entry = entry; self.progress = progress; self.done = done
        }
        func start() {
            selfRef = self
            let s = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
            s.downloadTask(with: entry.url).resume()
        }
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData b: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite t: Int64) {
            if t > 0 { progress(Int(w * 100 / t)) }
        }
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            var ok = false
            let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
            let dest = ModelStore.file(entry)
            if code == 200 {
                try? FileManager.default.removeItem(at: dest)
                if (try? FileManager.default.moveItem(at: location, to: dest)) != nil {
                    var u = dest
                    var rv = URLResourceValues()
                    rv.isExcludedFromBackup = true
                    try? u.setResourceValues(rv)
                    ok = ModelStore.installed(entry)
                }
            }
            DispatchQueue.main.async { self.done(ok) }
        }
        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if error != nil { DispatchQueue.main.async { self.done(false) } }
            session.finishTasksAndInvalidate()
            selfRef = nil
        }
    }
}
