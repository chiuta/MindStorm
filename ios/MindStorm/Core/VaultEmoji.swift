import Foundation

// Portul Swift al obiectului Emoji din CmdExtra.kt: coduri scurte pentru emoji (`:smile:`, `:+1:`, `:tada:`).
// Tabelul e copia exactă a celui din Kotlin: aceleași chei, aceiași emoji, același ordin (cu U+FE0F acolo unde există).

/// Coduri scurte pentru emoji, cu numele obișnuite (`:smile:`, `:+1:`, `:tada:`).
enum Emoji {
    /// Perechile (cod, emoji) în ordinea din Kotlin (`linkedMapOf`).
    static let entries: [(String, String)] = [
        // fețe
        ("smile", "😄"), ("grinning", "😀"), ("smiley", "😃"), ("laughing", "😆"), ("joy", "😂"), ("sweat_smile", "😅"),
        ("slightly_smiling_face", "🙂"), ("upside_down_face", "🙃"), ("wink", "😉"), ("blush", "😊"), ("innocent", "😇"),
        ("heart_eyes", "😍"), ("kissing_heart", "😘"), ("sunglasses", "😎"), ("nerd_face", "🤓"), ("partying_face", "🥳"),
        ("thinking", "🤔"), ("neutral_face", "😐"), ("expressionless", "😑"), ("unamused", "😒"), ("roll_eyes", "🙄"),
        ("relieved", "😌"), ("sleeping", "😴"), ("confused", "😕"), ("worried", "😟"), ("disappointed", "😞"),
        ("flushed", "😳"), ("cry", "😢"), ("sob", "😭"), ("angry", "😠"), ("rage", "😡"), ("scream", "😱"),
        ("hugs", "🤗"), ("zany_face", "🤪"), ("exploding_head", "🤯"), ("skull", "💀"), ("ghost", "👻"), ("robot", "🤖"),
        // gesturi
        ("thumbsup", "👍"), ("+1", "👍"), ("thumbsdown", "👎"), ("-1", "👎"), ("clap", "👏"), ("pray", "🙏"), ("ok_hand", "👌"),
        ("wave", "👋"), ("raised_hands", "🙌"), ("muscle", "💪"), ("point_right", "👉"), ("point_left", "👈"),
        ("point_down", "👇"), ("point_up", "☝\u{FE0F}"), ("v", "✌\u{FE0F}"), ("crossed_fingers", "🤞"), ("handshake", "🤝"), ("fist", "👊"),
        ("eyes", "👀"), ("brain", "🧠"),
        // inimi, scântei, sărbători
        ("heart", "❤\u{FE0F}"), ("orange_heart", "🧡"), ("yellow_heart", "💛"), ("green_heart", "💚"), ("blue_heart", "💙"),
        ("purple_heart", "💜"), ("black_heart", "🖤"), ("broken_heart", "💔"), ("sparkling_heart", "💖"), ("100", "💯"),
        ("fire", "🔥"), ("star", "⭐"), ("star2", "🌟"), ("sparkles", "✨"), ("zap", "⚡"), ("boom", "💥"), ("tada", "🎉"),
        ("confetti_ball", "🎊"), ("balloon", "🎈"), ("gift", "🎁"), ("trophy", "🏆"), ("crown", "👑"), ("gem", "💎"),
        ("rocket", "🚀"), ("bulb", "💡"), ("dart", "🎯"), ("art", "🎨"), ("musical_note", "🎵"), ("video_game", "🎮"),
        // simboluri
        ("white_check_mark", "✅"), ("heavy_check_mark", "✔\u{FE0F}"), ("x", "❌"), ("warning", "⚠\u{FE0F}"), ("no_entry", "⛔"),
        ("question", "❓"), ("exclamation", "❗"), ("bangbang", "‼\u{FE0F}"), ("information_source", "ℹ\u{FE0F}"),
        ("arrow_right", "➡\u{FE0F}"), ("arrow_left", "⬅\u{FE0F}"), ("arrow_up", "⬆\u{FE0F}"), ("arrow_down", "⬇\u{FE0F}"), ("repeat", "🔁"),
        ("recycle", "♻\u{FE0F}"), ("heavy_plus_sign", "➕"), ("heavy_minus_sign", "➖"), ("red_circle", "🔴"),
        ("large_blue_circle", "🔵"), ("green_circle", "🟢"), ("yellow_circle", "🟡"), ("orange_circle", "🟠"),
        ("purple_circle", "🟣"), ("black_circle", "⚫"), ("white_circle", "⚪"), ("new", "🆕"), ("free", "🆓"), ("ok", "🆗"), ("sos", "🆘"),
        // obiecte și birou
        ("memo", "📝"), ("pencil2", "✏\u{FE0F}"), ("book", "📖"), ("books", "📚"), ("notebook", "📓"), ("bookmark", "🔖"),
        ("calendar", "📅"), ("date", "📆"), ("pushpin", "📌"), ("paperclip", "📎"), ("link", "🔗"), ("lock", "🔒"),
        ("unlock", "🔓"), ("key", "🔑"), ("bell", "🔔"), ("mag", "🔍"), ("hourglass", "⌛"), ("alarm_clock", "⏰"),
        ("email", "📧"), ("envelope", "✉\u{FE0F}"), ("phone", "☎\u{FE0F}"), ("iphone", "📱"), ("computer", "💻"), ("bug", "🐛"),
        ("wrench", "🔧"), ("hammer", "🔨"), ("gear", "⚙\u{FE0F}"), ("package", "📦"), ("briefcase", "💼"), ("file_folder", "📁"),
        ("open_file_folder", "📂"), ("page_facing_up", "📄"), ("clipboard", "📋"), ("scissors", "✂\u{FE0F}"), ("wastebasket", "🗑\u{FE0F}"),
        ("bar_chart", "📊"), ("chart_with_upwards_trend", "📈"), ("chart_with_downwards_trend", "📉"), ("moneybag", "💰"),
        ("credit_card", "💳"), ("microphone", "🎤"), ("headphones", "🎧"), ("camera", "📷"), ("movie_camera", "🎥"),
        ("battery", "🔋"), ("telescope", "🔭"), ("microscope", "🔬"), ("dna", "🧬"), ("test_tube", "🧪"), ("pill", "💊"),
        ("magnet", "🧲"), ("jigsaw", "🧩"), ("shield", "🛡\u{FE0F}"),
        // natură, hrană, locuri
        ("sunny", "☀\u{FE0F}"), ("cloud", "☁\u{FE0F}"), ("umbrella", "☔"), ("snowflake", "❄\u{FE0F}"), ("rainbow", "🌈"),
        ("earth_africa", "🌍"), ("earth_americas", "🌎"), ("globe_with_meridians", "🌐"), ("moon", "🌙"), ("seedling", "🌱"),
        ("evergreen_tree", "🌲"), ("deciduous_tree", "🌳"), ("fallen_leaf", "🍂"), ("cherry_blossom", "🌸"), ("rose", "🌹"),
        ("sunflower", "🌻"), ("mushroom", "🍄"), ("dog", "🐶"), ("cat", "🐱"), ("bee", "🐝"), ("butterfly", "🦋"),
        ("coffee", "☕"), ("tea", "🍵"), ("beer", "🍺"), ("pizza", "🍕"), ("apple", "🍎"), ("cake", "🍰"), ("hamburger", "🍔"),
        ("car", "🚗"), ("airplane", "✈\u{FE0F}"), ("train", "🚆"), ("bike", "🚲"), ("ship", "🚢"), ("house", "🏠"), ("office", "🏢"),
        ("school", "🏫"), ("hospital", "🏥"),
    ]

