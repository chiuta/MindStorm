package tf.trom.mindstorm.core.vault

import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Criptarea textului dintr-o notă: AES-256-GCM, cheia din parolă prin PBKDF2-HMAC-SHA256 (100 000 de iterații).
 * Formatul: `%%enc:v1:` + base64(sare 16 B + nonce 12 B + text criptat + etichetă 16 B) + `%%`; între `%%` textul rămâne
 * un comentariu Markdown, deci nu apare în previzualizare. Același format pe Android și iOS.
 */
object Crypt {
    private const val ITER = 100_000
    private val token = Regex("""%%enc:v1:([A-Za-z0-9+/=]+)%%""")

    fun count(text: String): Int = token.findAll(text).count()
    fun has(text: String): Boolean = token.containsMatchIn(text)

    private fun random(n: Int): ByteArray = ByteArray(n).also { SecureRandom().nextBytes(it) }

    private fun key(password: String, salt: ByteArray): SecretKeySpec {
        val k = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(PBEKeySpec(password.toCharArray(), salt, ITER, 256))
        return SecretKeySpec(k.encoded, "AES")
    }

    /** Un token `%%enc:v1:…%%` cu textul [plain] criptat; [salt] și [nonce] se dau doar în teste. */
    fun encrypt(plain: String, password: String, salt: ByteArray = random(16), nonce: ByteArray = random(12)): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key(password, salt), GCMParameterSpec(128, nonce))
        val ct = c.doFinal(plain.toByteArray(Charsets.UTF_8))
        return "%%enc:v1:" + Base64.getEncoder().encodeToString(salt + nonce + ct) + "%%"
    }

    /** Textul din [tok] (un token întreg sau doar partea base64), sau null dacă parola e greșită ori datele sunt stricate. */
    fun decrypt(tok: String, password: String): String? {
        val b64 = token.find(tok)?.groupValues?.get(1) ?: tok.trim()
        return try {
            val raw = Base64.getDecoder().decode(b64)
            if (raw.size < 16 + 12 + 16) return null
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, key(password, raw.copyOfRange(0, 16)), GCMParameterSpec(128, raw.copyOfRange(16, 28)))
            String(c.doFinal(raw.copyOfRange(28, raw.size)), Charsets.UTF_8)
        } catch (e: Exception) {
            null
        }
    }

    /** Criptează textul dintre [s] și [e] (tot textul dacă nu e nimic selectat). Întoarce textul nou și poziția de după token. */
    fun encryptRange(text: String, s: Int, e: Int, password: String): Pair<String, Int> {
        val a = if (s == e) 0 else s
        val b = if (s == e) text.length else e
        val tok = encrypt(text.substring(a, b), password)
        return (text.substring(0, a) + tok + text.substring(b)) to a + tok.length
    }

    /** Decriptează toate token-urile din zona [s]–[e] (din tot textul dacă nu e nimic selectat). Întoarce (text nou, câte s-au decriptat, câte au eșuat). */
    fun decryptAll(text: String, s: Int, e: Int, password: String): Triple<String, Int, Int> {
        val a = if (s == e) 0 else s
        val b = if (s == e) text.length else e
        var ok = 0
        var bad = 0
        val mid = token.replace(text.substring(a, b)) { m ->
            val d = decrypt(m.value, password)
            if (d == null) { bad++; m.value } else { ok++; d }
        }
        return Triple(text.substring(0, a) + mid + text.substring(b), ok, bad)
    }
}
