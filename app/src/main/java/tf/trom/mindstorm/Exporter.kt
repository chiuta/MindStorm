package tf.trom.mindstorm

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import androidx.documentfile.provider.DocumentFile
import tf.trom.mindstorm.core.CartaBundle
import tf.trom.mindstorm.core.Report
import tf.trom.mindstorm.core.Session
import tf.trom.mindstorm.core.Util
import java.io.ByteArrayOutputStream
import java.io.File

/** Export: partajare (orice aplicație), arhivă pentru CartaColibri, sau scriere directă într-un folder ales. */
object Exporter {
    private fun cacheDir(ctx: Context): File =
        File(ctx.cacheDir, "exports").apply {
            mkdirs()
            listFiles()?.forEach { it.delete() } // exporturile vechi nu se strâng
        }

    private fun send(ctx: Context, file: File, mime: String) {
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.files", file)
        val i = Intent(Intent.ACTION_SEND)
            .setType(mime)
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        ctx.startActivity(Intent.createChooser(i, file.name))
    }

    /** Partajează octeți arbitrari ca fișier (arhiva vault-ului, pagini web). */
    fun shareBytes(ctx: Context, name: String, bytes: ByteArray, mime: String) {
        val f = File(cacheDir(ctx), name)
        f.writeBytes(bytes)
        send(ctx, f, mime)
    }

    /** [format]: "md", "html" sau "txt". */
    fun shareReport(ctx: Context, s: Session, format: String) {
        val l = I18n.reportLabels()
        val (body, mime) = when (format) {
            "html" -> Report.html(s, l, I18n.rtl) to "text/html"
            "txt" -> Report.text(s, l) to "text/plain"
            else -> Report.markdown(s, l) to "text/plain"
        }
        val f = File(cacheDir(ctx), "${Util.isoDate(s.createdAt)}-${Util.slug(s.title)}.$format")
        f.writeText(body, Charsets.UTF_8)
        send(ctx, f, mime)
    }

    fun shareBundle(ctx: Context, s: Session) {
        val b = CartaBundle.build(s, I18n.reportLabels(), Repo.prefs.cartaPath)
        val out = ByteArrayOutputStream()
        CartaBundle.zip(b, out)
        val f = File(cacheDir(ctx), "mindstorm-${Util.isoDate(s.createdAt)}-${Util.slug(s.title)}.zip")
        f.writeBytes(out.toByteArray())
        send(ctx, f, "application/zip")
    }

    /** Scrie pachetul direct în folderul ales (de ex. unul sincronizat cu calculatorul). Întoarce numărul de fișiere. */
    fun saveToTree(ctx: Context, s: Session, tree: Uri): Int {
        val root = DocumentFile.fromTreeUri(ctx, tree) ?: error("no folder")
        val b = CartaBundle.build(s, I18n.reportLabels(), Repo.prefs.cartaPath)
        var n = 0
        for ((path, bytes) in b.files) {
            val parts = path.split('/')
            var dir: DocumentFile = root
            for (d in parts.dropLast(1)) {
                dir = dir.findFile(d)?.takeIf { it.isDirectory } ?: dir.createDirectory(d) ?: error("mkdir $d")
            }
            val name = parts.last()
            dir.findFile(name)?.delete()
            val mime = when (name.substringAfterLast('.', "")) {
                "json" -> "application/json"
                else -> "application/octet-stream"
            }
            val f = dir.createFile(mime, name) ?: error("create $name")
            ctx.contentResolver.openOutputStream(f.uri, "wt")?.use { it.write(bytes) } ?: error("write $name")
            n++
        }
        return n
    }
}