    /// Codul → emoji, ca `Emoji.table[cod]` din Kotlin; ordinea codurilor e în `keys`.
    static let table: [String: String] = {
        var d: [String: String] = [:]
        for (k, v) in entries { d[k] = v }
        return d
    }()

    /// Codurile în ordinea tabelului (`table.keys` dintr-un `linkedMapOf`).
    static let keys: [String] = {
        var seen = Set<String>()
        return entries.map { $0.0 }.filter { seen.insert($0).inserted }
    }()

    private static let code = RX(#":([a-z0-9_+\-]{1,32}):"#)

    /// `split("`")` din Kotlin, pe unități UTF-16; șirurile goale se păstrează.
    private static func ticks(_ s: String) -> [String] {
        s.utf16.split(separator: 96, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF16.self) }
    }

    /// Înlocuiește codurile cunoscute; blocurile de cod și textul între `backticks` rămân neatinse. Întoarce (text, câte).
    static func replace(_ text: String) -> (String, Int) {
        var n = 0
        var fence = false
        var out: [String] = []
        for line in TaskKit.nl(text) {
            let t = TaskKit.trimStart(line)
            if TaskKit.starts(t, "```") || TaskKit.starts(t, "~~~") { fence.toggle(); out.append(line); continue }
            if fence { out.append(line); continue }
            let parts = ticks(line)
            var segs: [String] = []
            for (i, s) in parts.enumerated() {
                if i % 2 == 1 && i < parts.count - 1 { segs.append(s); continue }
                segs.append(code.replace(s) { (g: [String]) -> String in
                    if let e = table[g[1]] { n += 1; return e }
                    return g[0]
                })
            }
            out.append(segs.joined(separator: "`"))
        }
        return (out.joined(separator: "\n"), n)
    }

    /// Numele care conțin `q`, cele care încep cu `q` întâi.
    static func find(_ q: String) -> [String] {
        let s = KU.lower(OT.trimC(TaskKit.trim(q), ":"))
        if s.isEmpty { return [] }
        let hits: [String] = keys.filter { KA.has($0, s) }
        return OT.sorted(hits) { (a: String, b: String) -> Bool in
            let ra = TaskKit.starts(a, s) ? 0 : 1
            let rb = TaskKit.starts(b, s) ? 0 : 1
            if ra != rb { return ra < rb }
            return OT.less(a, b)
        }
    }
}
