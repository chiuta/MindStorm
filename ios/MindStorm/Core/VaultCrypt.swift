import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

// Portul Swift al Crypt.kt. Pe platformele fără CryptoKit (de ex. Linux, în teste) criptarea nu e disponibilă:
// `encrypt` și `decrypt` întorc nil (în Kotlin întorc text, respectiv null); `count` și `has` merg oriunde.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

/// Criptarea textului dintr-o notă: AES-256-GCM, cheia din parolă prin PBKDF2-HMAC-SHA256 (100 000 de iterații).
/// Formatul: `%%enc:v1:` + base64(sare 16 B + nonce 12 B + text criptat + etichetă 16 B) + `%%`; între `%%` textul rămâne
/// un comentariu Markdown, deci nu apare în previzualizare. Același format pe Android și iOS.
enum Crypt {
    private static let ITER = 100_000
    private static let token = jrx(#"%%enc:v1:([A-Za-z0-9+/=]+)%%"#)

    static func count(_ text: String) -> Int { token.findAll(text).count }
    static func has(_ text: String) -> Bool { token.has(text) }

    /// Există criptare pe această platformă?
    static var available: Bool {
        #if canImport(CryptoKit)
        return true
        #else
        return false
        #endif
    }

    #if canImport(CryptoKit)
    private static func random(_ n: Int) -> [UInt8] {
        var g = SystemRandomNumberGenerator()
        var out = [UInt8](repeating: 0, count: n)
        var i = 0
        while i < n { out[i] = UInt8.random(in: 0...255, using: &g); i += 1 }
        return out
    }

    /// PBKDF2-HMAC-SHA256 cu un singur bloc de 32 de octeți (RFC 8018), parola fiind codificată UTF-8 ca în JCA.
    private static func key(_ password: String, _ salt: [UInt8]) -> SymmetricKey {
        let pk = SymmetricKey(data: Array(password.utf8))
        var u: [UInt8] = Array(HMAC<SHA256>.authenticationCode(for: salt + [0, 0, 0, 1], using: pk))
        var t: [UInt8] = u
        var i = 1
        while i < ITER {
            u = Array(HMAC<SHA256>.authenticationCode(for: u, using: pk))
            var k = 0
            while k < 32 { t[k] ^= u[k]; k += 1 }
            i += 1
        }
        return SymmetricKey(data: t)
    }

    /// Un token `%%enc:v1:…%%` cu textul `plain` criptat; `salt` și `nonce` se dau doar în teste.
    static func encrypt(_ plain: String, _ password: String, salt: [UInt8]? = nil, nonce: [UInt8]? = nil) -> String? {
        let s: [UInt8] = salt ?? random(16)
        let n: [UInt8] = nonce ?? random(12)
        guard let nn = try? AES.GCM.Nonce(data: n),
              let box = try? AES.GCM.seal(Array(plain.utf8), using: key(password, s), nonce: nn) else { return nil }
        var raw = Data(s)
        raw.append(Data(n))
        raw.append(box.ciphertext)
        raw.append(box.tag)
        return "%%enc:v1:" + raw.base64EncodedString() + "%%"
    }

    /// Textul din `tok` (un token întreg sau doar partea base64), sau nil dacă parola e greșită ori datele sunt stricate.
    static func decrypt(_ tok: String, _ password: String) -> String? {
        var b64: String = token.find(tok)?.g[1] ?? TaskKit.trim(tok)
        // Base64.getDecoder() din Java nu cere completarea cu „=”
        while b64.utf8.count % 4 != 0 { b64 += "=" }
        guard let raw = Data(base64Encoded: b64), raw.count >= 16 + 12 + 16 else { return nil }
        let bytes = [UInt8](raw)
        let salt = Array(bytes[0..<16])
        let nonce = Array(bytes[16..<28])
        let body = Array(bytes[28...])
        let ct = Array(body[0..<(body.count - 16)])
        let tag = Array(body[(body.count - 16)...])
        guard let nn = try? AES.GCM.Nonce(data: nonce),
              let box = try? AES.GCM.SealedBox(nonce: nn, ciphertext: ct, tag: tag),
              let plain = try? AES.GCM.open(box, using: key(password, salt)) else { return nil }
        return String(decoding: plain, as: UTF8.self)
    }
    #else
    static func encrypt(_ plain: String, _ password: String, salt: [UInt8]? = nil, nonce: [UInt8]? = nil) -> String? { nil }
    static func decrypt(_ tok: String, _ password: String) -> String? { nil }
    #endif

    /// Criptează textul dintre `s` și `e` (tot textul dacă nu e nimic selectat). Întoarce textul nou și poziția de după token
    /// (în caractere), sau nil dacă criptarea nu e disponibilă.
    static func encryptRange(_ text: String, _ s: Int, _ e: Int, _ password: String) -> (String, Int)? {
        let ch = Array(text)
        let a = s == e ? 0 : s
        let b = s == e ? ch.count : e
        guard let tok = encrypt(KU.sub(ch, a, b), password) else { return nil }
        return (KU.sub(ch, 0, a) + tok + KU.sub(ch, b, ch.count), a + tok.count)
    }

    /// Decriptează toate token-urile din zona `s`–`e` (din tot textul dacă nu e nimic selectat). Întoarce (text nou, câte s-au decriptat, câte au eșuat).
    static func decryptAll(_ text: String, _ s: Int, _ e: Int, _ password: String) -> (String, Int, Int) {
        let ch = Array(text)
        let a = s == e ? 0 : s
        let b = s == e ? ch.count : e
        var ok = 0
        var bad = 0
        let mid = token.replace(KU.sub(ch, a, b)) { (h: TaskKit.Hit) -> String in
            if let d = decrypt(h.value, password) { ok += 1; return d }
            bad += 1
            return h.value
        }
        return (KU.sub(ch, 0, a) + mid + KU.sub(ch, b, ch.count), ok, bad)
    }
}
