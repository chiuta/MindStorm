import Foundation

// Portul Swift al Report.kt. „Report” există deja (exportul ședințelor), de aceea aici se numește VReport.

/// Acțiune declanșată prin atingerea unui element dintr-un raport: rulează comanda `cmd` cu argumentele date.
struct Act { var cmd: String; var args: [String: String] = [:] }

/// Un rând de raport; `path` deschide nota, `act` rulează o comandă. Textele care încep cu „@” sunt chei de traducere.
struct RItem { var text: String; var path: String? = nil; var sub: String = ""; var act: Act? = nil }

/// O celulă de calendar: `path` deschide nota zilei, `act` rulează o comandă (de ex. creează nota).
struct RCell { var label: String; var count: Int = 0; var path: String? = nil; var act: Act? = nil }

enum RB {
    case h(String)
    case l([RItem])
    case t(cols: [String], rows: [[String]], paths: [String?])
    case board([(String, [RItem])])
    case grid(head: [String], cells: [RCell])
    case mono(String)
    case diff([(Character, String)])
}

/// Un raport generic, desenat la fel pe Android și iOS: titluri, liste, tabele, table de carduri, calendar, text, diferențe.
struct VReport { var title: String; var blocks: [RB] }
