import SwiftUI

@main
struct MindStormApp: App {
    @StateObject private var i18n = I18n.shared
    @StateObject private var prefs = Prefs.shared
    @StateObject private var repo = Repo.shared
    @StateObject private var rec = Recorder.shared

    init() { Demo.start() }

    var body: some Scene {
        WindowGroup {
            NavigationStack { HomeView() }
                .environmentObject(i18n).environmentObject(prefs).environmentObject(repo).environmentObject(rec)
                .environment(\.layoutDirection, i18n.rtl ? .rightToLeft : .leftToRight)
        }
    }
}

func fmtDur(_ ms: Int64) -> String {
    let s = ms / 1000
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

extension Importance {
    var color: Color {
        switch self { case .important: return .red; case .principle: return .orange; case .trial: return .blue; case .none: return .gray }
    }
    func label(_ t: I18n) -> String {
        switch self {
        case .important: return t.t("imp_important"); case .principle: return t.t("imp_principle")
        case .trial: return t.t("imp_trial"); case .none: return t.t("imp_none")
        }
    }
}

extension Kind {
    func label(_ t: I18n) -> String { t.t("kind_" + rawValue) }
}
