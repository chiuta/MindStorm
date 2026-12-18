import SwiftUI

/// Vault-ul de note Markdown, în Documents/vault: apare în aplicația Fișiere, deci se poate copia
/// acolo un dosar existent (de ex. un vault Obsidian) fără import special.
final class VaultRepo: ObservableObject {
    static let shared = VaultRepo()
    @Published private(set) var rev = 0
    private(set) var vault = Vault()
    private let dir: URL

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dir = docs.appendingPathComponent("vault", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        reload()
    }

    func reload() { vault = VaultStore.load(dir); rev += 1 }

    func save(_ path: String, _ text: String) { VaultStore.save(dir, path, text); vault.put(path, text); rev += 1 }

    func delete(_ path: String) { VaultStore.delete(dir, path); vault.remove(path); rev += 1 }

    @discardableResult
    func rename(_ old: String, _ new: String) -> Int {
        let before = Dictionary(uniqueKeysWithValues: vault.paths.map { ($0, vault.text($0)) })
        let n = vault.rename(old, new)
        VaultStore.delete(dir, old)
        for p in vault.paths where p == new || before[p] != vault.text(p) { VaultStore.save(dir, p, vault.text(p) ?? "") }
        rev += 1
        return n
    }

    func today() -> String { Util.isoDate(Util.nowMs()) }

    func daily() -> String {
        let p = vault.ensureDaily(today())
        VaultStore.save(dir, p, vault.text(p) ?? "")
        rev += 1
        return p
    }

    @discardableResult
    func fromSession(_ s: Session) -> String {
        let p = MeetingNote.path(s)
        save(p, MeetingNote.render(s))
        return p
    }

    func createMissing() {
        for p in vault.createMissing() { VaultStore.save(dir, p, vault.text(p) ?? "") }
        rev += 1
    }

    /// Arhivă .html (un fișier pe notă) într-un dosar temporar, pentru partajare.
    func publishFolder() -> URL? {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("vault-web", isDirectory: true)
        try? FileManager.default.removeItem(at: out)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for (n, h) in VHtml.site(vault) { try? h.write(to: out.appendingPathComponent(n), atomically: true, encoding: .utf8) }
        return out
    }
}
