import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var t: I18n
    @EnvironmentObject var prefs: Prefs
    @State private var dl: [String: Int] = [:]
    @State private var failed = false
    @State private var refresh = 0

    var body: some View {
        ScrollViewReader { proxy in
        Form {
            Section(t.t("set_ui_lang")) {
                Picker(t.t("set_ui_lang"), selection: $prefs.uiLang) {
                    Text(t.t("set_ui_auto")).tag("auto")
                    ForEach(I18n.langs, id: \.0) { Text($0.1).tag($0.0) }
                }
                Picker(t.t("set_rec_lang"), selection: $prefs.recLang) {
                    ForEach(I18n.langs, id: \.0) { Text($0.1).tag($0.0) }
                }
            }
            Section(t.t("set_engine")) {
                Picker(t.t("set_engine"), selection: $prefs.engine) {
                    Text("Auto").tag("auto"); Text(t.t("model_whisper")).tag("whisper")
                    Text(t.t("eng_system")).tag("system"); Text(t.t("eng_record")).tag("record")
                }
                Text(t.t("eng_hint")).font(.caption).foregroundStyle(.secondary)
                Toggle(t.t("set_refine"), isOn: $prefs.refine)
                Text(t.t("set_refine_hint")).font(.caption).foregroundStyle(.secondary)
            }
            Section(t.t("set_model")) {
                ForEach(ModelStore.catalog, id: \.file) { e in
                    HStack {
                        Text("\(e.file.replacingOccurrences(of: "ggml-", with: "").replacingOccurrences(of: ".bin", with: "")) · \(e.mb) MB")
                        Spacer()
                        if ModelStore.installed(e) && refresh >= 0 { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        else if let p = dl[e.file] { Text(t.t("model_dl", p)).monospacedDigit() }
                        else { Button(t.t("model_get", e.mb)) { get(e) } }
                    }
                }
                if failed { Text(t.t("model_fail")).foregroundStyle(.red) }
            }
            Section {
                Toggle(t.t("set_voice"), isOn: $prefs.voiceCommands)
                Text(t.t("set_voice_hint", VoiceCommands.example(prefs.recLang))).font(.caption).foregroundStyle(.secondary)
                Toggle(t.t("set_autotag"), isOn: $prefs.autoTag)
            }
            Section(t.t("set_audio")) {
                Picker(t.t("set_audio"), selection: $prefs.keepAudio) {
                    Text(t.t("aud_never")).tag("never"); Text(t.t("aud_week")).tag("week"); Text(t.t("aud_always")).tag("always")
                }
            }
            Section(t.t("set_carta")) {
                TextField(t.t("set_carta_path"), text: $prefs.cartaPath).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            Section(t.t("about")) { Text(t.t("about_text")).id("end") }
        }
        .navigationTitle(t.t("settings"))
        .onAppear { if Demo.shot == "settings2" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { proxy.scrollTo("end", anchor: .bottom) } } }
        }
    }

    private func get(_ e: ModelStore.Entry) {
        failed = false
        dl[e.file] = 0
        ModelStore.download(e, progress: { p in DispatchQueue.main.async { dl[e.file] = p } }, done: { ok in
            dl[e.file] = nil
            failed = !ok
            refresh += 1
        })
    }
}
