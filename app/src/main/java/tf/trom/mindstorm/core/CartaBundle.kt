package tf.trom.mindstorm.core

import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * Pachetul pentru CartaColibri: un folder de Markdown (raportul ședinței, cu front matter și etichete)
 * pe care îl indexează orice bibliotecă locală, plus `cartacolibri-export.json` în formatul
 * `cartacolibri-export` v1 (comanda `cartacolibri import-json`), care aduce etichetele și nota
 * documentului. Datele complete (pentru reimport în MINDSTORM) stau în `.mindstorm/`, ascuns.
 */
object CartaBundle {
    class Bundle(val folder: String, val reportPath: String, val files: Map<String, ByteArray>)

    const val EXPORT_FORMAT = "cartacolibri-export"

    /**
     * @param libraryPath calea folderului-părinte pe calculator (opțională); dacă e dată, `path` din JSON
     * devine calea completă a raportului, ca CartaColibri să lege etichetele de fișierul indexat.
     */
    fun build(
        s: Session,
        labels: ReportLabels = ReportLabels(),
        libraryPath: String = "",
        now: Long = System.currentTimeMillis(),
    ): Bundle {
        val folder = "mindstorm/${Util.isoDate(s.createdAt)}-${Util.slug(s.title)}-${s.id.take(4)}"
        val reportPath = "$folder/report.md"
        val md = Report.markdown(s, labels, now).toByteArray(Charsets.UTF_8)

        val prefix = libraryPath.trim().trimEnd('/', '\\')
        val itemPath = if (prefix.isEmpty()) reportPath else {
            val sep = if (prefix.contains('\\') && !prefix.contains('/')) "\\" else "/"
            prefix + sep + reportPath.replace("/", sep)
        }
        val firstLine = Report.summaryLine(s, labels)
        val item = JSONObject()
            .put("path", itemPath)
            .put("title", s.title)
            .put("ext", "md")
            .put("size", md.size)
            .put("loc", "")
            .put("snippet", firstLine)
            .put("tags", JSONArray(Report.tags(s)))
            .put("starred", s.notes.any { it.starred })
            .put("note", firstLine)
        val export = JSONObject()
            .put("format", EXPORT_FORMAT)
            .put("version", 1)
            .put("created", Util.isoDateTime(now))
            .put("items", JSONArray().put(item))

        val files = linkedMapOf<String, ByteArray>()
        files[reportPath] = md
        files["$folder/.mindstorm/session.json"] = SessionJson.toJson(s).toByteArray(Charsets.UTF_8)
        files["cartacolibri-export.json"] = export.toString(2).toByteArray(Charsets.UTF_8)
        files["README-CartaColibri.txt"] = readme(folder).toByteArray(Charsets.UTF_8)
        return Bundle(folder, reportPath, files)
    }

    private fun readme(folder: String) = """
        MINDSTORM -> CartaColibri

        1. Copy the folder "mindstorm" into a folder that CartaColibri indexes
           (or: cartacolibri add <folder-containing-mindstorm>).
        2. Index it:           cartacolibri index
        3. Bring in the tags:  cartacolibri import-json cartacolibri-export.json
           (set "Library folder path" in MINDSTORM so the paths match your computer).

        The report is plain Markdown: $folder/report.md
        Written text is the record; audio is not part of this bundle.
    """.trimIndent() + "\n"

    fun zip(b: Bundle, out: OutputStream) {
        ZipOutputStream(out).use { z ->
            for ((name, bytes) in b.files) {
                z.putNextEntry(ZipEntry(name))
                z.write(bytes)
                z.closeEntry()
            }
        }
    }
}
