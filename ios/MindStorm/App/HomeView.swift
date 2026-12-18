import SwiftUI

struct HomeView: View {
    @EnvironmentObject var t: I18n
    @EnvironmentObject var repo: Repo
    @State private var creating = Demo.shot == "new"
    @State private var showSettings = Demo.opensSettings
    @State private var showVault = Demo.opensVault
    @State private var title = ""
    @State private var place = ""
    @State private var names = ""
    @State private var consent = false
    @State private var open: String? = Demo.opensSession ? Demo.sessionId : nil

    var body: some View {
        List {
            if repo.sessions.isEmpty { Text(t.t("home_empty")).foregroundStyle(.secondary) }
            ForEach(repo.sessions) { s in
                NavigationLink(value: s.id) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(.headline)
                        Text("\(Util.isoDate(s.createdAt)) · \(t.t("notes_count", s.notes.count))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { idx in idx.map { repo.sessions[$0].id }.forEach(repo.delete) }
        }
        .navigationTitle("MINDSTORM")
        .navigationDestination(for: String.self) { SessionView(id: $0) }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button { showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel(t.t("settings")) }
            ToolbarItem(placement: .topBarLeading) { Button { showVault = true } label: { Image(systemName: "books.vertical") }.accessibilityLabel(t.t("v_vault")) }
            ToolbarItem(placement: .topBarTrailing) { Button { creating = true } label: { Image(systemName: "plus") }.accessibilityLabel(t.t("new_session")) }
        }
        .sheet(isPresented: $creating) {
            NavigationStack {
                Form {
                    TextField(t.t("session_title"), text: $title)
                    TextField(t.t("session_place"), text: $place)
                    TextField(t.t("session_participants"), text: $names, axis: .vertical)
                    Toggle(t.t("session_consent"), isOn: $consent)
                }
                .navigationTitle(t.t("new_session"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(t.t("cancel")) { creating = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(t.t("save")) {
                            let s = repo.create(title: title, place: place, names: Util.splitNames(names), lang: Prefs.shared.recLang, consent: consent)
                            title = ""; place = ""; names = ""; consent = false
                            creating = false
                            open = s.id
                        }
                    }
                }
            }
        }
        .navigationDestination(item: $open) { SessionView(id: $0) }
        .navigationDestination(isPresented: $showSettings) { SettingsView() }
        .navigationDestination(isPresented: $showVault) { VaultView() }
    }
}
