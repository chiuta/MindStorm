import SwiftUI

/// Vault-ul de note Markdown, în Documents/vault: apare în aplicația Fișiere, deci se poate copia
/// acolo un dosar existent (de ex. un vault Obsidian) fără import special.
final class VaultRepo: ObservableObject {
    static let shared = VaultRepo()
    @Published private(set) var rev = 0
    private(set) var vault = Vault()
    private let dir: URL
    /// Opțiunile Vault (ce funcții sunt pornite); se rețin în preferințe.
    private(set) var options = Options()

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dir = docs.appendingPathComponent("vault", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        options = Options.load(UserDefaults.standard.string(forKey: "vault_opts") ?? "")
        reload()
    }

    func reload() { vault = VaultStore.load(dir); rev += 1 }

    func setOption(_ id: String, _ on: Bool) {
        options.set(id, on)
        UserDefaults.standard.set(options.dump(), forKey: "vault_opts")
        rev += 1
    }

    /// Istoricul se ține doar pentru note (nu pentru fișierele ascunse) și doar cu opțiunea `hist_auto` pornită.
    private func keepsHistory(_ path: String) -> Bool { !path.hasPrefix(".") && options.on("hist_auto") }

    /// Aplică un plan al istoricului: scrie și șterge fișierele `.history/…` pe disc și în vault.
    private func persist(_ plan: Plan) {
        if plan.isEmpty { return }
        for (p, t) in plan.write { VaultStore.save(dir, p, t) }
        for p in plan.delete { VaultStore.delete(dir, p) }
        plan.apply(vault)
    }

    func save(_ path: String, _ text: String) {
        let old = vault.text(path)
        let t = Hooks.beforeSave(path, text, old, options, today())
        if keepsHistory(path) { persist(History.onSave(vault, path, old, t, today(), time())) }
        VaultStore.save(dir, path, t)
        vault.put(path, t)
        rev += 1
    }

    /// Aplică rezultatul unei comenzi care schimbă vault-ul: redenumiri, apoi scrieri, apoi ștergeri.
    func applyPut(renames: [(String, String)], writes: [(String, String)], deletes: [String]) {
        for (a, b) in renames { self.rename(a, b) }
        for (p, t) in writes { save(p, t) }
        for p in deletes { self.delete(p) }
    }

    func time() -> String { String(Util.isoDateTime(Util.nowMs()).dropFirst(11).prefix(5)) }

    /// Contextul pentru o comandă: nota deschisă (sau nil), textul și selecția (în caractere) din editor.
    func ctx(path: String?, text: String, s: Int, e: Int, clip: String = "") -> Ctx {
        let n = text.count
        let a = max(0, min(min(s, e), n))
        let b = max(0, min(max(s, e), n))
        var c = Ctx(vault: vault, path: path, text: text, s: a, e: b, today: today(), time: time(), lang: I18n.shared.code, opts: options, clip: clip)
        c.tr = { VaultCmds.tr(I18n.shared, $0) }
        return c
    }

    /// Scrie un fișier care nu e notă Markdown (de ex. .canvas), fără să-l pună în index.
    func saveRaw(_ path: String, _ text: String) { VaultStore.save(dir, path, text) }

    /// Doar pentru modul demo: golește vault-ul.
    func clear() { for p in vault.paths + vault.hidden() { VaultStore.delete(dir, p); vault.remove(p) }; rev += 1 }

    func delete(_ path: String) {
        if keepsHistory(path) { persist(History.onDelete(vault, path, today(), time())) }
        VaultStore.delete(dir, path); vault.remove(path); rev += 1
    }

    @discardableResult
    func rename(_ old: String, _ new: String) -> Int {
        let before = Dictionary(uniqueKeysWithValues: vault.paths.map { ($0, vault.text($0)) })
        let n = vault.rename(old, new)
        if keepsHistory(old) { persist(History.onRename(vault, old, new)) }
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
