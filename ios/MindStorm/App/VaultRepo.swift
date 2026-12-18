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

    /// Scrie un fișier care nu e notă Markdown (de ex. .canvas), fără să-l pună în index.
    func saveRaw(_ path: String, _ text: String) { VaultStore.save(dir, path, text) }

    /// Doar pentru modul demo: golește vault-ul.
    func clear() { for p in vault.paths { VaultStore.delete(dir, p); vault.remove(p) }; rev += 1 }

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

    private func tempZip(_ name: String, _ files: [(String, Data)]) -> ShareFile {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? Zip.build(files).write(to: u, options: .atomic)
        return ShareFile(url: u)
    }

    /// Tot vault-ul ca .zip (pentru partajare sau copie de siguranță).
    func vaultZip() -> ShareFile { tempZip("vault.zip", vault.paths.map { ($0, Data((vault.text($0) ?? "").utf8)) }) }

    /// Site static (o pagină .html pe notă + index), ca .zip.
    func siteZip() -> ShareFile { tempZip("vault-web.zip", VHtml.site(vault).sorted { $0.key < $1.key }.map { ($0.key, Data($0.value.utf8)) }) }
}
